/// What is on the page being read, to go to: its headings, and the pages of its
/// PDFs as they look, with what was written on them (ADR 79).
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show SliverConstraints, SliverGridLayout, SliverGridRegularTileLayout;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../files/page_picture.dart';
import '../layer/film.dart' show OnceSeen;
import '../look/band.dart';
import '../look/controls.dart';
import '../look/cursor_list.dart';
import '../look/palette.dart';
import '../look/tones.dart';
import '../providers.dart';
import 'page_outline.dart';
import 'reading_rows.dart';

class ReadingContentsView extends StatelessWidget {
  const ReadingContentsView({
    required this.pageId,
    required this.document,
    required this.onGo,
    required this.onFit,
    required this.onCopy,
    super.key,
  });

  final String pageId;
  final PageDocument document;

  /// Goes to a place on the page.
  final ValueChanged<OutlineEntry> onGo;
  final VoidCallback onFit;
  final VoidCallback onCopy;

  /// How wide the picture of a PDF's page is at least, and how tall for that.
  static const double _wide = 96;
  static const double _tall = 1.3;

  @override
  Widget build(BuildContext context) {
    final entries = outlineOf(document);
    return Padding(
      padding: readingMargin,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(
            child: ReadingList(
              title: 'On this page',
              slivers: <Widget>[
                if (entries.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: EmptyMessage('It has no headings'),
                    ),
                  ),
                for (final run in _runs(entries))
                  if (run.first.pdfPage == null)
                    SliverList.builder(
                      itemCount: run.length,
                      itemBuilder: (context, index) => ReadingRow(
                        title: run[index].title,
                        inset: run[index].level * Sizes.touchIndent,
                        onTap: () => onGo(run[index]),
                      ),
                    )
                  else ...<Widget>[
                    SliverToBoxAdapter(child: _PdfName(run.first.assetId!)),
                    SliverGrid.builder(
                      gridDelegate: _PdfPages(
                        wide: _wide,
                        shape: _tall,
                        foot: CursorList.scaled(context, 24),
                      ),
                      itemCount: run.length,
                      itemBuilder: (context, index) => _PdfPage(
                        run[index],
                        pageId: pageId,
                        document: document,
                        onTap: () => onGo(run[index]),
                      ),
                    ),
                  ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 4),
            child: LayoutBuilder(
              builder: (context, room) {
                final fit = PillButton('Fit to the width', onPressed: onFit);
                final copy = PillButton('Copy words …', onPressed: onCopy);
                // Large words have a line each.
                return room.maxWidth < CursorList.scaled(context, 300)
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: <Widget>[fit, copy],
                      )
                    : Row(
                        spacing: 8,
                        children: <Widget>[
                          Expanded(child: fit),
                          Expanded(child: copy),
                        ],
                      );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// [entries] in runs: of headings, and of the pages of one PDF.
  static List<List<OutlineEntry>> _runs(List<OutlineEntry> entries) {
    final runs = <List<OutlineEntry>>[];
    for (final entry in entries) {
      if (runs.isNotEmpty && runs.last.last.assetId == entry.assetId) {
        runs.last.add(entry);
      } else {
        runs.add(<OutlineEntry>[entry]);
      }
    }
    return runs;
  }
}

/// As many pages beside each other as there is room for, each with its number
/// beneath.
class _PdfPages extends SliverGridDelegateWithMaxCrossAxisExtent {
  const _PdfPages({required this.wide, required this.shape, required this.foot})
    : super(maxCrossAxisExtent: wide * 1.5);

  final double wide;
  final double shape;
  final double foot;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final across = (constraints.crossAxisExtent / wide).floor().clamp(1, 12);
    final width = constraints.crossAxisExtent / across;
    return SliverGridRegularTileLayout(
      crossAxisCount: across,
      mainAxisStride: width * shape + foot,
      crossAxisStride: width,
      childMainAxisExtent: width * shape + foot,
      childCrossAxisExtent: width,
      reverseCrossAxis: false,
    );
  }

  @override
  bool shouldRelayout(_PdfPages old) =>
      old.wide != wide || old.shape != shape || old.foot != foot;
}

class _PdfName extends ConsumerWidget {
  const _PdfName(this.assetId);

  final String assetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ReadingHeading(
    ref.watch(assetRefProvider(assetId)).value?.originalName ?? 'PDF',
  );
}

/// A page of a PDF as it looks on the page, and its number.
class _PdfPage extends StatelessWidget {
  const _PdfPage(
    this.entry, {
    required this.pageId,
    required this.document,
    required this.onTap,
  });

  final OutlineEntry entry;
  final String pageId;
  final PageDocument document;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Page ${entry.pdfPage! + 1}',
    child: Band(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(5, 5, 5, 0),
        child: Column(
          children: <Widget>[
            Expanded(
              child: OnceSeen(
                builder: (_, {required seen}) => seen
                    ? _Part(pageId, document, entry.bounds)
                    : const SizedBox.expand(),
              ),
            ),
            SizedBox(
              height: CursorList.scaled(context, 24),
              child: Center(
                child: ExcludeSemantics(
                  child: Text(
                    '${entry.pdfPage! + 1}',
                    style: Lettering.aside.copyWith(
                      fontSize: context.tones.small,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// [region] of the page, drawn small: paper, until it is.
class _Part extends ConsumerStatefulWidget {
  const _Part(this.pageId, this.document, this.region);

  final String pageId;
  final PageDocument document;
  final Aabb region;

  @override
  ConsumerState<_Part> createState() => _PartState();
}

class _PartState extends ConsumerState<_Part> {
  /// How many pixels wide it is drawn.
  static const int _pixels = 300;

  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    unawaited(_draw());
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _draw() async {
    try {
      final store = await ref.read(storeProvider.future);
      final page = await store.pages.findPage(widget.pageId);
      if (page == null || !mounted) return;
      final sheets = widget.document.canvas.sheetsShown;
      final image = await ref
          .read(pagePicturesProvider)
          .inTurn(
            () => mounted,
            () => partOfPage(
              store,
              page,
              widget.document,
              region: widget.region,
              width: _pixels,
              sheet: sheets?.sheetAt(widget.region.centerY),
            ),
          );
      if (mounted && image != null) {
        setState(() => _image = image);
      } else {
        image?.dispose();
      }
    } on Object {
      // One that cannot be drawn is a sheet with nothing on it.
    }
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: ColoredBox(
      color: Tones.paper,
      child: SizedBox.expand(
        child: _image == null
            ? null
            : RawImage(
                image: _image,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
              ),
      ),
    ),
  );
}
