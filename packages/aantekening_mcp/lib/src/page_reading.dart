/// A page read for an agent: Markdown, formulas as LaTeX; a printout's
/// own text with what was typed onto it where it was typed, as a PDF of
/// the page has it; and pictures of what can only be seen — a printout
/// written on, a picture, handwriting.
library;

import 'package:aantekening_core/aantekening_core.dart';

import 'printouts.dart';
import 'visual_drawing.dart';

/// What a page says, and the pictures of what on it is seen.
final class PageReading {
  const PageReading(this.text, this.pictures);

  /// Markdown, under the page's title. Each picture is named in it where
  /// it stands: `[Picture 2: …]`.
  final String text;

  /// [text]'s pictures, the first first.
  final List<Picture> pictures;
}

/// Reads pages (see the library comment), their printouts and pictures
/// from [_printouts].
final class PageReader {
  PageReader(this._printouts) : _drawing = VisualDrawing(_printouts);

  final Printouts _printouts;
  final VisualDrawing _drawing;

  /// [document], titled [title], in [path] — the notebook and sections it
  /// is in — made on [made] and tagged [tags].
  Future<PageReading> read(
    PageDocument document, {
    required String title,
    required String path,
    required DateTime made,
    List<String> tags = const <String>[],
  }) async {
    final digest = PageDigest.of(document, title: title);
    final elements = <String, NoteElement>{
      for (final element in document.elements) element.id: element,
    };
    final items = <String, DigestItem>{
      for (final item in digest.items) item.elementId: item,
    };

    // What was typed onto each printout, read where it stands on it.
    final read = <String, String>{};
    final typedOn = <String>{};
    for (final item in digest.items) {
      final element = elements[item.elementId];
      final visual = _sheetVisual(digest, item);
      if (element is! PdfElement) continue;
      final typed = <String>[
        for (final id in visual?.elementIds.skip(1) ?? const <String>[])
          if (items[id]?.kind == DigestKind.text) id,
      ];
      final words = await _printouts.wordsOn(element);
      if (words.isEmpty) continue;
      read[element.id] = SheetReading.read(element.bounds, words, <SheetTyping>[
        for (final id in typed)
          (
            text: items[id]!.passages.map((passage) => passage.text).join('\n'),
            box: elements[id]!.bounds,
          ),
      ]);
      typedOn.addAll(typed);
    }

    // What can only be seen, drawn, numbered in the order it comes.
    final pictures = <Picture>[];
    final number = <String, int>{};
    for (final item in digest.items) {
      for (final id in item.visualIds) {
        if (number.containsKey(id)) continue;
        final visual = digest.visual(id)!;
        if (!_seen(visual, elements)) continue;
        final picture = await _drawing.draw(document, visual);
        if (picture == null) continue;
        pictures.add(picture);
        number[id] = pictures.length;
      }
    }

    final body = <String>[];
    final named = <String>{};
    for (final item in digest.items) {
      if (typedOn.contains(item.elementId)) continue;
      final sheet = read[item.elementId];
      final element = elements[item.elementId];
      if (sheet != null && element is PdfElement) {
        body.add(
          'Printout, page ${element.pageIndex + 1} of a PDF, with what was '
          'typed onto it between ${SheetReading.open} and '
          '${SheetReading.close} where it was typed:\n$sheet',
        );
      } else {
        body.addAll(item.passages.map((passage) => passage.text));
      }
      for (final id in item.visualIds) {
        if (!named.add(id)) continue;
        final visual = digest.visual(id)!;
        final shown = number[id];
        body.add(switch ((shown, visual.kind)) {
          (final int n, _) => '[Picture $n: ${visual.description}]',
          (null, DigestKind.drawing) =>
            '[${visual.description}: not readable as text]',
          _ => '[${visual.description}${_notes(item)}]',
        });
      }
    }

    final heading = title.trim().isEmpty ? 'Untitled' : title.trim();
    final out = StringBuffer()
      ..writeln('# $heading')
      ..writeln(
        <String>[
          path,
          dayOf(made),
          if (tags.isNotEmpty) tags.map((tag) => '#$tag').join(' '),
          '${digest.link}',
        ].join(' · '),
      );
    if (body.isEmpty) {
      out
        ..writeln()
        ..writeln('(The page is empty.)')
        ..write(_ids(document));
      return PageReading(out.toString(), pictures);
    }
    out.writeln();
    final ids = _ids(document);
    for (final (index, text) in body.indexed) {
      if (index > 0) {
        // Lines of one list or table stay together; the rest are
        // paragraphs of their own.
        final together =
            _line.hasMatch(text) && _line.hasMatch(body[index - 1]);
        out.write(together ? '\n' : '\n\n');
      }
      out.write(text);
    }
    out
      ..writeln()
      ..write(ids);
    return PageReading(out.toString(), pictures);
  }

