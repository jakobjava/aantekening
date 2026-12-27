/// The words round what was found in a text, those found marked.
library;

import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/painting.dart';

import '../look/palette.dart';

/// How the words found are marked on the dark: as ink on yellow.
const TextStyle foundOnDark = TextStyle(
  color: Palette.base,
  backgroundColor: Palette.yellow,
);

/// [snippet] with the words found in it in [found], in [style] otherwise.
///
/// SQLite marks the words with two control characters chosen because they
/// cannot occur in a note, so a page containing markup cannot fake a mark.
TextSpan highlightedSnippet(
  String snippet, {
  TextStyle? style,
  TextStyle found = foundOnDark,
}) {
  final children = <InlineSpan>[];
  var index = 0;

  while (index < snippet.length) {
    final start = snippet.indexOf(SnippetMarkers.start, index);
    if (start < 0) {
      children.add(TextSpan(text: snippet.substring(index)));
      break;
    }
    if (start > index) {
      children.add(TextSpan(text: snippet.substring(index, start)));
    }

    final end = snippet.indexOf(SnippetMarkers.end, start + 1);
    if (end < 0) {
      children.add(TextSpan(text: snippet.substring(start + 1)));
      break;
    }
    children.add(
      TextSpan(text: snippet.substring(start + 1, end), style: found),
    );
    index = end + 1;
  }

  return TextSpan(style: style, children: children);
}
