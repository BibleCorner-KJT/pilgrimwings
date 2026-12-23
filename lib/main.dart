import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import 'app.dart';
import 'live.dart';
import 'offline.dart';
import 'screens/lists.dart';
import 'screens/home.dart';
import 'screens/map_screen.dart';
import 'screens/ticket.dart';
import 'screens/find.dart';
import 'store.dart';
import 'sync.dart';
import 'update.dart';
import 'widgets.dart';
import 'world.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
        ['Safe Travels', 'tar1090'], await rootBundle.loadString('LICENSE'));
    yield LicenseEntryWithLineBreaks(
        ['Animal and weather symbols: Noto Emoji', 'Google'],
        await rootBundle.loadString('assets/LICENSE-noto-emoji.txt'));
    yield LicenseEntryWithLineBreaks(
        ['Flags: flag-icons'], await rootBundle.loadString('assets/LICENSE-flag-icons.txt'));
    yield LicenseEntryWithLineBreaks(
        ['B612'], await rootBundle.loadString('fonts/OFL-B612.txt'));
    yield LicenseEntryWithLineBreaks(['Hanken Grotesk'],
        await rootBundle.loadString('fonts/OFL-HankenGrotesk.txt'));
  });
  tzdata.initializeTimeZones();
  store = Store();
  final data = Offline.load(), extra = World.load();
  await store.start();
  offline = await data;
  world = await extra;
  await world.loadIndex();
  live = Live(offline);
  runApp(const SafeTravels());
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
    if (s == AppLifecycleState.resumed) _shared();
  }

  /// A ticket that was shared from an email or a file app.
  Future<void> _shared() async {
    if (store.state != StoreState.ready) return;
    try {
      final b = await Native.shared();
      if (b != null && b.isNotEmpty) go(TicketScreen(file: b));
    } catch (_) {
      say('That file could not be opened');
    }
  }

  bool _open = false;
  String _look = '';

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
        final look = '${store.theme}${store.metric}';
        if (_look.isNotEmpty && look != _look) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _redraw());
        }
        _look = look;
        if (store.state == StoreState.ready && !_open) {
          _open = true;
          mainCamera = firstCamera();
          watcher.start();
          syncer = Syncer(store)..start();
          if (store.updates) updater.check();
          WidgetsBinding.instance.addPostFrameCallback((_) => _shared());
        }
        return MaterialApp(
            title: 'Safe Travels',
            navigatorKey: nav,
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

class Shell extends StatelessWidget {
  const Shell({super.key});

  static const _tabs = [
    (Icons.map_outlined, Icons.map_rounded, 'Map'),
    (Icons.connecting_airports_rounded, Icons.connecting_airports_rounded, 'Airports'),
    (Icons.star_outline_rounded, Icons.star_rounded, 'Favourites'),
    (Icons.tune_rounded, Icons.tune_rounded, 'Filters'),
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
  ];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
      valueListenable: tab,
      builder: (context, t, _) => PopScope(
          canPop: t == homeTab,
          onPopInvokedWithResult: (did, _) {
            if (!did) tab.value = homeTab;
          },
          child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: pal.brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
              child: Scaffold(
                  backgroundColor: pal.surface,
                  body: IndexedStack(index: t, children: [
                    TickerMode(enabled: t == 0, child: const MapScreen()),
                    const AirportsScreen(),
                    const FavouritesScreen(),
                    const FilterScreen(tabbed: true),
                    const HomeScreen(),
                  ]),
                  bottomNavigationBar: Container(
                      decoration: BoxDecoration(
                          color: pal.surface,
                          border: Border(top: BorderSide(color: pal.line))),
                      child: SafeArea(
                          top: false,
                          child: Row(children: [
                            for (final i in const [homeTab, 0, 1, 2, 3])
                              if (_tabs[i] case (final icon, final full, final name))
                              Expanded(
                                  child: Semantics(
                                      selected: i == t,
                                      button: true,
                                      child: InkWell(
                                          onTap: () => tab.value = i,
                                          child: ConstrainedBox(
                                              constraints: const BoxConstraints(minHeight: 64),
                                              child: Column(
                                                  mainAxisSize: MainAxisSize.min,
                                                  mainAxisAlignment: MainAxisAlignment.center,
                                                  children: [
                                                    ListenableBuilder(
                                                        listenable: filter,
                                                        builder: (_, child) => Badge(
                                                            isLabelVisible:
                                                                i == 3 && filter.count > 0,
                                                            label: Text('${filter.count}'),
                                                            backgroundColor: pal.accent,
                                                            textColor: pal.onAccent,
                                                            child: child),
                                                        child: Icon(i == t ? full : icon,
                                                            color: i == t
                                                                ? pal.accent
                                                                : pal.muted)),
                                                    const SizedBox(height: 2),
                                                    Text(name,
                                                        maxLines: 1,
                                                        style: txt(13,
                                                            w: 600,
                                                            c: i == t ? pal.accent : pal.muted)),
                                                  ]))))),
                          ])))))));
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final c = TextEditingController();
  String? note;
  bool busy = false;

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (busy || c.text.isEmpty) return;
    setState(() => busy = true);
    final ok = await store.unlock(c.text);
    if (!mounted || ok) return;
    setState(() {
      busy = false;
      note = 'That is not the password';
      c.clear();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: pal.sea,
      body: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(26),
                                child: Image.asset('assets/icon.png', width: 112))),
                        const SizedBox(height: 20),
                        Text('Safe Travels',
                            textAlign: TextAlign.center, style: txt(32, w: 700)),
                        const SizedBox(height: 24),
                        TextField(
                            controller: c,
                            obscureText: true,
                            autofocus: true,
                            enableSuggestions: false,
                            autocorrect: false,
                            style: txt(18),
                            onSubmitted: (_) => _go(),
                            decoration: InputDecoration(
                                labelText: 'Password',
                                errorText: note,
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(16)))),
                        const SizedBox(height: 14),
                        BigButton(busy ? 'Opening' : 'Open', busy ? null : _go),
                      ])))));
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
                    Text('Your saved favourites could not be opened',
                        style: txt(26, w: 700, h: 1.2)),
                    const SizedBox(height: 12),
                    Text(
                        'You can start with an empty list. The old file is kept, not deleted. If you made a backup, restore it afterwards in Settings.',
                        style: txt(17, c: pal.muted)),
                    const SizedBox(height: 24),
                    BigButton('Start with an empty list', store.startFresh),
                  ]))));
}