  /// What edit_page names the elements of [document] by, and the changes
  /// agents made to it.
  static String _ids(PageDocument document) {
    final named = <String>[
      for (final element in document.sortedByZ)
        if (_kindOf(element) case final kind?)
          '${switch (element) {
            TextElement(:final blocks) => '$kind ${element.id} ("${_start(blocks)}")',
            PlotElement(:final plot) => '$kind ${element.id} (${plot.entries.map((entry) => entry.latex).where((latex) => latex.isNotEmpty).join('; ')})',
            TikzElement() => 'TikZ $kind ${element.id}',
            _ => '$kind ${element.id}',
          }} ${_where(element.frame)}',
    ];
    final out = StringBuffer();
    if (named.isNotEmpty) {
      out.writeln('\nElements, for edit_page: ${named.join('; ')}.');
    }
    final changes = document.agentChanges;
    if (changes.isNotEmpty) {
      out.writeln(
        'Changes agents made here, which the person may undo: '
        '${changes.map((change) => '${change.by}, ${dayOf(DateTime.fromMillisecondsSinceEpoch(change.at))}: ${change.why.isEmpty ? 'no reason given' : change.why}${change.on ? '' : ' (undone)'}').join('; ')}.',
      );
    }
    return out.toString();
  }

  /// Where [frame] is, as edit_page's "at" takes it.
  static String _where(Frame frame) =>
      'at x ${frame.x.round()}, y ${frame.y.round()}, '
      '${frame.width.round()} × ${frame.height.round()}';

  static String? _kindOf(NoteElement element) => switch (element) {
    TextElement() => 'text box',
    PlotElement() => 'plot',
    ImageElement() => 'picture',
    PdfElement() => 'printout',
    InkElement() => 'drawing',
    TikzElement() => 'drawing',
  };

  /// The first words of [blocks].
  static String _start(List<TextBlock> blocks) {
    final text = blocks
        .map((block) => block.plainText)
        .where((text) => text.trim().isNotEmpty)
        .join(' ')
        .trim();
    return text.length <= 40 ? text : '${text.substring(0, 39)}…';
  }

  /// Whether [visual] says something its text does not, and is drawn:
  /// handwriting, wherever it is; a picture; a printout with handwriting or
  /// drawing on it, or one with no text of its own — a scan. What is typed
  /// onto a printout is read where it stands, not drawn.
  static bool _seen(DigestVisual visual, Map<String, NoteElement> elements) {
    if (visual.kind == DigestKind.drawing) return true;
    if (visual.kind == DigestKind.picture) return true;
    if (visual.elementIds.any((id) => elements[id] is InkElement)) {
      return true;
    }
    final sheet = visual.elementIds.isEmpty
        ? null
        : elements[visual.elementIds.first];
    return switch (sheet) {
      PdfElement(:final extractedText) =>
        extractedText == null || extractedText.trim().isEmpty,
      _ => false,
    };
  }

  /// The visual [item] is the sheet of — a printout or picture shown with
  /// what is on it — or null if it is none.
  static DigestVisual? _sheetVisual(PageDigest digest, DigestItem item) {
    if (item.kind != DigestKind.pdfPage && item.kind != DigestKind.picture) {
      return null;
    }
    for (final id in item.visualIds) {
      final visual = digest.visual(id);
      if (visual != null &&
          visual.elementIds.isNotEmpty &&
          visual.elementIds.first == item.elementId) {
        return visual;
      }
    }
    return null;
  }

  /// A list item's or a table row's line of Markdown.
  static final RegExp _line = RegExp(r'^\s*(?:[-*] |\d+\. |\|)');

  static String _notes(DigestItem item) =>
      item.notes.isEmpty ? '' : ' — ${item.notes.join('; ')}';

  /// [day] as it is said: 3 March 2026.
  static String dayOf(DateTime day) =>
      '${day.day} ${_months[day.month - 1]} ${day.year}';

  static const List<String> _months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
}
