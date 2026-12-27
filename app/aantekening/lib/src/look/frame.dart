/// The window as a frame round its pages: the grey behind the bar and the
/// layer, and the sheet the pages are, which lies over both (ADR 71). The
/// desktop's window and the phone's are drawn by it alike.
library;

import 'package:flutter/widgets.dart';

import 'palette.dart';

/// What is behind the bar and the layer: the grey round the pages, a little
/// lighter towards the top, as if lit from there.
class FrameGround extends CustomPainter {
  const FrameGround();

  /// How far down the light reaches.
  static const double _reach = 240;

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Offset.zero & size;
    canvas.drawRect(
      whole,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color.lerp(Palette.side, Palette.white, 0.09)!,
            Palette.side,
          ],
        ).createShader(whole.topLeft & Size(size.width, _reach)),
    );
  }

  @override
  bool shouldRepaint(FrameGround old) => false;
}

/// What there is to see of the pages, in a window so large.
@immutable
abstract class SheetShape {
  const SheetShape();

  RRect within(Size size);
}

/// The shadow of the pages on what lies under them: soft at rest, and deeper
/// the further the layer is [out], as they lie over that.
class SheetShadow extends CustomPainter {
  const SheetShadow(this.shape, this.out);

  final SheetShape shape;
  final double out;

  /// How far out the layer is when the shadow is at its deepest.
  static const double _deep = 160;

  @override
  void paint(Canvas canvas, Size size) => Shadows.paint(
    canvas,
    shape.within(size),
    BoxShadow.lerpList(
      Shadows.window,
      Shadows.windowLifted,
      (out / _deep).clamp(0.0, 1.0),
    )!,
  );

  @override
  bool shouldRepaint(SheetShadow old) => old.shape != shape || old.out != out;
}

/// The pages cut to the sheet there is to see of them.
class SheetClip extends CustomClipper<RRect> {
  const SheetClip(this.shape);

  final SheetShape shape;

  @override
  RRect getClip(Size size) => shape.within(size);

  @override
  bool shouldReclip(SheetClip old) => old.shape != shape;
}
