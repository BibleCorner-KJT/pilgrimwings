// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../i18n.dart';
import '../app.dart';
import '../sync.dart';
import '../widgets.dart';

/// Keeping favourites and coming flights the same on several devices.
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});
  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  bool show = false, busy = false;

  Future<void> _do(Future<void> Function() f, String done) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await f();
      say(done);
    } on SyncProblem catch (e) {
      say(e.text);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _enter() async {
    final s = await askText(context, tr('Your sync key'),
        hint: 'ST-…', ok: tr('Open'), body: tr('Find it on your other device: More, My devices.'));
    if (s == null) return;
    final k = SyncKey.read(s);
    if (k == null) return say(tr('That key is not complete. It has 32 letters and numbers after ST'));
    await _do(() => syncer.turnOn(k, fresh: false), tr('This device is connected'));
  }

  Future<bool> _sure(String title, String body, String yes) async =>
      await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
                  backgroundColor: pal.raised,
                  title: Text(title, style: txt(20, w: 700)),
                  content: Text(body, style: txt(16)),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: Text(tr('Cancel'), style: txt(16, w: 600))),
                    TextButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: Text(yes, style: txt(16, w: 700, c: pal.accent))),
                  ])) ??
      false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, syncer]),
      builder: (context, _) => Page2('My devices', [
            const SizedBox(height: 8),
            if (!syncer.on) ...[
              if (store.syncEnded) ...[
                Text(
                    tr('The copy on the website was deleted, so this device stopped syncing. Your flights are still here. Make a new key if you want to sync again.'),
                    style: txt(17, w: 700, c: pal.accent)),
                const SizedBox(height: 14),
              ],
              Text(
                  tr('Keep your favourites, trips, past flights, travellers with their passports, tags and packing list the same on your phone and computer.'),
                  style: txt(17)),
              const SizedBox(height: 10),
              Text(
                  tr('You get a sync key, like a study key on Knowing Jesus Today. No email and no name are needed. Everything is locked on your device before it is sent to knowingjesus.today, and the website cannot open it. Map, theme and password settings stay separate on each device.'),
                  style: txt(15, c: pal.muted)),
              const SizedBox(height: 18),
              BigButton(busy ? tr('One moment') : tr('Make a sync key'),
                  busy ? null : () => _do(() => syncer.turnOn(SyncKey.make(), fresh: true), tr('Sync is on'))),
              const SizedBox(height: 10),
              BigButton('I have a key from another device', busy ? null : _enter, quiet: true),
            ] else ...[
              Text(tr('Sync is on'), style: txt(20, w: 700)),
              const SizedBox(height: 4),
              Text(
                  syncer.busy
                      ? tr('Bringing everything together')
                      : syncer.problem.isNotEmpty
                          ? tr(syncer.problem)
                          : syncer.last == null
                              ? tr('Not checked since the app was opened')
                              : tr('Up to date at {0}', [clock(syncer.last!)]),
                  style: txt(16, c: pal.muted)),
              const Heading('Your sync key'),
              if (show)
                SelectableText(syncer.key?.shown ?? '', style: figure(19, h: 1.6))
              else
                BigButton('Show my key', () => setState(() => show = true), quiet: true),
              if (show) ...[
                const SizedBox(height: 10),
                BigButton('Copy', () async {
                  await Clipboard.setData(ClipboardData(text: syncer.key?.shown ?? ''));
                  say(tr('Copied'));
                }, quiet: true, icon: Icons.copy_rounded),
              ],
              const SizedBox(height: 10),
              Text(
                  tr('Type it on your other device under My devices. Whoever has this key can read your flights, so share it with nobody. If you lose it on every device, it cannot be recovered.'),
                  style: txt(15, c: pal.muted)),
              const SizedBox(height: 20),
              BigButton('Sync now', syncer.busy ? null : syncer.run, icon: Icons.sync_rounded),
              const SizedBox(height: 10),
              BigButton('Stop on this device', () async {
                if (await _sure(tr('Stop on this device?'),
                    tr('Your flights stay here, but changes are no longer shared. Write the key down first if you want to connect again.'),
                    tr('Stop'))) {
                  syncer.turnOff();
                }
              }, quiet: true),
              const SizedBox(height: 10),
              BigButton('Delete the copy and stop everywhere', () async {
                if (await _sure(tr('Delete the copy?'),
                    tr('The locked copy on the website is erased and this device stops syncing. Your flights stay on each device. Your other devices stop by themselves the next time they look. A device with a version older than 0.5.0 has to be updated or stopped first, or it saves a new copy.'),
                    tr('Delete'))) {
                  await _do(syncer.erase, tr('The copy is deleted'));
                }
              }, quiet: true),
            ],
          ]));
}
