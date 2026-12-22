import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

enum FavKind { flight, plane, airport }

class Favourite {
  final FavKind kind;

  /// Callsign, registration or airport code.
  final String id;
  final Set<String> tags;
  bool alert;

  /// The person travelling, minutes to drive to the airport (when collecting
  /// them) and minutes from landing to the exit.
  String who;
  int? drive;
  int wait;
  Favourite(this.kind, this.id,
      {Set<String>? tags, this.alert = false, this.who = '', this.drive, this.wait = 45})
      : tags = tags ?? {};

  Map<String, dynamic> toJson() =>
      {
        'k': kind.name,
        'id': id,
        't': tags.toList(),
        'a': alert,
        if (who.isNotEmpty) 'w': who,
        if (drive != null) 'd': drive,
        'm': wait
      };

  static Favourite? fromJson(dynamic j) {
    if (j is! Map || j['id'] is! String) return null;
    final k = FavKind.values.where((e) => e.name == j['k']);
    if (k.isEmpty) return null;
    return Favourite(k.first, j['id'] as String,
        tags: {
          for (final t in (j['t'] is List ? j['t'] as List : const []))
            if (t is String) t
        },
        alert: j['a'] == true,
        who: j['w'] is String ? j['w'] as String : '',
        drive: j['d'] is int ? j['d'] as int : null,
        wait: j['m'] is int ? j['m'] as int : 45);
  }
}

class WrongPassword implements Exception {}

class DamagedFile implements Exception {}

/// AES-256-GCM. A password is stretched with Argon2id first, so guessing it
/// is slow even with the file in hand.
class Vault {
  static final _aes = AesGcm.with256bits();
  static const _kdfMemory = 19456, _kdfRounds = 2;

  static List<int> random(int n) {
    final r = math.Random.secure();
    return List.generate(n, (_) => r.nextInt(256));
  }

  static Future<List<int>> stretch(String password, List<int> salt) async {
    final k = await Argon2id(
            parallelism: 1, memory: _kdfMemory, iterations: _kdfRounds, hashLength: 32)
        .deriveKeyFromPassword(password: password, nonce: salt);
    return k.extractBytes();
  }

  static Future<Map<String, dynamic>> seal(String text, List<int> key) async {
    final b = await _aes.encrypt(utf8.encode(text), secretKey: SecretKey(key));
    return {
      'n': base64Encode(b.nonce),
      'c': base64Encode(b.cipherText),
      'm': base64Encode(b.mac.bytes)
    };
  }

  static Future<String> open(Map<String, dynamic> j, List<int> key) async {
    final clear = await _aes.decrypt(
        SecretBox(base64Decode(j['c']),
            nonce: base64Decode(j['n']), mac: Mac(base64Decode(j['m']))),
        secretKey: SecretKey(key));
    return utf8.decode(clear);
  }

  static Future<String> backup(String text, String password) async {
    final salt = random(16);
    return jsonEncode({
      'app': 'safe-travels',
      'v': 1,
      's': base64Encode(salt),
      ...await seal(text, await stretch(password, salt))
    });
  }

  static Future<String> openBackup(String file, String password) async {
    final Map<String, dynamic> j;
    final List<int> salt;
    try {
      j = jsonDecode(file) as Map<String, dynamic>;
      if (j['app'] != 'safe-travels') throw DamagedFile();
      salt = base64Decode(j['s'] as String);
    } catch (_) {
      throw DamagedFile();
    }
    try {
      return await open(j, await stretch(password, salt));
    } on SecretBoxAuthenticationError {
      throw WrongPassword();
    }
  }
}

/// Small bridge to Android for what Flutter does not offer itself.
class Native {
  static const _ch = MethodChannel('safe_travels/native');

  /// Android wraps the key with its hardware-backed keystore.
  static Future<Uint8List?> wrap(List<int> key) =>
      _ch.invokeMethod<Uint8List>('wrap', Uint8List.fromList(key));
  static Future<Uint8List?> unwrap(List<int> blob) =>
      _ch.invokeMethod<Uint8List>('unwrap', Uint8List.fromList(blob));

