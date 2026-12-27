/// A ring round what the keys moved to, where it is, at once: it says where
/// one is, on a page that holds still.
library;

import 'dart:async';

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Draws a square ring round [target] — a rectangle in this widget's own
/// coordinates — each time it changes, for a moment, unless it [stays].
/// Set to null, it is gone at once.
class FocusRing extends StatefulWidget {
  const FocusRing({
    required this.target,
    required this.colour,
    this.stays = false,
    super.key,
  });

  final ValueListenable<Rect?> target;
  final Color colour;

  /// Whether the ring stays round what has the keys until they go
  /// elsewhere — as in a list gone through, where nothing else marks it —
  /// rather than going a moment after it is there.
  final bool stays;

  /// How long the ring stays, when it does not stay for good.
  static const Duration showing = Duration(milliseconds: 700);

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  Rect? _shown;
  Timer? _going;

  @override
  void initState() {
    super.initState();
    widget.target.addListener(_moved);
  }

  @override
  void didUpdateWidget(FocusRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target) {
      oldWidget.target.removeListener(_moved);
      widget.target.addListener(_moved);
    }
  }

  @override
  void dispose() {
    widget.target.removeListener(_moved);
    _going?.cancel();
    super.dispose();
  }

  void _moved() {
    _going?.cancel();
    setState(() => _shown = widget.target.value);
    if (_shown == null || widget.stays) return;
    _going = Timer(FocusRing.showing, () {
      if (mounted) setState(() => _shown = null);
    });
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      size: Size.infinite,
      painter: _Ring(rect: _shown, colour: widget.colour),
    ),
  );
}

class _Ring extends CustomPainter {
  const _Ring({required this.rect, required this.colour});

  final Rect? rect;
  final Color colour;

  /// How far outside what it is round the ring lies.
  static const double _outside = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = this.rect;
    if (rect == null) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.inflate(_outside),
        const Radius.circular(SelectionHandles.outlineCorner + 2),
      ),
      Paint()
        ..color = colour
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Ring oldDelegate) =>
      oldDelegate.rect != rect || oldDelegate.colour != colour;
}
