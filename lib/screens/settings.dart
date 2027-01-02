// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../i18n.dart';
import '../me.dart';
import '../shell.dart';
import '../speed.dart';
import '../store.dart';
import '../sync.dart';
import '../update.dart';
import '../version.dart';
import '../widgets.dart';
import 'credits.dart';
import 'devices.dart';
import 'lock.dart';
import 'menu.dart';
import 'note.dart';
import 'privacy.dart';
import 'real.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<String?> _newPassword(BuildContext context, String title, String body) async {
    final a = await askText(context, title, secret: true, ok: tr('Next'), body: body);
    if (a == null) return null;
    if (a.length < 6) {
      say(tr('Use at least 6 characters'));
      return null;
    }
    if (!context.mounted) return null;
    final b = await askText(context, tr('Type it again'), secret: true);
    if (b == null) return null;
    if (a != b) {
      say(tr('The two did not match'));
      return null;
    }
    return a;
  }

  Future<void> _backup(BuildContext context) async {
    waitForReturn();
    final p = await _newPassword(context, tr('Password for the backup'),
        tr('You need this password to open the backup. It cannot be recovered.'));
    if (p == null) return;
    say(tr('Preparing the backup'));
    final text = await store.makeBackup(p);
    final d = DateTime.now();
    final name =
        'safe-travels-${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}.backup';
    try {
      if (isPhone) {
        if (!await Native.saveFile(name, text)) return;
      } else {
        final to = await getSaveLocation(suggestedName: name);
        if (to == null) return;
        await File(to.path).writeAsString(text, flush: true);
      }
      say(tr('Backup saved'));
    } catch (_) {
      say(tr('The backup could not be saved there'));
    }
  }

  Future<void> _restore(BuildContext context) async {
    waitForReturn();
    try {
      final f = await openFile();
      if (f == null || !context.mounted) return;
      final text = utf8.decode(await f.readAsBytes());
      if (!context.mounted) return;
      final p = await askText(context, tr('Password of the backup'),
          secret: true, ok: tr('Open'), body: tr('Trips, people, favourites, your packing list and your passport are added to what you have. Nothing is removed. Colours and other settings stay as they are here.'));
      if (p == null) return;
      say(tr('Opening the backup'));
      final n = await store.mergeBackup(text, p);
      say(n == 0 ? tr('Everything was already here') : tr('Added {0} favourites', [n]));
    } on WrongPassword {
      say(tr('That password does not open this backup'));
    } catch (_) {
      say(tr('That file is not a PilgrimWings backup'));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => Page2('Settings', [
            AlsoHere([('My devices', () => go(const DevicesScreen())), ('Privacy', () => go(const PrivacyScreen()))]),
            Heading(tr('Language')),
            Wrap(spacing: 8, runSpacing: 8, children: [
              Chip2(tr('As on this device'), store.language == 'auto', () => store.change(() => store.language = 'auto')),
              for (final e in languages.entries)
                Chip2(e.value, store.language == e.key, () => store.change(() => store.language = e.key)),
            ]),
            Heading(tr('Units')),
            for (final (k, name) in const [('speed', 'Speed'), ('height', 'Altitude'), ('distance', 'Distance'), ('temperature', 'Temperature')])
              Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    Expanded(flex: 2, child: Text(tr(name), style: txt(16, w: 600))),
                    Expanded(
                        flex: 3,
                        child: Segments(
                            // In words where the sign alone may be unknown.
                            [for (final u in Store.unitChoices[k]!) tr(const {'kt': 'knots', 'm': 'metres', 'ft': 'feet', 'mi': 'miles', 'nm': 'sea miles', '°C': '\u200e°C', '°F': '\u200e°F'}[u] ?? u)],
                            Store.unitChoices[k]!.indexOf(store.unit(k)),
                            (i) => store.change(() => store.units = {...store.units, k: Store.unitChoices[k]![i]}))),
                  ])),
            Heading(tr('Bar at the bottom')),
            Text(tr('Home and More always stay. Choose the three between them.'), style: txt(15, c: pal.muted)),
            const SizedBox(height: 8),
            for (var i = 0; i < 3; i++)
              Row(children: [
                SizedBox(width: 34, child: Text('${i + 2}', style: figure(17, c: pal.muted))),
                Expanded(
                    child: DropdownButton<String>(
                        isExpanded: true,
                        value: store.bar[i],
                        dropdownColor: pal.raised,
                        style: txt(16, w: 700),
                        items: [
                          for (final n in Store.barChoices)
                            DropdownMenuItem(
                                value: n,
                                child: Row(children: [
                                  n == 'trips' ? SuitcaseIcon(pal.accent, size: 22) : Icon(tabPages[n]!.$2, color: pal.accent, size: 22),
                                  const SizedBox(width: 12),
                                  Text(tr(tabPages[n]!.$4), style: txt(16, w: 700)),
                                ]))
                        ],
                        onChanged: (v) => store.change(() {
                              // Choosing one that is there already swaps the two.
                              final next = [...store.bar], at = next.indexOf(v!);
                              if (at >= 0) next[at] = next[i];
                              next[i] = v;
                              store.bar = next;
                            }))),
              ]),
            const Heading('Show on plane labels'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final l in const ['Flight', 'Airline', 'Route', 'Aircraft', 'Altitude', 'Speed'])
                Chip2(l, store.labels.contains(l), () => store.change(() {
                      if (!store.labels.remove(l)) store.labels.add(l);
                    })),
            ]),
            const SizedBox(height: 6),
            Text(tr('Labels appear when you zoom in.'), style: txt(14, c: pal.muted)),
            const SizedBox(height: 8),
            ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Map look'), style: txt(16, w: 700)),
                subtitle: Text(tr('Theme, colours, landmarks, animals, weather, night'),
                    style: txt(14, c: pal.muted)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => go(const MapOptions())),
            const Heading('Following'),
            if (isPhone)
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: store.background,
                  onChanged: (v) => store.change(() => store.background = v),
                  title: Text(tr('Alerts when the app is closed'), style: txt(16, w: 700)),
                  subtitle: Text(tr('Shows a small notification while it watches, and stops after landing'),
                      style: txt(14, c: pal.muted))),
            if (Platform.isAndroid && store.background) const NoticeChoice(),
            if (isPhone)
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: store.wayDark,
                  onChanged: (v) {
                    store.change(() => store.wayDark = v);
                    if (!v) me.noDark();
                  },
                  title: Text(tr('Record my flight with the screen off'), style: txt(16, w: 700)),
                  subtitle: Text(
                      tr('Starts only when you tap the location sign on your own flight, and ends after the landing. Stop in the notification ends it for this flight only.'),
                      style: txt(14, c: pal.muted))),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: store.prayers,
                onChanged: (v) => store.change(() => store.prayers = v),
                title: Text(tr('Prayers for travellers'), style: txt(16, w: 700)),
                subtitle: Text(tr('A button on flights where you named someone. Prayers are always under More'),
                    style: txt(14, c: pal.muted))),
            const Heading('Privacy'),
            Material(
                color: pal.raised,
                borderRadius: BorderRadius.circular(22),
                child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(tr('Private on this device'), style: txt(19, w: 700)),
                      const SizedBox(height: 6),
                      Text(
                          tr('Names, favourites and tags are encrypted here. No account, no ads, no tracking.'),
                          style: txt(15, c: pal.muted)),
                      const SizedBox(height: 10),
                      BigButton('What the app connects to', () => go(const PrivacyScreen()),
                          quiet: true),
                      const SizedBox(height: 14),
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: store.private,
                          onChanged: store.setPrivate,
                          title: Text(tr('Private mode'), style: txt(16, w: 700)),
                          subtitle: Text(tr('The app asks nobody anything. Trips, maps, tickets, trains and games go on working.'), style: txt(14, c: pal.muted))),
                      const LockSettings(),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: BigButton('Save a backup', () => _backup(context))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: BigButton('Restore', () => _restore(context), quiet: true)),
                      ]),
                      const SizedBox(height: 10),
                      BigButton('Delete everything', () => deleteEverything(context), quiet: true, icon: Icons.delete_forever_outlined),
                    ]))),
            const Heading('About'),
            const UpdateNote(),
            if (!Platform.isLinux)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Check for an update now'), style: txt(16, w: 700)),
                  onTap: () async => say(switch (await updater.check()) {
                        UpdateFound.ready => tr('Version {0} is ready', [updater.version]),
                        UpdateFound.newest => tr('You have the newest version, {0}', [appVersion]),
                        UpdateFound.unreachable =>
                          tr('Could not look for a new version. Check your internet and try again.')
                      })),
            ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('How fast it is here'), style: txt(16, w: 700)),
                subtitle: Text(tr('Measured on this device, never sent'), style: txt(14, c: pal.muted)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => go(const SpeedScreen())),
            ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Aircraft shapes'), style: txt(16, w: 700)),
                subtitle: Text(tr('{0} outlines used on the map', [offline.shapes.length]),
                    style: txt(14, c: pal.muted)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => go(const ShapesScreen())),
            ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Data and licences'), style: txt(16, w: 700)),
                subtitle: Text(tr('KJT PilgrimWings™ {0}, free and open source. Made by the KJT team', [appVersion]),
                    style: txt(14, c: pal.muted)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => go(const CreditsScreen())),
          ]));
}

