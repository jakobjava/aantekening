/// The colour of where one is: that of the notebook whose page shows. The row
/// the keys are on, the line under the open tab, what has the focus and how far
/// a slider is all have it, so that one notebook does not look like the next
/// (ADR 71).
library;

import 'package:flutter/widgets.dart';

import 'palette.dart';
import 'tones.dart';

/// Makes [colour] that of where one is for [child] alone: for a list of the
/// notebooks, say, that of the one the keys are on. For the window it is the
/// theme's, [Tones.here].
class Here extends InheritedWidget {
  const Here({required this.colour, required super.child, super.key});

  final Color colour;

  /// [colour] as light as it has to be to be seen on the greys: a notebook may
  /// have any colour of the person's own.
  static Color seen(Color colour) {
    var seen = colour.withValues(alpha: 1);
    for (var i = 0; i < 12 && seen.computeLuminance() < 0.18; i++) {
      seen = Color.lerp(seen, Palette.white, 0.12)!;
    }
    return seen;
  }

  @override
  bool updateShouldNotify(Here old) => old.colour != colour;
}

extension HereAccess on BuildContext {
  /// The colour of where one is.
  Color get here =>
      dependOnInheritedWidgetOfExactType<Here>()?.colour ?? tones.here;

  /// The band behind the row the keys are on.
  Color get hereBand => HereBand.fill(here);
}

/// The band behind what the keys are on: a deep shade of where one is, with a
/// brighter edge. The edge goes over what is on the band, as the ink of a row
/// under the pointer would cover it.
abstract final class HereBand {
  /// Less of a colour that is nearly white, for words to be read on it.
  static Color fill(Color here) => Color.lerp(
    Palette.side,
    here,
    here.computeLuminance() > 0.6 ? 0.28 : 0.36,
  )!;

  static Color edge(Color here) => Color.lerp(fill(here), here, 0.45)!;

  static void paintFill(Canvas canvas, RRect band, Color here) =>
      canvas.drawRRect(band, Paint()..color = fill(here));

  static void paintEdge(Canvas canvas, RRect band, Color here) =>
      canvas.drawRRect(
        band.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = edge(here),
      );
}