  static Future<bool> saveFile(String name, String text) async =>
      await _ch.invokeMethod<bool>('save', {'name': name, 'text': text}) ?? false;

  static Future<void> install(String path) => _ch.invokeMethod<void>('install', path);

  /// Hands the flights to watch to Android; an empty list stops it.
  static Future<void> watch(List<Map<String, dynamic>> items, bool backup) async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<void>('watch', {'items': jsonEncode(items), 'backup': backup});
    } catch (_) {
      // Android may refuse while the app is in the background; it is asked
      // again the next time the app opens.
    }
  }

  static Future<void> askNotify() async {
    if (Platform.isAndroid) await _ch.invokeMethod<void>('askNotify');
  }

  static Future<void> notify(String title, String body) async {
    try {
      if (Platform.isAndroid) {
        await _ch.invokeMethod<void>('notify', {'title': title, 'body': body});
      } else if (Platform.isLinux) {
        String q(String s) =>
            "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";
        await Process.run('gdbus', [
          'call', '--session',
          '--dest', 'org.freedesktop.portal.Desktop',
          '--object-path', '/org/freedesktop/portal/desktop',
          '--method', 'org.freedesktop.portal.Notification.AddNotification',
          'safe-travels',
          "{'title': <${q(title)}>, 'body': <${q(body)}>}"
        ]);
      }
    } catch (_) {
      // The alert is also shown inside the app.
    }
  }
}

enum StoreState { loading, locked, ready, damaged }

/// The person's own data. It is only ever written encrypted, only on this
/// device.
class Store extends ChangeNotifier {
  StoreState state = StoreState.loading;
  final Directory? _testDir;
  late Directory _dir;
  List<int>? _key;
  String? _salt;

  String theme = 'dark';
  bool metric = true;

  /// Planes on the map in their airline's colour.
  bool liveries = true;

  /// Fetch aircraft photos without asking each time.
  bool photos = false;

  /// Alerts while the app is closed; prayers for named travellers; and the
  /// outside services from the Privacy page.
  bool background = true, prayers = true;
  bool backup = true, weather = true, updates = true;
  Set<String> labels = {'Flight'};
  List<String> tagNames = ['Family', 'My trip', 'Work', 'Spotted'];
  List<Favourite> favs = [];
  double? viewLat, viewLon, viewZoom;

  Store({Directory? testDir}) : _testDir = testDir;

  File get _file => File('${_dir.path}/data.json');
  File get _keyFile => File('${_dir.path}/device.key');
  bool get hasPassword => _salt != null;

  Future<void> start() async {
    _dir = _testDir ?? await getApplicationSupportDirectory();
    await _dir.create(recursive: true);
    if (!await _file.exists()) {
      _key = await _deviceKey(create: true);
      state = StoreState.ready;
      await save();
      notifyListeners();
      return;
    }
    try {
      final j = jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
      if (j['s'] is String) {
        _salt = j['s'] as String;
        state = StoreState.locked;
      } else {
        _key = await _deviceKey(create: false);
        _read(await Vault.open(j, _key!));
        state = StoreState.ready;
      }
    } catch (_) {
      state = StoreState.damaged;
    }
    notifyListeners();
  }

  Future<List<int>> _deviceKey({required bool create}) async {
    if (await _keyFile.exists()) {
      final b = await _keyFile.readAsBytes();
      if (!Platform.isAndroid) return b;
      return (await Native.unwrap(b))!;
    }
    if (!create) throw DamagedFile();
    final k = Vault.random(32);
    await _keyFile.writeAsBytes(Platform.isAndroid ? (await Native.wrap(k))! : k,
        flush: true);
    if (Platform.isLinux) await Process.run('chmod', ['600', _keyFile.path]);
    return k;
  }

  Future<bool> unlock(String password) async {
    try {
      final j = jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
      final k = await Vault.stretch(password, base64Decode(_salt!));
      _read(await Vault.open(j, k));
      _key = k;
      state = StoreState.ready;
      notifyListeners();
      return true;
    } on SecretBoxAuthenticationError {
      return false;
    }
  }

