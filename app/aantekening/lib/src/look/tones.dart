/// The colours of the interface by what they are for, each one of the
/// palette's ([Palette]).
library;

import 'package:flutter/material.dart';

import 'palette.dart';

/// The colours of the interface by what they are for.
///
/// Everything drawn around the notes takes its colour from here, and every
/// colour here is one of [Palette]'s, each kept to its job (ADR 68), but for
/// [here], the person's own.
@immutable
class Tones extends ThemeExtension<Tones> {
  const Tones({this.touched = false, this.here = Palette.blue});

  /// Whether the window is worked by finger, as on a phone: nothing to touch
  /// in it is then smaller than [Sizes.touch].
  final bool touched;

  /// The colour of where one is: the notebook's (ADR 71).
  final Color here;

  /// The two sizes of the interface's words: a little larger for a finger.
  double get body => touched ? Lettering.touchBody : Lettering.body;
  double get small => touched ? Lettering.touchSmall : Lettering.small;

  /// The paper pages are written on, white as the frame is dark.
  static const Color paper = PaperPalette.paper;

  /// What everything is drawn on.
  Color get base => Palette.base;

  /// Text, and whatever is drawn as text is.
  Color get text => Palette.text;

  /// Behind the panes beside the page, and the bar: what lies round it.
  Color get pane => Palette.side;

  /// What sheets of paper lie on, for a page shown as pages.
  Color get desk => Palette.side;

  /// Behind what the pointer is over.
  Color get hover => Palette.raised;

  /// Behind what is being pressed.
  Color get pressed => Palette.picked;

  /// Lines between things: the hairline rules.
  Color get line => Palette.line;

  /// The edge of a field or a button with the keyboard on it.
  Color get strongLine => here;

  /// What a button or a field is filled with.
  Color get control => Palette.raised;

  /// Text of what is off or cannot be used just now: what nobody has to
  /// read.
  Color get faint => Palette.dim;

  /// Text that says less: hints, counts, shortcuts, paths.
  Color get muted => Palette.quiet;

  /// Behind what is picked: the cursor's row, the tab showing.
  Color get selection => Palette.picked;

  /// What has the focus, is picked or pressed in.
  Color get emphasis => Palette.text;

  /// Text on [emphasis].
  Color get onEmphasis => Palette.base;

  /// What the app writes on the white paper of a page: the caret, the line
  /// under a title.
  Color get paperEmphasis => PaperPalette.ink;

  /// Round what is picked or being worked on, on the paper: a text box, a
  /// picture, the formula being typed.
  Color get paperPicked => PaperPalette.blue;

  /// Behind text selected on the page.
  Color get paperSelection => PaperPalette.selection;

  /// Behind the formula being edited, and round it.
  Color get paperFill => PaperPalette.paper;
  Color get paperOutline => PaperPalette.blue;

  /// Behind words a search found on the page: a highlighter's yellow.
  Color get paperMatch => PaperPalette.match;

  /// What floats over the page — the status line, the guide, the picker —
  /// is filled with.
  Color get glass => Palette.float;

  /// What is picked, or where the keys are, among what floats.
  Color get lift => Palette.picked;

  /// What the pointer is over, among what floats.
  Color get veil => Palette.raised;

  /// What a menu or a dialog is filled with.
  Color get raised => Palette.float;

  /// The edge of what floats, setting it off what lies beneath.
  Color get frame => Palette.edge;

  /// Over the window, behind what has to be answered.
  Color get scrim => const Color(0x59000000);

  @override
  Tones copyWith() => this;

  @override
  Tones lerp(Tones? other, double t) => this;
}

extension ToneAccess on BuildContext {
  /// The tones of the theme here, or the same where a theme has none — a
  /// widget tested on its own, say.
  Tones get tones => Theme.of(this).extension<Tones>() ?? const Tones();
}
