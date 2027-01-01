// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:ffi';
import 'dart:io' show sleep;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// What Windows does for the app without a helper of our own: its lock for
/// secrets, and the way to the speaker.

final class _Blob extends Struct {
  @Uint32()
  external int size;
  external Pointer<Uint8> data;
}

typedef _LockC = Int32 Function(Pointer<_Blob>, Pointer<Void>, Pointer<_Blob>, Pointer<Void>, Pointer<Void>, Uint32, Pointer<_Blob>);
typedef _LockD = int Function(Pointer<_Blob>, Pointer<Void>, Pointer<_Blob>, Pointer<Void>, Pointer<Void>, int, Pointer<_Blob>);

/// Locks or opens a secret with the account of this person on this computer.
/// A copy of the file is then useless for anybody else. Null when it fails.
Uint8List? windowsLock(List<int> secret, {required bool open}) => using((a) {
      final f = DynamicLibrary.open('crypt32.dll').lookupFunction<_LockC, _LockD>(open ? 'CryptUnprotectData' : 'CryptProtectData');
      final free = DynamicLibrary.open('kernel32.dll').lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>('LocalFree');
      final from = a<_Blob>(), to = a<_Blob>(), d = a<Uint8>(secret.length + 1);
      d.asTypedList(secret.length).setAll(0, secret);
      from.ref
        ..size = secret.length
        ..data = d;
      // 1: never ask anything on the screen.
      if (f(from, nullptr, nullptr, nullptr, nullptr, 1, to) == 0) return null;
      final out = Uint8List.fromList(to.ref.data.asTypedList(to.ref.size));
      free(to.ref.data.cast());
      return out;
    });

final class _Format extends Struct {
  @Uint16()
  external int tag;
  @Uint16()
  external int channels;
  @Uint32()
  external int rate;
  @Uint32()
  external int bytes;
  @Uint16()
  external int block;
  @Uint16()
  external int bits;
  @Uint16()
  external int more;
}

final class _Head extends Struct {
  external Pointer<Uint8> data;
  @Uint32()
  external int size;
  @Uint32()
  external int recorded;
  @IntPtr()
  external int user;
  @Uint32()
  external int flags;
  @Uint32()
  external int loops;
  external Pointer<Void> next;
  @IntPtr()
  external int reserved;
}

typedef _HeadC = Uint32 Function(Pointer<Void>, Pointer<_Head>, Uint32);
typedef _HeadD = int Function(Pointer<Void>, Pointer<_Head>, int);

/// The speaker. It only ever plays; it never opens a microphone.
class WindowsSpeaker {
  static const _parts = 4;
  final Pointer<Void> _out;
  final int _bytes;
  final _HeadD _write, _ready;
  final List<Pointer<_Head>> _heads;
  int _turn = 0;
  WindowsSpeaker._(this._out, this._bytes, this._ready, this._write, this._heads);

  /// Null where there is no speaker.
  static WindowsSpeaker? open(int rate, int block) {
    final lib = DynamicLibrary.open('winmm.dll');
    final f = lib.lookupFunction<Uint32 Function(Pointer<Pointer<Void>>, Uint32, Pointer<_Format>, IntPtr, IntPtr, Uint32),
        int Function(Pointer<Pointer<Void>>, int, Pointer<_Format>, int, int, int)>('waveOutOpen');
    final h = calloc<Pointer<Void>>(), w = calloc<_Format>();
    w.ref
      ..tag = 1
      ..channels = 1
      ..rate = rate
      ..bytes = rate * 2
      ..block = 2
      ..bits = 16;
    final ok = f(h, 0xFFFFFFFF, w, 0, 0, 0) == 0, out = h.value;
    calloc
      ..free(h)
      ..free(w);
    if (!ok) return null;
    final ready = lib.lookupFunction<_HeadC, _HeadD>('waveOutPrepareHeader');
    final heads = [
      for (var i = 0; i < _parts; i++)
        calloc<_Head>()
          ..ref.data = calloc<Uint8>(block * 2)
          ..ref.size = block * 2
    ];
    for (final x in heads) {
      ready(out, x, sizeOf<_Head>());
    }
    return WindowsSpeaker._(out, block * 2, ready, lib.lookupFunction<_HeadC, _HeadD>('waveOutWrite'), heads);
  }

  /// Waits until there is room, then hands over one block. False when the
  /// speaker is gone, such as headphones that were pulled out.
  bool write(Pointer<Int16> pcm) {
    final h = _heads[_turn];
    _turn = (_turn + 1) % _parts;
    // 16: still in the queue.
    for (var i = 0; h.ref.flags & 16 != 0; i++) {
      if (i > 400) return false;
      sleep(const Duration(milliseconds: 2));
    }
    h.ref.data.asTypedList(_bytes).setAll(0, pcm.cast<Uint8>().asTypedList(_bytes));
    if (h.ref.flags & 2 == 0) _ready(_out, h, sizeOf<_Head>());
    return _write(_out, h, sizeOf<_Head>()) == 0;
  }
}
