/// The few signs the interface sets where a word would be too long — closing,
/// adding, opening a row, ticking — drawn in lines, as the icons are
/// (grondwet 7).
library;

import 'package:flutter/material.dart';

import 'motion.dart';
import 'palette.dart';
import 'tones.dart';

/// A sign, on a square of 12: the lines it is drawn in, each through its
/// points, and whether it is filled in.
enum MarkShape {
  close(<List<Offset>>[
    <Offset>[Offset(3, 3), Offset(9, 9)],
    <Offset>[Offset(9, 3), Offset(3, 9)],
  ]),
  add(<List<Offset>>[
    <Offset>[Offset(6, 2), Offset(6, 10)],
    <Offset>[Offset(2, 6), Offset(10, 6)],
  ]),
  remove(<List<Offset>>[
    <Offset>[Offset(2, 6), Offset(10, 6)],
  ]),
  check(<List<Offset>>[
    <Offset>[Offset(1.8, 6.4), Offset(4.8, 9.4), Offset(10.2, 3)],
  ]),
  chevronRight(<List<Offset>>[
    <Offset>[Offset(4.5, 3), Offset(7.5, 6), Offset(4.5, 9)],
  ]),
  chevronDown(<List<Offset>>[
    <Offset>[Offset(3, 4.5), Offset(6, 7.5), Offset(9, 4.5)],
  ]),
  chevronUp(<List<Offset>>[
    <Offset>[Offset(3, 7.5), Offset(6, 4.5), Offset(9, 7.5)],
  ]),
  chevronLeft(<List<Offset>>[
    <Offset>[Offset(7.5, 3), Offset(4.5, 6), Offset(7.5, 9)],
  ]),
  arrowUp(<List<Offset>>[
    <Offset>[Offset(6, 10), Offset(6, 2)],
    <Offset>[Offset(3, 5), Offset(6, 2), Offset(9, 5)],
  ]),
  arrowDown(<List<Offset>>[
    <Offset>[Offset(6, 2), Offset(6, 10)],
    <Offset>[Offset(3, 7), Offset(6, 10), Offset(9, 7)],
  ]),
  arrowLeft(<List<Offset>>[
    <Offset>[Offset(10, 6), Offset(2, 6)],
    <Offset>[Offset(5, 3), Offset(2, 6), Offset(5, 9)],
  ]),
  arrowRight(<List<Offset>>[
    <Offset>[Offset(2, 6), Offset(10, 6)],
    <Offset>[Offset(7, 3), Offset(10, 6), Offset(7, 9)],
  ]),

  /// Three dots in a row: more commands.
  more(<List<Offset>>[
    <Offset>[Offset(2, 6), Offset(2.1, 6)],
    <Offset>[Offset(6, 6), Offset(6.1, 6)],
    <Offset>[Offset(10, 6), Offset(10.1, 6)],
  ]),

  /// A drop-down: the sign of a row that opens, turned down.
  dropdown(<List<Offset>>[
    <Offset>[Offset(3, 4.5), Offset(6, 7.5), Offset(9, 4.5)],
  ]),

  /// Something to take hold of.
  grip(<List<Offset>>[
    <Offset>[Offset(2, 3.5), Offset(10, 3.5)],
    <Offset>[Offset(2, 6), Offset(10, 6)],
    <Offset>[Offset(2, 8.5), Offset(10, 8.5)],
  ]),

  /// An empty box, and one ticked.
  box(<List<Offset>>[], boxed: true),
  boxTicked(<List<Offset>>[
    <Offset>[Offset(3.4, 6.2), Offset(5.2, 8), Offset(8.6, 4.2)],
  ], boxed: true);

  const MarkShape(this.lines, {this.boxed = false});

  final List<List<Offset>> lines;

  /// Whether it stands in a box.
  final bool boxed;
}

/// [shape], [size] across, in the colour of the icons here, or [color].
///
/// It stands in an icon's place, taking its colour from an [IconTheme] —
/// so a button that greys out its icon greys out its mark.
class Mark extends StatelessWidget {
  const Mark(this.shape, {this.size = 12, this.color, super.key});

  final MarkShape shape;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final icons = IconTheme.of(context);
    final color =
        this.color ??
        icons.color?.withValues(
          alpha: (icons.color!.a * (icons.opacity ?? 1)).clamp(0, 1),
        ) ??
        DefaultTextStyle.of(context).style.color ??
        Palette.quiet;
    // In the middle of a place that is larger, not stretched to it.
    return Align(
      widthFactor: 1,
      heightFactor: 1,
      child: CustomPaint(
        size: Size.square(size),
        painter: _Drawn(shape, color),
      ),
    );
  }
}

/// The chevron before something with more beneath it: to the right while that
/// is folded away, turning down as it unfolds.
class FoldMark extends StatelessWidget {
  const FoldMark({required this.open, this.size = 12, super.key});

  final bool open;
  final double size;

  @override
  Widget build(BuildContext context) => Center(
    child: AnimatedRotation(
      turns: open ? 0.25 : 0,
      duration: moving(context, Motion.fold),
      curve: Motion.ease,
      child: Mark(
        MarkShape.chevronRight,
        size: size,
        color: context.tones.muted,
      ),
    ),
  );
}

class _Drawn extends CustomPainter {
  const _Drawn(this.shape, this.color);

  final MarkShape shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 12;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..save()
      ..scale(scale);
    // As thick however large it is drawn.
    line.strokeWidth = 1.4 / scale;
    if (shape.boxed) {
      canvas.drawRRect(
        RRect.fromLTRBR(1, 1, 11, 11, const Radius.circular(3)),
        line,
      );
    }
    for (final points in shape.lines) {
      canvas.drawPath(Path()..addPolygon(points, false), line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Drawn old) => old.shape != shape || old.color != color;
}
