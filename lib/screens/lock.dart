// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../store.dart';
import '../widgets.dart';

/// Large digits, one hand. Shows only dots.
class PinPad extends StatefulWidget {
  final String title, note;
  final bool busy;

  /// Gets the PIN; the dots are cleared afterwards.
  final Future<void> Function(String) done;
  final VoidCallback? finger;
  const PinPad(this.title, this.done, {super.key, this.note = '', this.busy = false, this.finger});
  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String pin = '';

  Future<void> _ok() async {
    final p = pin;
    await widget.done(p);
    if (mounted) setState(() => pin = '');
  }

  Widget _key(Widget child, String label, VoidCallback? on, {bool strong = false}) => Padding(
      padding: const EdgeInsets.all(7),
      child: Semantics(
          button: true,
          label: label,
          child: Material(
              color: strong ? pal.accent : pal.raised,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: on, child: SizedBox.square(dimension: 72, child: Center(child: ExcludeSemantics(child: child)))))));

  Widget _digit(int d) => _key(Text('$d', style: figure(27)), '$d',
      widget.busy || pin.length >= 12 ? null : () => setState(() => pin += '$d'));

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(widget.title, textAlign: TextAlign.center, style: txt(22, w: 700)),
        const SizedBox(height: 14),
        Semantics(
            label: tr('{0} digits typed', [pin.length]),
            child: SizedBox(
                height: 22,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < (pin.length < 4 ? 4 : pin.length); i++)
                    Container(
                        width: 15, height: 15,
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < pin.length ? pal.accent : Colors.transparent,
                            border: Border.all(color: i < pin.length ? pal.accent : pal.edge, width: 2))),
                ]))),
        SizedBox(
            height: 58,
            child: Center(
                child: Text(widget.busy ? tr('Opening') : widget.note,
                    textAlign: TextAlign.center, style: txt(15, w: 600, c: pal.muted)))),
        Directionality(
            textDirection: TextDirection.ltr,
            child: Column(children: [
              for (final row in const [[1, 2, 3], [4, 5, 6], [7, 8, 9]])
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final d in row) _digit(d)]),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                pin.isEmpty && widget.finger != null
                    ? _key(Icon(Icons.fingerprint_rounded, size: 36, color: pal.accent), tr('Fingerprint'), widget.finger)
                    : _key(Icon(Icons.backspace_outlined, color: pal.ink), tr('Delete the last digit'),
                        pin.isEmpty ? null : () => setState(() => pin = pin.substring(0, pin.length - 1))),
                _digit(0),
                _key(Icon(Icons.check_rounded, size: 30, color: pin.length < 4 ? pal.muted : pal.onAccent), tr('Open'),
                    pin.length < 4 || widget.busy ? null : _ok, strong: pin.length >= 4),
              ]),
            ])),
      ]);
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final c = TextEditingController();
  String note = '';
  bool busy = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _look();
    WidgetsBinding.instance.addPostFrameCallback((_) => _finger());
  }

  @override
  void dispose() {
    _t?.cancel();
    c.dispose();
    super.dispose();
  }

  /// Says how long to wait after too many wrong tries.
  Future<void> _look() async {
    final d = await store.waitLeft();
    if (!mounted) return;
    if (d > Duration.zero) {
      setState(() => note = tr('Too many wrong tries. Wait {0}', [d.inSeconds < 60 ? '${d.inSeconds + 1} s' : leftText(d)]));
      _t ??= Timer.periodic(const Duration(seconds: 1), (_) => _look());
    } else if (_t != null) {
      _t!.cancel();
      _t = null;
      setState(() => note = '');
    }
  }

  Future<void> _finger() async {
    if (!store.finger || busy) return;
    final ok = await store.unlockFinger(tr('Open Safe Travels'), store.lockKind == 'pin' ? tr('Use the PIN') : tr('Use the password'));
    if (!ok && mounted && !store.finger) {
      setState(() => note = tr('The fingerprints of this phone were changed. Open it once in the other way, then turn the fingerprint on again.'));
    }
  }

  Future<void> _go(String s) async {
    if (busy || s.isEmpty) return;
    setState(() => busy = true);
    final ok = await store.unlock(s);
    if (!mounted || ok) return;
    setState(() {
      busy = false;
      note = store.lockKind == 'pin' ? tr('That is not the PIN') : tr('That is not the password');
      c.clear();
    });
    _look();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: pal.sea,
      body: SafeArea(
          child: Center(
              child: SingleChildScrollView(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Center(
                                child: ClipRRect(
                                    borderRadius: BorderRadius.circular(22),
                                    child: Image.asset('assets/icon.png', width: 84))),
                            const SizedBox(height: 18),
                            if (store.lockKind == 'pin')
                              PinPad(tr('Type your PIN'), _go, note: note, busy: busy, finger: store.finger ? _finger : null)
                            else ...[
                              Text('KJT Safe Travels™\u200E', textAlign: TextAlign.center, style: txt(30, w: 700)),
                              const SizedBox(height: 22),
                              TextField(
                                  controller: c,
                                  obscureText: true,
                                  autofocus: !store.finger,
                                  enableSuggestions: false,
                                  autocorrect: false,
                                  style: txt(18),
                                  onSubmitted: _go,
                                  decoration: InputDecoration(
                                      labelText: tr('Password'),
                                      errorText: note.isEmpty ? null : note,
                                      errorMaxLines: 4,
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)))),
                              const SizedBox(height: 14),
                              BigButton(busy ? tr('Opening') : tr('Open'), busy ? null : () => _go(c.text)),
                              if (store.finger) ...[
                                const SizedBox(height: 10),
                                BigButton('Fingerprint', _finger, quiet: true, icon: Icons.fingerprint_rounded),
                              ],
                            ],
                          ])))))));
}

