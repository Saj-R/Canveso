import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Two fingers manipulate the sheet; a short two-finger tap undoes once.
/// Raw pointer observation never competes with a brush's input recognizer.
class CanvasViewport extends StatefulWidget {
  final TransformationController controller;
  final VoidCallback onUndo, onMultitouch;
  final Widget child;
  const CanvasViewport({
    super.key,
    required this.controller,
    required this.onUndo,
    required this.onMultitouch,
    required this.child,
  });
  @override
  State<CanvasViewport> createState() => _CanvasViewportState();
}

class _CanvasViewportState extends State<CanvasViewport> {
  final touches = <int, Offset>{};
  Matrix4 baseline = Matrix4.identity();
  Offset focal = Offset.zero;
  double span = 1, angle = 0, movement = 0;
  DateTime? began;
  bool twoFinger = false;
  void establish() {
    final p = touches.values.take(2).toList();
    focal = (p[0] + p[1]) / 2;
    span = (p[1] - p[0]).distance.clamp(1, double.infinity);
    angle = math.atan2(p[1].dy - p[0].dy, p[1].dx - p[0].dx);
    baseline = widget.controller.value.clone();
  }

  void down(PointerDownEvent event) {
    touches[event.pointer] = event.localPosition;
    if (touches.length == 2) {
      twoFinger = true;
      began = DateTime.now();
      movement = 0;
      establish();
      widget.onMultitouch();
    } else if (touches.length > 2) {
      began = null;
    }
  }

  void move(PointerMoveEvent event) {
    if (!touches.containsKey(event.pointer)) return;
    final old = touches[event.pointer]!;
    touches[event.pointer] = event.localPosition;
    if (!twoFinger || touches.length < 2) return;
    movement += (event.localPosition - old).distance;
    final p = touches.values.take(2).toList();
    final center = (p[0] + p[1]) / 2, d = p[1] - p[0];
    final currentScale = baseline.getMaxScaleOnAxis();
    final factor = (d.distance / span).clamp(
      .25 / currentScale,
      8 / currentScale,
    );
    widget.controller.value =
        Matrix4.identity()
          ..translate(center.dx, center.dy)
          ..rotateZ(math.atan2(d.dy, d.dx) - angle)
          ..scale(factor)
          ..translate(-focal.dx, -focal.dy)
          ..multiply(baseline);
  }

  void up(PointerEvent event, {bool canceled = false}) {
    touches.remove(event.pointer);
    if (canceled) began = null;
    if (touches.isEmpty) {
      if (twoFinger &&
          began != null &&
          movement < 14 &&
          DateTime.now().difference(began!).inMilliseconds < 280) {
        widget.onUndo();
      }
      twoFinger = false;
      began = null;
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: down,
    onPointerMove: move,
    onPointerUp: up,
    onPointerCancel: (e) => up(e, canceled: true),
    child: ClipRect(
      child: ValueListenableBuilder<Matrix4>(
        valueListenable: widget.controller,
        builder:
            (_, matrix, child) => Transform(transform: matrix, child: child),
        child: widget.child,
      ),
    ),
  );
}
