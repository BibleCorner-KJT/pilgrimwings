// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import 'net.dart';
import 'i18n.dart';
import 'store.dart';
import 'version.dart';

/// The key that opens the same favourites on every device. It is made on the
/// device from 160 random bits and never sent anywhere: the website only gets
/// two fingerprints worked out from it, and data that is already locked.
class SyncKey {
  static const _abc = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const length = 32;
  final String raw;
  const SyncKey._(this.raw);

  factory SyncKey.make() {
    final r = math.Random.secure();
    return SyncKey._([for (var i = 0; i < length; i++) _abc[r.nextInt(32)]].join());
  }

  /// Accepts the key with or without lines, spaces and small letters.
  static SyncKey? read(String s) {
    var t = s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (t.length == length + 2 && t.startsWith('ST')) t = t.substring(2);
    return t.length == length && t.split('').every(_abc.contains) ? SyncKey._(t) : null;
  }

  String get shown => 'ST-${[
        for (var i = 0; i < length; i += 4) raw.substring(i, i + 4)
      ].join('-')}';

  Future<List<int>> _part(String what) async => (await Hkdf(
              hmac: Hmac.sha256(), outputLength: 32)
          .deriveKey(
              secretKey: SecretKey(utf8.encode(raw)),
              nonce: utf8.encode('safe-travels sync v1'),
              info: utf8.encode(what)))
      .extractBytes();
  static String _hex(List<int> b) =>
      [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

  Future<String> get box async => _hex(await _part('box'));
  Future<String> get token async => _hex(await _part('token'));
  Future<List<int>> get lock => _part('lock');
}

/// What the devices keep the same: favourites, trips, travellers, passports.
typedef Doc = Map<String, dynamic>;

/// Brings two changed copies together. [base] is what both had last time, so
/// something removed on one device is not brought back by the other.
Doc mergeDocs(Doc base, Doc mine, Doc theirs) {
  final out = <String, dynamic>{};
  for (final k in {...theirs.keys, ...mine.keys}) {
    final b = jsonEncode(base[k]), m = jsonEncode(mine[k]), t = jsonEncode(theirs[k]);
    // Changed here since last time: this device decides. Otherwise the other.
    final v = m != b ? (mine[k] ?? (t != b ? theirs[k] : null)) : theirs[k];
    if (v != null) out[k] = v;
  }
  return out;
}

class SyncProblem implements Exception {
  final String text;
  const SyncProblem(this.text);
}

class Syncer extends ChangeNotifier {
  static const home = 'https://knowingjesus.today/wp-admin/admin-ajax.php?action=kjtb_travel';
  final Store store;

  /// Sends one question to the website; replaced in the tests.
  Future<(int, Map<String, dynamic>)> Function(Map<String, String>) ask;
  Syncer(this.store, {Future<(int, Map<String, dynamic>)> Function(Map<String, String>)? ask})
      : ask = ask ?? _post;

  bool busy = false;
  String problem = '';
  DateTime? last;
  Timer? _soon, _often;
  bool _quiet = false;

  bool get on => store.syncKey.isNotEmpty;
  SyncKey? get key => SyncKey.read(store.syncKey);