/// Asks for a PIN on a page of its own and gives it back.
Future<String?> askPin(BuildContext context, String title, {String note = ''}) =>
    Navigator.of(context).push(MaterialPageRoute<String>(
        builder: (c) => Page2('Lock', [
              const SizedBox(height: 20),
              PinPad(title, (p) async => Navigator.of(c).pop(p), note: note),
            ])));

/// PIN, password or nothing, the fingerprint, and when it locks.
class LockSettings extends StatefulWidget {
  const LockSettings({super.key});
  @override
  State<LockSettings> createState() => _LockSettingsState();
}

class _LockSettingsState extends State<LockSettings> {
  bool there = false;

  @override
  void initState() {
    super.initState();
    Native.fingerThere().then((v) { if (mounted) setState(() => there = v); });
  }

  /// Before the lock is changed, the person shows that it is theirs.
  Future<bool> _mine() async {
    if (!store.hasPassword) return true;
    final s = store.lockKind == 'pin'
        ? await askPin(context, tr('Type your PIN'))
        : await askText(context, tr('Your password now'), secret: true, ok: tr('Next'));
    if (s == null) return false;
    if (await store.isRight(s)) return true;
    say(store.lockKind == 'pin' ? tr('That is not the PIN') : tr('That is not the password'));
    return false;
  }

  Future<void> _set(String kind) async {
    if (kind == store.lockKind && kind.isEmpty) return;
    if (!await _mine() || !mounted) return;
    if (kind.isEmpty) {
      await store.setPassword(null);
      return say(tr('The lock is off'));
    }
    final pin = kind == 'pin';
    Future<String?> ask(String title) => pin ? askPin(context, title) : askText(context, title, secret: true, ok: tr('Next'),
        body: tr('It cannot be recovered, so make a backup too.'));
    final a = await ask(pin ? tr('Choose a PIN of 4 to 12 digits') : tr('Choose a password'));
    if (a == null || !mounted) return;
    if (!pin && a.length < 6) return say(tr('Use at least 6 characters'));
    if (pin && (RegExp(r'^(\d)\1+$').hasMatch(a) || '01234567890'.contains(a) || '9876543210'.contains(a))) {
      return say(tr('That PIN is too easy to guess'));
    }
    final b = await ask(tr('Type it again'));
    if (b == null || !mounted) return;
    if (a != b) return say(tr('The two did not match'));
    say(tr('Locking your data'));
    await store.setPassword(a, pin: pin);
    say(tr('The lock is on'));
    if (there && mounted) await _finger(true);
  }

  Future<void> _finger(bool on) async {
    final ok = await store.setFinger(on, tr('Open with your fingerprint'), tr('Not now'));
    if (!ok && on) say(tr('The fingerprint stays off'));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Lock of the app'), style: txt(16, w: 700)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              Chip2('Off', store.lockKind.isEmpty, () => _set('')),
              Chip2('PIN', store.lockKind == 'pin', () => _set('pin')),
              Chip2('Password', store.lockKind == 'password', () => _set('password')),
            ]),
            if (store.hasPassword) ...[
              if (there)
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: store.finger,
                    onChanged: _finger,
                    title: Text(tr('Open with your fingerprint'), style: txt(16, w: 700)),
                    subtitle: Text(tr('Checked by the phone itself. The app never sees your finger.'), style: txt(14, c: pal.muted))),
              const SizedBox(height: 10),
              Text(tr('Lock again after leaving the app'), style: txt(15)),
              const SizedBox(height: 8),
              Segments([tr('At once'), tr('{0} min', [1]), tr('{0} min', [5]), tr('{0} min', [15])],
                  const [0, 1, 5, 15].indexOf(store.lockAfter).clamp(0, 3),
                  (i) => store.change(() => store.lockAfter = const [0, 1, 5, 15][i])),
              const SizedBox(height: 8),
              Text(tr('If you forget it, nobody can open your data, not even we. Make a backup.'), style: txt(14, c: pal.muted)),
            ],
            const SizedBox(height: 14),
          ]));
}