  Future<void> setPassword(String? password) async {
    if (password == null) {
      _key = await _deviceKey(create: true);
      _salt = null;
    } else {
      final s = Vault.random(16);
      _key = await Vault.stretch(password, s);
      _salt = base64Encode(s);
    }
    await save();
    notifyListeners();
  }

  /// Keeps the unreadable file beside the new one instead of deleting it.
  Future<void> startFresh() async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    if (await _file.exists()) await _file.rename('${_dir.path}/data-old-$stamp.json');
    if (await _keyFile.exists()) {
      await _keyFile.rename('${_dir.path}/device-old-$stamp.key');
    }
    _salt = null;
    _key = await _deviceKey(create: true);
    state = StoreState.ready;
    await save();
    notifyListeners();
  }

  String _write() => jsonEncode({
        'v': 1,
        'theme': theme,
        'metric': metric,
        'liveries': liveries,
        'photos': photos,
        'background': background,
        'prayers': prayers,
        'backup': backup,
        'weather': weather,
        'updates': updates,
        'labels': labels.toList(),
        'tags': tagNames,
        'favs': [for (final f in favs) f.toJson()],
        'view': [viewLat, viewLon, viewZoom],
      });

  void _read(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    theme = const ['dark', 'light', 'contrast'].contains(j['theme'])
        ? j['theme'] as String
        : 'dark';
    metric = j['metric'] != false;
    liveries = j['liveries'] != false;
    photos = j['photos'] == true;
    background = j['background'] != false;
    prayers = j['prayers'] != false;
    backup = j['backup'] != false;
    weather = j['weather'] != false;
    updates = j['updates'] != false;
    labels = {for (final l in (j['labels'] ?? const []) as List) '$l'};
    tagNames = [for (final t in (j['tags'] ?? const []) as List) '$t'];
    favs = [
      for (final f in (j['favs'] ?? const []) as List)
        if (Favourite.fromJson(f) case final v?) v
    ];
    final v = j['view'];
    if (v is List && v.length == 3 && v.every((e) => e is num)) {
      viewLat = (v[0] as num).toDouble();
      viewLon = (v[1] as num).toDouble();
      viewZoom = (v[2] as num).toDouble();
    }
  }

  Future<void> _queue = Future.value();

  /// Writes a new file first and swaps it in, so a crash cannot leave half a
  /// file behind.
  Future<void> save() {
    if (state != StoreState.ready) return Future.value();
    return _queue = _queue.catchError((_) {}).then((_) async {
      final j = {
        'v': 1,
        if (_salt != null) 's': _salt,
        ...await Vault.seal(_write(), _key!)
      };
      final tmp = File('${_file.path}.new');
      await tmp.writeAsString(jsonEncode(j), flush: true);
      await tmp.rename(_file.path);
    });
  }

  void change(void Function() f) {
    f();
    notifyListeners();
    save();
  }

  Favourite? fav(FavKind k, String id) {
    for (final f in favs) {
      if (f.kind == k && f.id == id) return f;
    }
    return null;
  }

  void toggle(FavKind k, String id) => change(() {
        final f = fav(k, id);
        f == null ? favs.add(Favourite(k, id)) : favs.remove(f);
      });

  Future<String> makeBackup(String password) => Vault.backup(_write(), password);

  /// Adds what the backup has to what is already here; nothing is removed.
  Future<int> mergeBackup(String file, String password) async {
    final text = await Vault.openBackup(file, password);
    final j = jsonDecode(text) as Map<String, dynamic>;
    var added = 0;
    change(() {
      for (final t in (j['tags'] ?? const []) as List) {
        if (!tagNames.contains(t)) tagNames.add('$t');
      }
      for (final r in (j['favs'] ?? const []) as List) {
        final f = Favourite.fromJson(r);
        if (f == null) continue;
        final have = fav(f.kind, f.id);
        if (have == null) {
          favs.add(f);
          added++;
        } else {
          have.tags.addAll(f.tags);
        }
      }
    });
    return added;
  }
}
