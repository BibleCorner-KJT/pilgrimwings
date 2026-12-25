// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'i18n.dart';
import 'screens/find.dart';
import 'screens/home.dart';
import 'screens/lists.dart';
import 'screens/map_screen.dart';
import 'screens/menu.dart';
import 'screens/passport.dart';
import 'screens/pilgrim.dart';
import 'screens/timeline.dart' show emergencyInk;
import 'screens/trips.dart';
import 'update.dart';
import 'widgets.dart';

/// Every page that can stand in the bar below. Its number is the one in
/// [tab]; the map has always been 0.
final tabPages = <String, (int, IconData, IconData, String, Widget Function())>{
  'map': (0, Icons.map_outlined, Icons.map_rounded, 'Map', () => const MapScreen()),
  'airports': (1, Icons.connecting_airports_rounded, Icons.connecting_airports_rounded, 'Airports', () => const AirportsScreen()),
  'favourites': (2, Icons.star_outline_rounded, Icons.star_rounded, 'Favourites', () => const FavouritesScreen()),
  'trips': (tripsTab, Icons.work_outline_rounded, Icons.work_rounded, 'Trips', () => const TripsScreen()),
  'home': (homeTab, Icons.home_outlined, Icons.home_rounded, 'Home', () => const HomeScreen()),
  'more': (5, Icons.grid_view_outlined, Icons.grid_view_rounded, 'More', () => const MoreScreen()),
  'passport': (6, Icons.import_contacts_rounded, Icons.import_contacts_rounded, 'Passport', () => const PassportScreen()),
  'pilgrim': (7, Icons.church_outlined, Icons.church_rounded, 'Pilgrim', () => const PilgrimScreen()),
  'search': (8, Icons.search_rounded, Icons.search_rounded, 'Find', () => const FindScreen()),
};

/// The bar at the bottom stays on every page; what is opened from a page is
/// shown above it.
class Shell extends StatelessWidget {
  const Shell({super.key});

  static void _to(int i) {
    nav.currentState?.popUntil((r) => r.isFirst);
    tab.value = i;
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (did) return;
        if (nav.currentState?.canPop() ?? false) {
          nav.currentState!.maybePop();
        } else if (tab.value != homeTab) {
          tab.value = homeTab;
        } else {
          SystemNavigator.pop();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: pal.brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: Scaffold(
              backgroundColor: pal.surface,
              body: Navigator(
                  key: nav,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const _Tabs())),
              bottomNavigationBar: ListenableBuilder(
                  listenable: Listenable.merge([tab, store, updater]),
                  builder: (context, _) {
                    final names = ['home', ...store.bar, 'more'];
                    final at = tab.value;
                    final here = names.any((n) => tabPages[n]!.$1 == at);
                    return Container(
                        decoration: BoxDecoration(
                            color: pal.surface, border: Border(top: BorderSide(color: pal.line))),
                        child: SafeArea(
                            top: false,
                            child: Row(children: [
                              for (final n in names)
                                if (tabPages[n] case (final i, final icon, final full, final name, _)?)
                                  Expanded(child: _item(i, icon, full, name, i == at || !here && n == 'more')),
                            ])));
                  }))));

  Widget _item(int i, IconData icon, IconData full, String name, bool on) => Semantics(
      selected: on,
      button: true,
      child: InkWell(
          onTap: () => _to(i),
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                i == tripsTab
                    ? SuitcaseIcon(on ? pal.accent : pal.muted, full: on)
                    : Badge(
                        isLabelVisible: name == 'More' && updater.version != null,
                        smallSize: 10,
                        backgroundColor: emergencyInk,
                        child: Icon(on ? full : icon, color: on ? pal.accent : pal.muted)),
                const SizedBox(height: 2),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(tr(name), maxLines: 1, style: txt(13, w: 600, c: on ? pal.accent : pal.muted)))),
              ]))));
}

/// The pages of the bar. One that was opened stays as it was left.
class _Tabs extends StatefulWidget {
  const _Tabs();
  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> {
  // The map is always there, because it also fetches the planes.
  final _seen = {0};

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
      valueListenable: tab,
      builder: (context, t, _) {
        _seen.add(t);
        final all = tabPages.values.toList()..sort((a, b) => a.$1.compareTo(b.$1));
        return IndexedStack(index: t, children: [
          for (final (i, _, _, _, page) in all)
            _seen.contains(i) ? TickerMode(enabled: i == t, child: page()) : const SizedBox.shrink(),
        ]);
      });
}
