/// How a row of a tree begins, in the library, the picker and on the phone
/// alike: set in as deep as it lies, a line down beside it for each thing it
/// lies in, then its icon — or, where it unfolds, a chevron (ADR 68).
library;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import 'marks.dart';
import 'palette.dart';
import 'thing_icons.dart';
import 'tones.dart';

class TreeRow extends StatelessWidget {
  const TreeRow({
    required this.thing,
    required this.level,
    required this.child,
    this.lineFrom = 0,
    this.colour,
    this.unfolded,
    this.onFold,
    super.key,
  });

  /// What it is, for its icon.
  final Thing thing;

  /// The icon's colour in place of its kind's: a notebook's own.
  final Color? colour;

  /// How deep it lies; and from which level on a line runs down beside what
  /// lies in it.
  final int level;
  final int lineFrom;

  /// Whether what is in it shows beneath it, which a chevron says in place of
  /// the icon; null for what does not unfold.
  final bool? unfolded;

  /// Unfolds or folds it by a click on the chevron, where one on the row does
  /// something else.
  final VoidCallback? onFold;

  /// Its name, and what is said after it.
  final Widget child;

  /// How far from its edge a row begins.
  static double marginOf(BuildContext context) =>
      context.tones.touched ? 10 : Sizes.band;

  @override
  Widget build(BuildContext context) {
    final touched = context.tones.touched;
    final indent = touched ? Sizes.touchIndent : Sizes.indent;
    final icon = touched ? Sizes.touchIcon : Sizes.icon;
    final margin = marginOf(context);
    return CustomPaint(
      painter: _Lines(
        at: <double>[
          for (var i = lineFrom; i < level; i++) margin + i * indent + icon / 2,
        ],
      ),
      child: Padding(
        padding: EdgeInsets.only(left: margin + level * indent, right: margin),
        child: Row(
          children: <Widget>[
            if (unfolded case final open?)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onFold,
                child: SizedBox(
                  width: touched ? Sizes.touchIconRoom : Sizes.iconRoom,
                  height: double.infinity,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: icon,
                      child: FoldMark(open: open, size: touched ? 14 : 12),
                    ),
                  ),
                ),
              )
            else
              ThingIcon(thing, colour: colour),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// The lines down beside a row.
class _Lines extends CustomPainter {
  const _Lines({required this.at});

  final List<double> at;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Palette.edge
      ..strokeWidth = 1;
    for (final x in at) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_Lines old) => !listEquals(old.at, at);
}