  static Future<(int, Map<String, dynamic>)> _post(Map<String, String> f) async {
    final http = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..userAgent = appAgent;
    try {
      Net.ask(Uri.parse(home));
      final req = await http.postUrl(Uri.parse(home));
      req.followRedirects = false;
      req.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
      req.write([
        for (final e in f.entries)
          '${e.key}=${Uri.encodeQueryComponent(e.value)}'
      ].join('&'));
      final res = await req.close().timeout(const Duration(seconds: 25));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 25));
      final j = jsonDecode(body);
      return (res.statusCode, j is Map<String, dynamic> ? j : <String, dynamic>{});
    } finally {
      http.close(force: true);
    }
  }

  void start() {
    store.addListener(_changed);
    if (on) {
      _clock();
      run();
    }
  }

  void _clock() => _often ??= Timer.periodic(const Duration(minutes: 10), (_) => run());

  void _changed() {
    if (!on || _quiet) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 6), () {
      if (Store.docText(store.syncDoc()) != Store.docText(store.syncBase)) run();
    });
  }

  Future<void> turnOn(SyncKey k, {required bool fresh}) async {
    if (!fresh) {
      final r = await _call({'op': 'get'}, k);
      if ((r['rev'] as int? ?? 0) == 0) {
        throw const SyncProblem('No saved copy belongs to this key. Check every letter.');
      }
    }
    store.change(() {
      store.syncEnded = false;
      store.syncKey = k.raw;
      store.syncBase = {};
    });
    await run(rethrowing: true).then((_) => _clock()).catchError((Object e) {
      if (fresh) store.change(() => store.syncKey = '');
      throw e;
    });
  }

  /// This device stops; the others and the website are left as they are.
  void turnOff() {
    _often?.cancel();
    _often = null;
    _soon?.cancel();
    store.change(() {
      store.syncKey = '';
      store.syncBase = {};
    });
  }

  Future<void> erase() async {
    final k = key;
    if (k == null) return;
    await _call({'op': 'del'}, k);
    turnOff();
  }

  Future<Map<String, dynamic>> _call(Map<String, String> f, SyncKey k) async {
    final (int, Map<String, dynamic>) r;
    try {
      r = await ask({...f, 'id': await k.box, 'token': await k.token});
    } catch (_) {
      throw const SyncProblem('The website could not be reached.');
    }
    final (code, j) = r;
    final d = j['data'] is Map ? (j['data'] as Map).cast<String, dynamic>() : <String, dynamic>{};
    if (code == 200 && j['success'] == true) return d;
    if (code == 409) return {'changed': true};
    throw SyncProblem(code == 429
        ? tr('Too many tries. Wait an hour.')
        // A plain 400 without a reason means that the site does not know the question.
        : tr('The website is not ready for sync yet. Its newest KJT Local Bible plugin has to be installed first. (Code {0})',
            ['$code${d['code'] is String ? ' ${d['code']}' : ''}']));
  }

  Future<void> run({bool rethrowing = false}) async {
    final k = key;
    if (k == null || busy || store.state != StoreState.ready) return;
    busy = true;
    notifyListeners();
    try {
      for (var again = 0; again < 4; again++) {
        final r = await _call({'op': 'get'}, k);
        final rev = r['rev'] as int? ?? 0;
        final box = '${r['data'] ?? ''}';
        if (rev == 0 && store.syncBase.isNotEmpty) {
          // There was a copy and now it is gone: another device deleted it.
          // This one stops too instead of putting it back; its flights stay.
          _quiet = true;
          turnOff();
          store.change(() => store.syncEnded = true);
          return;
        }
        final theirs = rev == 0 ? <String, dynamic>{} : await _open(box, k);
        final mine = store.syncDoc();
        // An empty website (a new key, or a box that expired) never removes
        // anything here.
        final all = rev == 0 ? mine : mergeDocs(store.syncBase, mine, theirs);
        if (rev == 0 || jsonEncode(_sorted(all)) != jsonEncode(_sorted(theirs))) {
          final p = await _call(
              {'op': 'put', 'rev': '$rev', 'data': await _close(all, k)}, k);
          // Another device was faster: look again and bring both together.
          if (p['changed'] == true) continue;
        }
        if (store.syncKey != k.raw) return;
        _quiet = true;
        // What was changed here while the website was answering is kept.
        store.takeSync(all, mergeDocs(mine, store.syncDoc(), all));
        _quiet = false;
        problem = '';
        last = DateTime.now();
        return;
      }
      throw const SyncProblem('Another device is saving. It is tried again later.');
    } on SyncProblem catch (e) {
      problem = e.text;
      if (rethrowing) rethrow;
    } catch (_) {
      problem = tr('The saved copy could not be opened. Nothing was changed.');
      if (rethrowing) throw SyncProblem(problem);
    } finally {
      _quiet = false;
      busy = false;
      notifyListeners();
    }
  }

  static Doc _sorted(Doc d) => {for (final k in d.keys.toList()..sort()) k: d[k]};

  static Future<String> _close(Doc d, SyncKey k) async {
    final text = jsonEncode(d), big = text.length > 150000;
    final s = await Vault.seal(big ? base64Encode(gzip.encode(utf8.encode(text))) : text, await k.lock);
    return '${s['n']}.${s['c']}.${s['m']}${big ? '.gz' : ''}';
  }

  static Future<Doc> _open(String s, SyncKey k) async {
    final p = s.split('.');
    final text = await Vault.open({'n': p[0], 'c': p[1], 'm': p[2]}, await k.lock);
    return jsonDecode(p.length > 3 ? utf8.decode(gzip.decode(base64Decode(text))) : text) as Map<String, dynamic>;
  }
}

late Syncer syncer;
