/// The colours of the interface by what they are for, each one of the
/// chalk palette's ([Chalk]).
library;

import 'package:flutter/material.dart';

import 'chalk.dart';

/// The colours of the interface by what they are for.
///
/// Everything drawn around the notes takes its colour from here, and every
/// colour here is one of [Chalk]'s, each kept to its job: the frame is one
/// board in one look (ADR 66), and nothing is mixed, chosen or let through.
@immutable
class Tones extends ThemeExtension<Tones> {
  const Tones({this.touched = false});

  /// Whether the window is worked by finger, as on a phone: nothing to touch
  /// in it is then smaller than [Sizes.touch].
  final bool touched;

  /// The paper pages are written on, white as the frame is dark.
  static const Color paper = PaperChalk.paper;

  /// What everything is drawn on.
  Color get base => Chalk.board;

  /// Text, and whatever is drawn as text is.
  Color get text => Chalk.bright;

  /// Behind the panes beside the page: the board, as all of the frame is.
  Color get pane => Chalk.board;

  /// What sheets of paper lie on, for a page shown as pages.
  Color get desk => Chalk.board;

  /// Behind what the pointer is over.
  Color get hover => Chalk.raised;

  /// Behind what is being pressed.
  Color get pressed => Chalk.raised;

  /// Lines between things: the hairline rules.
  Color get line => Chalk.rule;

  /// The edges of fields and of buttons with an outline.
  Color get strongLine => Chalk.dim;

  /// Text of what is off or cannot be used just now: what nobody has to
  /// read.
  Color get faint => Chalk.dim;

  /// Text that says less: hints, counts, shortcuts, paths.
  Color get muted => Chalk.chalk;

  /// Behind what is picked: the cursor's row, the tab showing.
  Color get selection => Chalk.raised;

  /// What has the focus, is picked or pressed in.
  Color get emphasis => Chalk.bright;

  /// Text on [emphasis].
  Color get onEmphasis => Chalk.board;

  /// What marks things on the white paper of a page: the caret, the formula
  /// being edited, what is picked.
  Color get paperEmphasis => PaperChalk.ink;

  /// Behind text selected on the page.
  Color get paperSelection => PaperChalk.selection;

  /// Behind the formula being edited, and round it.
  Color get paperFill => Color.alphaBlend(PaperChalk.shade, paper);
  Color get paperOutline => PaperChalk.grey;

  /// Behind words a search found on the page: a highlighter's yellow.
  Color get paperMatch => PaperChalk.match;

  /// What floats over the page — the status line, the guide, the picker —
  /// is filled with: the board, solid.
  Color get glass => Chalk.board;

  /// What is picked, or where the keys are, among what floats.
  Color get lift => Chalk.raised;

  /// What the pointer is over, among what floats.
  Color get veil => Chalk.raised;

  /// What a menu or a dialog is filled with.
  Color get raised => Chalk.board;

  /// The frame round what floats, setting it off what lies beneath.
  Color get frame => Chalk.dim;

  /// Over the window, behind a dialog: nothing, as nothing is let through.
  Color get scrim => const Color(0x00000000);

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