class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final row in const [
          [('dark', 'Dark'), ('light', 'Light'), ('colour', 'Colourful')],
          [('royal', 'Royal'), ('midnight', 'Midnight'), ('contrast', 'High contrast')],
        ])
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (i, (k, name)) in row.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _theme(k, name)),
                ]
              ])),
      ]);

    Widget _theme(String k, String name) {
    final p = Pal.byName(k), on = store.theme == k;
    return Semantics(
        selected: on,
        button: true,
        child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => store.change(() => store.theme = k),
            child: Column(children: [
              Container(
                  height: 84,
                  decoration: BoxDecoration(
                      color: p.fills == null ? p.land : null,
                      gradient: p.fills == null
                          ? null
                          : LinearGradient(
                              stops: const [0, .3, .3, .6, .6, 1],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                  for (final i in const [0, 0, 1, 1, 2, 2]) p.fills![i]
                                ]),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                          color: on ? pal.accent : pal.line, width: on ? 3 : 1.5)),
                  child: Center(
                      child: PlaneIcon(offline.shapes['b789']!,
                          size: 52, turn: 50, color: p.accent))),
              const SizedBox(height: 6),
              Text(tr(name), textAlign: TextAlign.center, style: txt(15, w: 600)),
            ])));
  }
}

class ShapesScreen extends StatelessWidget {
  const ShapesScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: pal.surface,
      body: SafeArea(
          child: Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(children: [
              SquareButton(Icons.arrow_back_rounded, tr('Back'), () => Navigator.of(context).pop()),
              const SizedBox(width: 14),
              Text(tr('Aircraft shapes'), style: txt(26, w: 700)),
            ])),
        Expanded(
            child: GridView.extent(
                maxCrossAxisExtent: 110,
                padding: const EdgeInsets.all(12),
                children: [
              for (final s in offline.shapes.values)
                Center(child: PlaneIcon(s, size: s.size * 1.6, color: pal.ink)),
            ])),
      ])));
}

