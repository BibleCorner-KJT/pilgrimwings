// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'net.dart';
import 'i18n.dart';
import 'app.dart';
import 'store.dart';
import 'version.dart';

/// Looks for a newer version on the project's own GitHub page. Nothing about
/// the person or the phone is sent. Android itself refuses any file that is
/// not signed with the same key as the installed app.
/// What came out of looking for a new version.
enum UpdateFound { ready, newest, unreachable }

class Updater extends ChangeNotifier {
  static const _base =
      'https://raw.githubusercontent.com/BibleCorner-KJT/pilgrimwings/bundle/';
  String? version;
  String _file = '', _sum = '';
  double? progress;

  static bool newer(String a, String b) {
    List<int> n(String s) => [for (final p in s.split('.')) int.tryParse(p) ?? 0];
    final x = n(a), y = n(b);
    for (var i = 0; i < 3; i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d > 0;
    }
    return false;
  }

  Future<UpdateFound> check() async {
    if (live.paused) return UpdateFound.newest;
    if (Platform.isMacOS) return _mac();
    // On Linux the software centre updates the app, on an iPhone the App Store.
    if (!Platform.isAndroid) return UpdateFound.newest;
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      Net.ask(Uri.parse(_base));
      final res = await (await http.getUrl(Uri.parse('${_base}version.json'))).close();
      if (res.statusCode != 200) return UpdateFound.unreachable;
      final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
      final v = '${j['version']}', f = '${j['apk']}', s = '${j['sha256']}';
      if (!RegExp(r'^safe-travels-[0-9.]+\.apk$').hasMatch(f) || !newer(v, appVersion)) {
        return UpdateFound.newest;
      }
      version = v;
      _file = f;
      _sum = s;
      notifyListeners();
      return UpdateFound.ready;
    } catch (_) {
      return UpdateFound.unreachable;
    } finally {
      http.close(force: true);
    }
  }

  /// A Mac gets its new file from the same public place as the website.
  static const macFile = 'https://raw.githubusercontent.com/BibleCorner-KJT/pilgrimwings/releases/KJT-PilgrimWings-mac.dmg';
  static const _list = 'https://raw.githubusercontent.com/BibleCorner-KJT/pilgrimwings/releases/latest.json';

  /// The version for the Mac in that list, when it is newer than [have].
  static String? macIn(String list, String have) {
    final j = jsonDecode(list), m = j is Map ? j['mac'] : null, v = m is Map ? m['version'] : null;
    return v is String && RegExp(r'^\d+\.\d+(\.\d+)?$').hasMatch(v) && newer(v, have) ? v : null;
  }

  Future<UpdateFound> _mac() async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      Net.ask(Uri.parse(_list));
      final res = await (await http.getUrl(Uri.parse(_list))).close();
      if (res.statusCode != 200) return UpdateFound.unreachable;
      final v = macIn(await res.transform(utf8.decoder).join(), appVersion);
      if (v == null) return UpdateFound.newest;
      version = v;
      notifyListeners();
      return UpdateFound.ready;
    } catch (_) {
      return UpdateFound.unreachable;
    } finally {
      http.close(force: true);
    }
  }

  Future<void> install() async {
    if (version == null || progress != null) return;
    progress = 0;
    notifyListeners();
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      Net.ask(Uri.parse(_base));
      final res = await (await http.getUrl(Uri.parse('$_base$_file'))).close();
      if (res.statusCode != 200) throw const HttpException('missing');
      final out = File('${(await getTemporaryDirectory()).path}/update.apk');
      final sink = out.openWrite(), hash = Sha256().newHashSink();
      var got = 0;
      await for (final part in res) {
        sink.add(part);
        hash.add(part);
        got += part.length;
        final p = res.contentLength > 0 ? got / res.contentLength : 0.0;
        if (p - progress! > .02) {
          progress = p;
          notifyListeners();
        }
      }
      await sink.close();
      hash.close();
      final sum = [
        for (final b in (await hash.hash()).bytes) b.toRadixString(16).padLeft(2, '0')
      ].join();
      if (sum != _sum) {
        await out.delete();
        say(tr('The download was damaged and has been deleted. Please try again.'));
        return;
      }
      await Native.install(out.path);
    } catch (_) {
      say(tr('The update could not be downloaded. Please try again later.'));
    } finally {
      http.close(force: true);
      progress = null;
      notifyListeners();
    }
  }
}

final updater = Updater();
