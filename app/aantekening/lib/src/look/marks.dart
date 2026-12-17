/// The few signs the interface sets where a word would be too long —
/// closing, adding, opening a row, ticking — as characters of the type it
/// is set in, Libertinus Serif: nothing is drawn as an icon (ADR 61).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'chalk.dart';

/// A sign, and the character it is set as.
enum MarkShape {
  close('×'),
  add('+'),
  remove('−'),
  check('✔'),
  chevronRight('›'),
  chevronDown('›', turns: 1),
  chevronUp('›', turns: -1),
  chevronLeft('‹'),
  arrowUp('↑'),
  arrowDown('↓'),
  arrowLeft('←'),
  arrowRight('→'),

  /// Three dots in a row: more commands.
  more('⋯'),

  /// A drop-down: the sign of a row that opens, turned down.
  dropdown('›', turns: 1),

  /// Something to take hold of.
  grip('≡'),

  /// An empty box, and one filled in.
  box('□'),
  boxTicked('■');

  const MarkShape(this.character, {this.turns = 0});

  /// The character it is set as.
  final String character;

  /// How far it is turned, in quarter turns clockwise: the type has a sign
  /// pointing right where one pointing down is wanted.
  final int turns;
}

/// [shape], set in a square [size] across in the colour of the icons here,
/// or [color].
///
/// It stands in an icon's place, taking its colour from an [IconTheme] —
/// so a button that greys out its icon greys out its mark.
class Mark extends StatelessWidget {
  const Mark(this.shape, {this.size = 12, this.color, super.key});

  final MarkShape shape;
  final double size;
  final Color? color;

  /// How large the character is set, for a mark [size] across: signs sit
  /// in the middle of a line of type, smaller than its height.
  static double typeSizeFor(double size) =>
      math.max(Lettering.small, size * 1.6);

  @override
  Widget build(BuildContext context) {
    final icons = IconTheme.of(context);
    final color =
        this.color ??
        icons.color?.withValues(
          alpha: (icons.color!.a * (icons.opacity ?? 1)).clamp(0, 1),
        ) ??
        DefaultTextStyle.of(context).style.color ??
        Chalk.chalk;
    Widget sign = Text(
      shape.character,
      maxLines: 1,
      softWrap: false,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontFamily: Lettering.serif,
        fontSize: typeSizeFor(size),
        height: 1,
        color: color,
      ),
    );
    if (shape.turns != 0) {
      sign = RotatedBox(quarterTurns: shape.turns, child: sign);
    }
    return SizedBox.square(
      dimension: size,
      // The character may be wider than the square it stands in; it is
      // set over its edges rather than squeezed.
      child: OverflowBox(
        maxWidth: double.infinity,
        maxHeight: double.infinity,
        child: Center(child: sign),
      ),
    );
  }
}
