/// What a page holds, to go to on a phone (ADR 65): its headings and the
/// pages of its PDFs, reading down it. And its words, to copy.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/foundation.dart';

/// A place on a page that its contents list.
@immutable
class OutlineEntry {
  const OutlineEntry({
    required this.elementId,
    required this.bounds,
    this.title = '',
    this.level = 0,
    this.block,
    this.assetId,
    this.pdfPage,
  });

  /// The element it is, or is in.
  final String elementId;

  /// Where that element lies.
  final Aabb bounds;

  /// A heading's words; empty for a page of a PDF.
  final String title;

  /// How far it is set in: 0 for a heading of the first kind.
  final int level;

  /// The paragraph of the text box the heading is.
  final int? block;

  /// The PDF, and which page of it, from 0.
  final String? assetId;
  final int? pdfPage;
}

/// The contents of [document]: reading down it, and across what lies side
/// by side.
List<OutlineEntry> outlineOf(PageDocument document) {
  final elements = document.elements.toList()
    ..sort((a, b) {
      final down = a.bounds.top.compareTo(b.bounds.top);
      return down != 0 ? down : a.bounds.left.compareTo(b.bounds.left);
    });
  return <OutlineEntry>[
    for (final element in elements)
      if (element is PdfElement)
        OutlineEntry(
          elementId: element.id,
          bounds: element.bounds,
          level: 1,
          assetId: element.assetId,
          pdfPage: element.pageIndex,
        )
      else if (element is TextElement)
        for (final (index, block) in element.blocks.indexed)
          if (block.embed case final embed?
              when embed.kind == EmbedKind.pdfPage)
            OutlineEntry(
              elementId: element.id,
              bounds: element.bounds,
              level: 1,
              block: index,
              assetId: embed.assetId,
              pdfPage: embed.pageIndex,
            )
          else if (_levelOf(block.kind) case final level?
              when block.plainText.trim().isNotEmpty)
            OutlineEntry(
              elementId: element.id,
              bounds: element.bounds,
              title: block.plainText.trim(),
              level: level,
              block: index,
            ),
  ];
}

int? _levelOf(TextBlockKind kind) => switch (kind) {
  TextBlockKind.heading1 => 0,
  TextBlockKind.heading2 => 1,
  TextBlockKind.heading3 => 2,
  _ => null,
};

/// The words of [blocks] as they are copied from the phone: a paragraph to
/// a line, a table's cells in a row apart by tabs, formulas as `$LaTeX$`.
String wordsOf(List<TextBlock> blocks) {
  final out = StringBuffer();
  TextBlock? before;
  for (final block in blocks) {
    final embed = block.embed;
    final words = embed != null
        ? embed.text ?? embed.name ?? ''
        : <String>[
            for (final run in block.runs)
              run.isMath ? '\$${run.text}\$' : run.text,
          ].join();
    if (before != null) {
      final last = before.cell;
      final cell = block.cell;
      final beside =
          last != null &&
          cell != null &&
          last.row == cell.row &&
          last.column != cell.column;
      out.write(beside ? '\t' : '\n');
    }
    out.write(words);
    before = block;
  }
  return out.toString().trim();
}
