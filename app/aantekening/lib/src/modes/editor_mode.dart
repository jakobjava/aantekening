/// The modes the window is in, as in vim: what the keys do depends on
/// whether the page is being moved about, typed on, drawn on or selected
/// from.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/palette.dart';

/// What the keys do just now, and the colour each is named in: normal green,
/// insert blue, select yellow, draw pink.
enum EditorMode {
  /// Moving about the page and from page to page, every letter a command.
  normal('Normal', Palette.green, PaperPalette.green),

  /// Typing in a text box: the keys type.
  insert('Insert', Palette.blue, PaperPalette.blue),

  /// Drawing with the pen, the highlighter, shapes or the eraser.
  draw('Draw', Palette.pink, PaperPalette.pink),

  /// Picking out what is on the page, by lasso or by the keys.
  select('Select', Palette.yellow, PaperPalette.yellow);

  const EditorMode(this.label, this.colour, this.paperColour);

  final String label;

  /// The mode's colour on the board: its name in the status line.
  final Color colour;

  /// The mode's colour made dark enough for the white paper: the ring
  /// round what the keys moved to, the labels to jump by.
  final Color paperColour;
}

/// The mode the page is in, as the page editor reports it: typing while a
/// text box has the caret, drawing while a pen is in hand, and so on.
class PageMode extends Notifier<EditorMode> {
  @override
  EditorMode build() => EditorMode.normal;

  // A setter would read as a field; this is the page saying what it is in.
  // ignore: use_setters_to_change_properties
  void report(EditorMode mode) => state = mode;
}

final pageModeProvider = NotifierProvider<PageMode, EditorMode>(PageMode.new);

/// The mode the window is in: the page's.
final editorModeProvider = Provider<EditorMode>(
  (ref) => ref.watch(pageModeProvider),
);
