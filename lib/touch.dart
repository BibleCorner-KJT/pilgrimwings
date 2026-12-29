// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// A picture that keeps the finger. From the first touch on, the page around
/// it stands still, so moving the picture up or down never scrolls the page.
class OwnTouch extends StatefulWidget {
  final Widget child;

  /// One or more fingers were laid down, and all of them left with this speed.
  final VoidCallback? onStart;
  final ValueChanged<Offset>? onEnd;

  /// The middle of the fingers, how far it moved, and how much they spread.
  final void Function(Offset at, Offset by, double spread) onMove;
  final ValueChanged<Offset>? onTap, onDoubleTap;
  const OwnTouch({super.key, required this.child, required this.onMove, this.onStart, this.onEnd, this.onTap, this.onDoubleTap});
  @override
  State<OwnTouch> createState() => _OwnTouchState();
}

class _OwnTouchState extends State<OwnTouch> {
  final _at = <int, Offset>{};
  VelocityTracker? _speed;
  Offset _first = Offset.zero, _lastTap = Offset.zero;
  DateTime _down = DateTime(2000), _tapped = DateTime(2000);
  bool _still = true;
  Timer? _single;
  double _pan = 1;

  @override
  void dispose() {
    _single?.cancel();
    super.dispose();
  }

  Offset get _mid => _at.values.reduce((a, b) => a + b) / _at.length.toDouble();
  double get _wide => _at.length < 2 ? 0 : (_at.values.first - _at.values.elementAt(1)).distance;

  void _start(PointerDownEvent e) {
    if (e.buttons > 1) return;
    _at[e.pointer] = e.localPosition;
    if (_at.length > 1) {
      _still = false;
      return;
    }
    _speed = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, e.localPosition);
    _first = e.localPosition;
    _down = DateTime.now();
    _still = true;
  }

  void _move(PointerMoveEvent e) {
    if (!_at.containsKey(e.pointer)) return;
    final mid = _mid, wide = _wide;
    _at[e.pointer] = e.localPosition;
    if (_at.length == 1) _speed?.addPosition(e.timeStamp, e.localPosition);
    if (_still) {
      if ((e.localPosition - _first).distance < (e.kind == PointerDeviceKind.mouse ? 3 : 8)) return;
      _still = false;
      widget.onStart?.call();
    }
    widget.onMove(_mid, _mid - mid, wide > 20 && _wide > 20 ? _wide / wide : 1);
  }

  void _end(PointerEvent e) {
    if (_at.remove(e.pointer) == null || _at.isNotEmpty) return;
    if (!_still) {
      widget.onEnd?.call(e is PointerUpEvent ? _speed?.getVelocity().pixelsPerSecond ?? Offset.zero : Offset.zero);
      return;
    }
    if (e is! PointerUpEvent || DateTime.now().difference(_down).inMilliseconds > 500) return;
    final p = e.localPosition, now = DateTime.now();
    if (widget.onDoubleTap == null) return widget.onTap?.call(p);
    if (now.difference(_tapped).inMilliseconds < 320 && (p - _lastTap).distance < 40) {
      _single?.cancel();
      _tapped = DateTime(2000);
      return widget.onDoubleTap!(p);
    }
    _tapped = now;
    _lastTap = p;
    _single?.cancel();
    _single = Timer(const Duration(milliseconds: 330), () => mounted ? widget.onTap?.call(p) : null);
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
      child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _start,
          onPointerMove: _move,
          onPointerUp: _end,
          onPointerCancel: _end,
          onPointerPanZoomStart: (_) {
            _pan = 1;
            widget.onStart?.call();
          },
          onPointerPanZoomUpdate: (e) {
            widget.onMove(e.localPosition, e.localPanDelta, e.scale / _pan);
            _pan = e.scale;
          },
          child: widget.child));
}
