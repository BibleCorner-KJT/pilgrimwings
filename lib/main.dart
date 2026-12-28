// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import 'app.dart';
import 'live.dart';
import 'net.dart';
import 'offline.dart';
import 'i18n.dart';
import 'screens/lists.dart';
import 'screens/lock.dart';
import 'shell.dart';
import 'screens/map_screen.dart';
import 'screens/ticket.dart';
import 'speed.dart';
import 'store.dart';
import 'sync.dart';
import 'update.dart';
import 'widgets.dart';
import 'world.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  speed.mark('start');
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['KJT PilgrimWings'], await rootBundle.loadString('NOTICE'));
    yield LicenseEntryWithLineBreaks(['KJT PilgrimWings: the name and the icon'], await rootBundle.loadString('TRADEMARK.md'));
    yield LicenseEntryWithLineBreaks(
        ['KJT PilgrimWings', 'tar1090'], await rootBundle.loadString('LICENSE'));
    yield LicenseEntryWithLineBreaks(
        ['Animal and weather symbols: Noto Emoji', 'Google'],
        await rootBundle.loadString('assets/LICENSE-noto-emoji.txt'));
    yield LicenseEntryWithLineBreaks(
        ['Flags: flag-icons'], await rootBundle.loadString('assets/LICENSE-flag-icons.txt'));
    yield LicenseEntryWithLineBreaks(
        ['B612'], await rootBundle.loadString('fonts/OFL-B612.txt'));
    yield LicenseEntryWithLineBreaks(['Hanken Grotesk'],
        await rootBundle.loadString('fonts/OFL-HankenGrotesk.txt'));
    yield LicenseEntryWithLineBreaks(
        ['Noto Sans Arabic'], await rootBundle.loadString('fonts/OFL-NotoSansArabic.txt'));
    yield LicenseEntryWithLineBreaks(
        ['Noto Sans'], await rootBundle.loadString('fonts/OFL-NotoSans.txt'));
    yield LicenseEntryWithLineBreaks(
        ['Tesseract', 'Leptonica'], await rootBundle.loadString('assets/ocr/LICENSE'));
  });
  tzdata.initializeTimeZones();
  store = Store();
  // Everything is read at the same time; nothing waits for its neighbour.
  final data = Offline.load(), extra = World.load(), words = loadLanguages();
  await store.start();
  speed.mark('data');
  // An unlocked store knows where the map was; with a password it does not yet.
  final soon = store.state == StoreState.ready && !Net.off && store.viewLat != null && store.viewLon != null
      ? Live.early(store.viewLat!, store.viewLon!, store.viewZoom ?? 6, backup: store.backup)
      : null;
  offline = await data;
  live = Live(offline)..useBackup = store.backup;
  if (soon != null) live.ahead(soon);
  speed.mark('airports');
  await words;
  world = await extra;
  speed.mark('world');
  runApp(const SafeTravels());
  WidgetsBinding.instance.addPostFrameCallback((_) => speed.mark('screen'));
}

class SafeTravels extends StatefulWidget {
  const SafeTravels({super.key});
  @override
  State<SafeTravels> createState() => _SafeTravelsState();
}

class _SafeTravelsState extends State<SafeTravels> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) _left = DateTime.now();
    if (s == AppLifecycleState.resumed) {
      final l = _left, now = DateTime.now();
      _left = null;
      if (l != null && store.hasPassword && now.isAfter(store.awayUntil) &&
          now.difference(l) >= Duration(minutes: store.lockAfter)) {
        final c = nav.currentContext;
        if (c != null) Navigator.of(c, rootNavigator: true).popUntil((r) => r.isFirst);
        store.lock();
        return;
      }
      _shared();
    }
  }

  /// A ticket that was shared from an email or a file app.
  Future<void> _shared() async {
    if (store.state != StoreState.ready) return;
    try {
      final l = await Native.shared();
      if (l.isNotEmpty) {
        // A game lies over everything else.
        final c = nav.currentContext;
        if (c != null) Navigator.of(c, rootNavigator: true).popUntil((r) => r.isFirst);
        go(TicketScreen(files: l));
      }
    } catch (_) {
      say(tr('That file could not be opened'));
    }
  }

  DateTime? _left;
  bool _open = false;
  bool? _hidden;
  String _look = '', _spoken = '';

  /// Parts of the screen that never change are kept by Flutter as they are,
  /// so after a change of theme or units everything is drawn once more.
  void _redraw() {
    void again(Element e) {
      e.markNeedsBuild();
      e.visitChildren(again);
    }

    if (mounted) (context as Element).visitChildren(again);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        useLanguage(store.language);
        final look = '${store.theme}${store.units}${store.language}';
        if (_look.isNotEmpty && look != _look) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _redraw());
        }
        if (_spoken != lang) {
          _spoken = lang;
          Native.language({for (final w in [...androidWords, 'Stop']) w: tr(w)});
        }
        _look = look;
        if (_hidden != store.hasPassword) {
          _hidden = store.hasPassword;
          Native.hideRecent(store.hasPassword);
        }
        if (store.state == StoreState.ready && !_open) {
          _open = true;
          mainCamera = firstCamera();
          watcher.start();
          syncer = Syncer(store)..start();
          if (store.updates) updater.check();
          WidgetsBinding.instance.addPostFrameCallback((_) => _shared());
        }
        return MaterialApp(
            title: 'KJT PilgrimWings',
            locale: Locale(lang),
            supportedLocales: [for (final l in languages.keys) Locale(l)],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            debugShowCheckedModeBanner: false,
            theme: themeOf(pal),
            home: switch (store.state) {
              StoreState.ready => const Shell(),
              StoreState.locked => const LockScreen(),
              StoreState.damaged => const DamagedScreen(),
              StoreState.loading => const SizedBox.shrink(),
            });
      });
}

class DamagedScreen extends StatelessWidget {
  const DamagedScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: pal.surface,
      body: SafeArea(
          child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(tr('Your saved favourites could not be opened'),
                        style: txt(26, w: 700, h: 1.2)),
                    const SizedBox(height: 12),
                    Text(
                        tr('You can start with an empty list. The old file is kept, not deleted. If you made a backup, restore it afterwards in Settings.'),
                        style: txt(17, c: pal.muted)),
                    const SizedBox(height: 24),
                    BigButton('Start with an empty list', store.startFresh),
                  ]))));
}
