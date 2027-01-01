// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'i18n.dart';
import 'mixer.dart';
import 'widgets.dart';

/// The sounds of the games. They are silent until the person turns them on,
/// come out of the app itself, and give way to music and calls.
class Sound {
  static const names = [
    'sea', 'wind', 'rain', 'thunder', 'creak', 'hit', 'splash', 'bell', 'bread',
    'stone', 'colour', 'finish', 'tick', 'move', 'take', 'jet', 'rotor', 'tyre', 'call', 'alarm',
  ];
  static const _ch = MethodChannel('safe_travels/sound');

  /// Here the app adds the sounds together itself.
  static final bool _own = Platform.isLinux || Platform.isWindows;
  static final _random = math.Random();
  static int _open = 0;
  static bool _ready = false;
  static Future<String>? _starting;
  static final Map<String, double> _loops = {};
  static final Map<String, int> _last = {};
  static final _clock = Stopwatch()..start();

  static bool get _live => _ready && _open > 0 && store.sounds;

  /// Gets the sounds ready. The answer is '' when all is well, 'music' while
  /// another app is playing, and 'none' where there is no way to a speaker.
  static Future<String> start() => _starting ??= _start().whenComplete(() => _starting = null);

  static Future<String> _start() async {
    try {
      if (!_ready) {
        if (_own && !await Mixer.open()) return 'none';
        for (final n in names) {
          final d = await rootBundle.load('assets/sound/$n.wav');
          final b = Uint8List.sublistView(d);
          !_own ? await _ch.invokeMethod<void>('load', {'name': n, 'wav': b}) : Mixer.send(['load', n, b]);
        }
        _ready = true;
      }
      if (_own) return '';
      return await _ch.invokeMethod<bool>('begin') == false ? 'music' : '';
    } catch (_) {
      return 'none';
    }
  }

  /// A page with sounds opens and closes.
  static void enter() {
    if (_open++ == 0 && store.sounds) unawaited(start());
  }

  static void leave() {
    if (--_open == 0) stop();
  }

  /// Everything is quiet at once.
  static void stop() {
    _loops.clear();
    if (!_ready) return;
    _tell('stop', const {});
  }

  /// Once, a little different each time. The same sound waits [gap]
  /// milliseconds, so that a quick finger does not make a rattle.
  static void play(String name, {double volume = 1, double pitch = 1, double vary = 0, int gap = 45}) {
    if (!_live) return;
    final now = _clock.elapsedMilliseconds;
    if (now - (_last[name] ?? -9999) < gap) return;
    _last[name] = now;
    _tell('play', {'name': name, 'volume': volume, 'pitch': pitch * (1 + vary * (_random.nextDouble() * 2 - 1))});
  }

  /// Goes on without an end; 0 ends it.
  static void loop(String name, double volume) {
    if (!_live) return;
    final v = (volume.clamp(0, 1) * 50).round() / 50;
    if ((_loops[name] ?? 0) == v) return;
    _loops[name] = v;
    _tell('loop', {'name': name, 'volume': v});
  }

  static void endLoops() {
    for (final n in _loops.keys.toList()) {
      loop(n, 0);
    }
    _loops.clear();
  }

  static void _tell(String what, Map<String, Object> m) => !_own
      ? unawaited(_ch.invokeMethod<void>(what, m).catchError((_) => null))
      : Mixer.send([what, m['name'], m['volume'], m['pitch']]);
}

/// Turns the sounds of the games on and off. While one of these is on the
/// screen or below it, the games may be heard.
class SoundButton extends StatefulWidget {
  const SoundButton({super.key});
  @override
  State<SoundButton> createState() => _SoundButtonState();
}

class _SoundButtonState extends State<SoundButton> {
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    Sound.enter();
    _life = AppLifecycleListener(onHide: Sound.stop, onPause: Sound.stop, onShow: () {
      if (store.sounds) unawaited(Sound.start());
    });
  }

  @override
  void dispose() {
    _life.dispose();
    Sound.leave();
    super.dispose();
  }

  Future<void> _tap() async {
    if (store.sounds) {
      Sound.stop();
      store.change(() => store.sounds = false);
      return;
    }
    final r = await Sound.start();
    if (r == 'none') {
      if (mounted) unawaited(_how());
      return;
    }
    store.change(() => store.sounds = true);
    if (r == 'music') {
      say(tr('Something else is playing, so the games stay quiet for now.'));
    } else {
      Sound.play('bread', volume: .6);
    }
  }

  /// On Linux the app is not given the way to the speaker, because the same
  /// permission would also open the microphone. The person decides.
  Future<void> _how() => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
              backgroundColor: pal.raised,
              title: Text(tr('Sound needs your permission'), style: txt(19, w: 700)),
              content: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                    tr('On Linux the permission for sound also covers the microphone, so this app does not take it by itself. It never listens. If you want to hear the games, run this once in a terminal and open the app again:'),
                    style: txt(16, h: 1.4)),
                const SizedBox(height: 12),
                Directionality(textDirection: TextDirection.ltr, child: SelectableText(allow, style: figure(14, h: 1.4))),
              ])),
              actions: [
                TextButton(
                    onPressed: () async {
                      await Clipboard.setData(const ClipboardData(text: allow));
                      say(tr('Copied'));
                    },
                    child: Text(tr('Copy'), style: txt(16, w: 700, c: pal.accent))),
                TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Close'), style: txt(16, c: pal.accent))),
              ]));

  static const allow = 'flatpak override --user --socket=pulseaudio today.knowingjesus.SafeTravels';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (_, __) => SquareButton(store.sounds ? Icons.volume_up_rounded : Icons.volume_off_rounded,
          store.sounds ? 'Turn the sound off' : 'Turn the sound on', () => unawaited(_tap())));
}
