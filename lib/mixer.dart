// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:ffi';
import 'dart:io' show Platform;
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'windows.dart';

typedef _NewC = Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>, Int32, Pointer<Utf8>, Pointer<Utf8>, Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Int32>);
typedef _NewD = Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>, int, Pointer<Utf8>, Pointer<Utf8>, Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Int32>);
typedef _WriteC = Int32 Function(Pointer<Void>, Pointer<Void>, Size, Pointer<Int32>);
typedef _WriteD = int Function(Pointer<Void>, Pointer<Void>, int, Pointer<Int32>);

/// One sound that is being played.
class _Voice {
  final Int16List pcm;
  final double step;
  final bool endless;
  double at = 0, volume, want;
  _Voice(this.pcm, this.step, this.volume, this.want, this.endless);
}

/// Adds the voices together, a little piece at a time.
class Blend {
  static const rate = 44100, block = 882;
  final Map<String, (Int16List, int)> _sounds = {};
  final Map<String, _Voice> _loops = {};
  final List<_Voice> _once = [];
  bool get busy => _loops.isNotEmpty || _once.isNotEmpty;

  /// Reads the WAV files of this app: 16 bit, one channel.
  void load(String name, Uint8List wav) {
    final d = ByteData.sublistView(wav);
    var at = 12, hz = rate;
    while (at + 8 <= wav.length) {
      final id = String.fromCharCodes(wav, at, at + 4), n = d.getUint32(at + 4, Endian.little);
      if (id == 'fmt ') hz = d.getUint32(at + 12, Endian.little);
      if (id == 'data') {
        final m = (n < wav.length - at - 8 ? n : wav.length - at - 8) ~/ 2;
        _sounds[name] = (Int16List.fromList([for (var i = 0; i < m; i++) d.getInt16(at + 8 + i * 2, Endian.little)]), hz);
        return;
      }
      at += 8 + n + (n & 1);
    }
  }

  void play(String name, double volume, double pitch) {
    if (_sounds[name] case (final pcm, final hz)? when _once.length < 12) {
      _once.add(_Voice(pcm, hz / rate * pitch, volume, volume, false));
    }
  }

  void loop(String name, double volume) {
    if (_loops[name] case final v?) {
      v.want = volume;
    } else if (_sounds[name] case (final pcm, final hz)? when volume > 0) {
      _loops[name] = _Voice(pcm, hz / rate, 0, volume, true);
    }
  }

  void stop() {
    _once.clear();
    for (final v in _loops.values) {
      v.want = 0;
    }
  }

  void fill(Int16List out) {
    final sum = Float64List(out.length);
    void add(_Voice v) {
      final n = v.pcm.length, go = (v.want - v.volume) / out.length;
      for (var i = 0; i < out.length; i++) {
        var k = v.at.floor();
        if (k >= n) {
          if (!v.endless) return;
          v.at -= n;
          k = v.at.floor();
        }
        final f = v.at - k, a = v.pcm[k], b = k + 1 < n ? v.pcm[k + 1] : v.endless ? v.pcm[0] : 0;
        sum[i] += (a + (b - a) * f) * (v.volume + go * i);
        v.at += v.step;
      }
      v.volume = v.want;
    }

    _once.forEach(add);
    _loops.values.forEach(add);
    _once.removeWhere((v) => v.at >= v.pcm.length);
    _loops.removeWhere((_, v) => v.want == 0 && v.volume == 0);
    for (var i = 0; i < out.length; i++) {
      out[i] = sum[i].round().clamp(-32768, 32767);
    }
  }
}

/// The way to the speaker on Linux: PulseAudio's simple interface, which
/// PipeWire also speaks. On Windows its oldest way to the speaker. It only ever plays; it never opens a microphone.
class Mixer {
  static SendPort? _to;

  static Future<bool> open() async {
    if (_to != null) return true;
    final from = ReceivePort();
    try {
      await Isolate.spawn(_run, from.sendPort, onError: from.sendPort, onExit: from.sendPort);
      final r = await from.first.timeout(const Duration(seconds: 6), onTimeout: () => null);
      if (r is SendPort) _to = r;
    } catch (_) {
      // No sound here.
    }
    return _to != null;
  }

  static void send(List<Object?> m) => _to?.send(m);

  static bool Function(Pointer<Int16>) _windows() {
    var out = WindowsSpeaker.open(Blend.rate, Blend.block);
    if (out == null) throw StateError('no speaker');
    return (pcm) {
      if (out?.write(pcm) ?? false) return true;
      out = WindowsSpeaker.open(Blend.rate, Blend.block);
      return false;
    };
  }

  static bool Function(Pointer<Int16>) _pulse() {
    final lib = DynamicLibrary.open('libpulse-simple.so.0');
    final make = lib.lookupFunction<_NewC, _NewD>('pa_simple_new'), write = lib.lookupFunction<_WriteC, _WriteD>('pa_simple_write');
    // The kind of sound: 16 bit, one channel. Then how much waits: 60 ms.
    final spec = calloc<Uint32>(3), wait = calloc<Uint32>(5), err = calloc<Int32>();
    spec[0] = 3;
    spec[1] = Blend.rate;
    (spec + 2).cast<Uint8>().value = 1;
    for (var i = 0; i < 5; i++) {
      wait[i] = 0xFFFFFFFF;
    }
    wait[1] = Blend.block * 2 * 3;
    Pointer<Void> line() => make(nullptr, 'KJT PilgrimWings'.toNativeUtf8(), 1, nullptr, 'Games'.toNativeUtf8(), spec.cast(), nullptr, wait.cast(), err);
    var out = line();
    if (out == nullptr) throw StateError('no sound server');
    return (pcm) {
      if (write(out, pcm.cast(), Blend.block * 2, err) >= 0) return true;
      final again = line();
      if (again != nullptr) out = again;
      return false;
    };
  }

  static Future<void> _run(SendPort home) async {
    final write = Platform.isWindows ? _windows() : _pulse();
    final blend = Blend(), inbox = ReceivePort();
    final buf = calloc<Int16>(Blend.block), pcm = buf.asTypedList(Blend.block);
    Completer<void>? asleep;
    inbox.listen((m) {
      final l = m as List;
      switch (l[0]) {
        case 'load':
          blend.load(l[1] as String, l[2] as Uint8List);
        case 'play':
          blend.play(l[1] as String, l[2] as double, l[3] as double);
        case 'loop':
          blend.loop(l[1] as String, l[2] as double);
        case 'stop':
          blend.stop();
      }
      if (blend.busy && asleep?.isCompleted == false) asleep!.complete();
    });
    home.send(inbox.sendPort);
    var still = 0;
    while (true) {
      still = blend.busy ? 0 : still + 1;
      if (still > 6) {
        final nap = asleep = Completer<void>();
        await nap.future;
        still = 0;
      }
      blend.fill(pcm);
      // The sound server was started again, or the speaker changed: once a second.
      if (!write(buf)) await Future<void>.delayed(const Duration(seconds: 1));
      // Lets the messages in.
      await Future<void>.delayed(Duration.zero);
    }
  }
}