/// Asks twice, because nothing can bring it back.
Future<void> deleteEverything(BuildContext context) async {
  Future<bool> ask(String title, String body, String yes) async =>
      await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
                  backgroundColor: pal.raised,
                  title: Text(title, style: txt(20, w: 700)),
                  content: Text(body, style: txt(16)),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'), style: txt(16, w: 700, c: pal.accent))),
                    TextButton(onPressed: () => Navigator.pop(c, true), child: Text(yes, style: txt(16, w: 700))),
                  ])) ??
      false;
  if (!await ask(tr('Delete everything?'),
      tr('Trips, trains, travellers, passports, favourites, stamps, game scores and settings are erased from this device. The app then closes and starts like new.'), tr('Go on'))) {
    return;
  }
  if (store.syncKey.isNotEmpty) {
    if (await ask(tr('Your locked copy on the website'),
        tr('You use My devices. Erase the locked copy on the website too? Your other devices keep their own data.'), tr('Erase it too'))) {
      try {
        await syncer.erase();
      } catch (_) {
        return say(tr('The website could not be reached. Nothing was deleted.'));
      }
    }
  }
  if (!context.mounted || !await ask(tr('Are you sure?'), tr('Nobody can bring it back, unless you saved a backup file.'), tr('Delete everything'))) return;
  await store.eraseAll();
}

/// Start and loading times on this very device, to find what is slow.
class SpeedScreen extends StatelessWidget {
  const SpeedScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: speed,
      builder: (_, __) => Page2('How fast it is here', [
            Text(tr('A picture of this page helps to find what is slow. It holds nothing private.'), style: txt(16)),
            const Heading('From the start of the app'),
            for (final (k, name) in const [
              ('start', 'App opened'), ('data', 'Your data read'), ('airports', 'Airports and maps read'),
              ('world', 'Pictures read'), ('screen', 'First page shown'), ('saved', 'Planes of last time on the map'),
              ('planes', 'First live planes arrived'), ('drawn', 'First live planes on the map'),
            ])
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Expanded(child: Text(tr(name), style: txt(16))),
                    Text(speed.marks[k] == null ? '–' : '${(speed.marks[k]! / 1000).toStringAsFixed(1)} s', style: figure(16)),
                  ])),
            const Heading('The last answers of the plane networks'),
            for (final (s, net, read, size, n) in speed.answers.reversed.take(12))
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text('$s   $net + $read ms   ${size ~/ 1024} kB   $n', style: figure(14, bold: false))),
          ]));
}

/// How early a flight appears among the notifications of the phone.
class NoticeChoice extends StatelessWidget {
  const NoticeChoice({super.key});

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Your flight among the notifications'), style: txt(16, w: 700)),
        Text(tr('It stays there with a countdown, the time and the gate. How early?'), style: txt(14, c: pal.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final n in const [0, 1, 2, 3, 7])
            Chip2(n == 0 ? tr('Never') : n == 1 ? tr('1 day before') : tr('{0} days before', [n]), store.notice == n, () => store.change(() => store.notice = n)),
        ]),
      ]));
}
