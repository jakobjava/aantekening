/// What ink looks like, drawn small: a line of the pen on paper, a kind of line,
/// a colour to choose. All of it is drawn as ink on a page is, so that a sample
/// is what one gets.
library;

import 'dart:math' as math;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';

import '../look/cursor_list.dart';
import '../look/palette.dart';
import 'palette.dart';

/// What the tool in hand does to a page, on a piece of paper: the pen's line, a
/// shape in its ink, the highlighter over words, what the eraser takes and what
/// the lasso goes round.
class InkSample extends StatelessWidget {
  const InkSample({
    required this.tool,
    required this.ink,
    required this.shape,
    super.key,
  });

  final CanvasTool tool;

  /// The pen or the highlighter that is set.
  final PenSettings ink;
  final ShapeKind shape;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: Corners.tab,
    child: CustomPaint(
      size: Size(double.infinity, CursorList.scaled(context, 84)),
      painter: _SamplePainter(tool, ink, shape),
    ),
  );
}

class _SamplePainter extends CustomPainter {
  const _SamplePainter(this.tool, this.ink, this.shape);

  final CanvasTool tool;
  final PenSettings ink;
  final ShapeKind shape;

  static const PenSettings _plain = PenSettings(width: 2);

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Offset.zero & size;
    // The inverse of what is beneath is seen on something dark.
    final dark = _inInk && ink.color == NoteColors.inverse;
    canvas
      ..clipRect(whole)
      ..drawRect(
        whole,
        Paint()..color = dark ? PaperPalette.ink : PaperPalette.paper,
      );
    final wide = math.min(size.width - 40, 260.0);
    final from = whole.center - Offset(wide / 2, 0);
    switch (tool) {
      case CanvasTool.eraser:
        _wave(canvas, from, wide, _plain);
        // What it has been over is gone.
        final at = whole.center + Offset(wide * 0.2, 0);
        const round = 15.0;
        canvas
          ..drawRect(
            Rect.fromCenter(center: at, width: 2 * round, height: 60),
            Paint()..color = PaperPalette.paper,
          )
          ..drawCircle(
            at,
            round,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4
              ..color = PaperPalette.grey,
          );
      case CanvasTool.lasso:
        _wave(canvas, whole.center - Offset(wide * 0.3, 0), wide * 0.6, _plain);
        _loop(canvas, whole.center, Size(wide * 0.84, size.height * 0.78));
      case CanvasTool.shape when ink.tool != InkTool.highlighter:
        _shape(canvas, whole.deflate(14));
      case _ when ink.tool == InkTool.highlighter:
        _words(canvas, size, from.dx);
        // Along the words, as far as they go.
        _draw(canvas, <Offset>[from, from + Offset(wide * 0.76, 0)], ink);
      case _:
        _wave(canvas, from, wide, ink);
    }
  }

  bool get _inInk => switch (tool) {
    CanvasTool.eraser || CanvasTool.lasso => false,
    _ => true,
  };

  static void _draw(Canvas canvas, List<Offset> way, PenSettings pen) {
    final stroke = InkStroke.fromPoints(
      tool: pen.tool,
      color: pen.strokeColor,
      width: pen.width,
      xs: <double>[for (final point in way) point.dx],
      ys: <double>[for (final point in way) point.dy],
      line: pen.strokeLine,
    );
    InkPainter.paintStroke(canvas, stroke);
  }

  static void _wave(Canvas canvas, Offset from, double wide, PenSettings pen) {
    const steps = 96;
    _draw(canvas, <Offset>[
      for (var i = 0; i <= steps; i++)
        from +
            Offset(
              wide * i / steps,
              -20 * math.sin(i / steps * 4 * math.pi) * (1 - 0.35 * i / steps),
            ),
    ], pen);
  }

  static void _loop(Canvas canvas, Offset middle, Size size) => _draw(
    canvas,
    <Offset>[
      for (var i = 0; i <= 80; i++)
        middle +
            Offset(
              math.cos(i / 80 * 2 * math.pi) * size.width / 2,
              math.sin(i / 80 * 2 * math.pi) * size.height / 2,
            ),
    ],
    const PenSettings(color: 0xFF2F62CF, width: 1.6, line: InkLine.dashed),
  );

  void _shape(Canvas canvas, Rect room) {
    final InkShape drawn;
    if (shape.throughPoints && shape != ShapeKind.numberLine) {
      final begun = InkShape.begin(shape, Vec2(0, room.height * 0.8));
      drawn = begun.withHandle(
        begun.draggedHandle,
        Vec2(math.min(room.width, 170), room.height * 0.1),
      );
    } else {
      final wide = math.min(room.width, room.height / shape.aspect);
      drawn = InkShape.placed(
        shape,
        const Vec2.zero(),
        width: shape == ShapeKind.numberLine ? room.width * 0.9 : wide,
      );
    }
    final strokes = drawn.strokes(
      tool: ink.tool,
      color: ink.strokeColor,
      width: ink.width,
      line: ink.strokeLine,
      fill: ink.shapeFill,
    );
    if (strokes.isEmpty) return;
    var bounds = strokes.first.bounds;
    for (final stroke in strokes.skip(1)) {
      bounds = bounds.union(stroke.bounds);
    }
    final fits = math.min(
      1.0,
      math.min(room.width / bounds.width, room.height / bounds.height),
    );
    canvas
      ..save()
      ..translate(room.center.dx, room.center.dy)
      ..scale(fits)
      ..translate(-bounds.centerX, -bounds.centerY);
    for (final stroke in strokes) {
      InkPainter.paintFill(canvas, stroke);
      InkPainter.paintStroke(canvas, stroke);
    }
    canvas.restore();
  }

  static void _words(Canvas canvas, Size size, double left) {
    final words = TextPainter(
      text: const TextSpan(
        text: 'a wave on a string, and its nodes',
        style: TextStyle(
          fontFamily: Lettering.sans,
          fontSize: 17,
          color: PaperPalette.ink,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: size.width - left);
    words
      ..paint(canvas, Offset(left + 4, (size.height - words.height) / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(_SamplePainter old) =>
      old.tool != tool || old.ink != ink || old.shape != shape;
}

/// A short piece of line drawn as [line] is.
class LineSample extends StatelessWidget {
  const LineSample(this.line, {super.key});

  final InkLine line;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(54, 20),
    painter: _LinePainter(line, IconTheme.of(context).color ?? Palette.text),
  );
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.line, this.colour);

  final InkLine line;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) => InkPainter.paintStroke(
    canvas,
    InkStroke.fromPoints(
      tool: InkTool.pen,
      color: colour.toARGB32(),
      width: 2.6,
      xs: <double>[3, size.width - 3],
      ys: <double>[size.height / 2, size.height / 2],
      line: line,
    ),
  );

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.line != line || old.colour != colour;
}

/// A colour to choose: a square of it, half of white and half of black for the
/// inverse of what is beneath, or one struck through for none.
class Swatch extends StatelessWidget {
  const Swatch(this.color, {super.key});

  final int? color;

  static const double _size = 20;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(_size),
    painter: _SwatchPainter(color),
  );
}

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter(this.color);

  final int? color;

  @override
  void paint(Canvas canvas, Size size) {
    final square = Corners.tab.toRRect(Offset.zero & size);
    canvas
      ..save()
      ..clipRRect(square);
    switch (color) {
      case null:
        canvas.drawLine(
          Offset(size.width, 0),
          Offset(0, size.height),
          Paint()
            ..color = Palette.red
            ..strokeWidth = 1.6,
        );
      case NoteColors.inverse:
        canvas
          ..drawPaint(Paint()..color = Palette.white)
          ..drawPath(
            Path()
              ..moveTo(size.width, 0)
              ..lineTo(size.width, size.height)
              ..lineTo(0, size.height)
              ..close(),
            Paint()..color = PaperPalette.black,
          );
      case final color:
        canvas.drawPaint(Paint()..color = Color(NotePalette.opaque(color)));
    }
    canvas
      ..restore()
      ..drawRRect(
        square.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color == null
              ? Palette.dim
              : Palette.white.withValues(alpha: 0.24),
      );
  }

  @override
  bool shouldRepaint(_SwatchPainter old) => old.color != color;
}
