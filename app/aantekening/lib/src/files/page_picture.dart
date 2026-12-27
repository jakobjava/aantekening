/// A page drawn small, as one knows it at a glance: its top, as it was last
/// saved. And a part of one drawn as large as wanted, for a sheet of it or the
/// words found on it.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../editor/page_title.dart';
import '../look/dates.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../providers.dart';
import 'page_printer.dart';

/// The pictures drawn, those shown last kept.
class PagePictures {
  /// How many pixels wide each is, for a screen of twice as many as it says.
  static const int width = 480;

  /// How much of a page without sheets is in it, and how tall it is for its
  /// width.
  static const double _wide = 1000;
  static const double shape = 0.62;

  /// How many are kept.
  static const int _most = 60;

  final LinkedHashMap<String, (String stamp, ui.Image image)> _kept =
      LinkedHashMap<String, (String, ui.Image)>();

  /// The one being drawn, which the next waits for: a menu of them does not
  /// hold up what is typed.
  Future<void> _drawing = Future<void>.value();

  /// Does [draw] once what was asked for before it is drawn; unless by then it
  /// is no longer [wanted].
  Future<T?> inTurn<T>(bool Function() wanted, Future<T?> Function() draw) {
    final drawn = _drawing.then((_) => wanted() ? draw() : null);
    _drawing = drawn.then<void>((_) {}, onError: (Object _) {});
    return drawn;
  }

  static String _stampOf(PageRef page) =>
      '${page.revision} ${page.updatedAt} ${page.title}';

  /// The picture of [pageId] drawn last, and whether it is of [page] as it is
  /// now.
  (ui.Image, {bool fresh})? of(PageRef page) {
    final kept = _kept.remove(page.id);
    if (kept == null) return null;
    _kept[page.id] = kept;
    return (kept.$2, fresh: kept.$1 == _stampOf(page));
  }

  /// Draws [page], once those asked for before it are done; unless by then it
  /// is no longer [wanted].
  Future<ui.Image?> draw(
    AantekeningStore store,
    PageRef page,
    bool Function() wanted,
  ) => inTurn(wanted, () async {
    final document = await store.pages.loadDocument(page.id);
    if (document == null) return null;
    final image = await _pictureOf(store, page, document);
    _kept[page.id] = (_stampOf(page), image);
    if (_kept.length > _most) _kept.remove(_kept.keys.first);
    return image;
  });

  static Future<ui.Image> _pictureOf(
    AantekeningStore store,
    PageRef page,
    PageDocument document,
  ) async {
    final sheets = document.canvas.sheetsShown;
    // What was written to the left of where a page begins is there too.
    final left = sheets == null && !document.contentBounds.isEmpty
        ? math.min(0.0, document.contentBounds.left - 24)
        : 0.0;
    final wide = sheets == null ? _wide : sheets.bandOf(0).width;
    return partOfPage(
      store,
      page,
      document,
      region: Aabb(left, 0, left + wide, wide * shape),
      width: width,
      sheet: sheets == null ? null : 0,
    );
  }
}

/// [region] of [document], the page [page]'s, drawn [width] pixels wide as the
/// page shows it, its title with it: of a page shown as sheets, what is on
/// [sheet]. The words of [found] are marked, as the page marks them.
Future<ui.Image> partOfPage(
  AantekeningStore store,
  PageRef page,
  PageDocument document, {
  required Aabb region,
  required int width,
  int? sheet,
  SearchTerms? found,
}) async {
  final made = DateTime.fromMillisecondsSinceEpoch(page.createdAt);
  final section = await store.library.findSection(page.sectionId);
  final notebook = section == null
      ? null
      : await store.library.findNotebook(section.notebookId);
  final printer = PagePrinter(store, found: found);
  try {
    final strip = (await printer.draw(
      document,
      PrintedSheet(
        region: region,
        shown: region,
        width: width.toDouble(),
        height: width * region.height / region.width,
        scale: width / region.width,
        sheet: sheet,
      ),
      dpi: 96,
      header: CanvasHeader(
        frame: PageTitle.frame,
        child: PrintedTitle(
          title: page.title,
          date: <String>[dayOf(made), timeOf(made)],
          colour: notebook == null ? null : notebookColour(notebook),
          found: found,
        ),
      ),
    )).first;
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      strip.rgba,
      strip.width,
      strip.height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return await done.future;
  } finally {
    await printer.close();
  }
}

final pagePicturesProvider = Provider<PagePictures>((ref) => PagePictures());

/// The picture of a page, drawn again once it has changed — and one that is
/// being written on, once the hand rests.
final pagePictureProvider = FutureProvider.autoDispose
    .family<ui.Image?, String>((ref, pageId) async {
      const rests = Duration(seconds: 2);
      ref
        ..watch(libraryRevisionProvider)
        ..watch(pageContentsRevisionProvider);
      final resting = Completer<void>();
      Timer? rest;
      ref.onDispose(() {
        rest?.cancel();
        if (!resting.isCompleted) resting.complete();
      });
      try {
        final store = await ref.watch(storeProvider.future);
        final page = await store.pages.findPage(pageId);
        if (page == null || !ref.mounted) return null;
        final pictures = ref.read(pagePicturesProvider);
        final kept = pictures.of(page);
        if (kept != null) {
          final (image, :fresh) = kept;
          if (fresh) return image;
          rest = Timer(rests, resting.complete);
          await resting.future;
          if (!ref.mounted) return image;
        }
        return await pictures.draw(store, page, () => ref.mounted);
      } on Object {
        // A page that cannot be drawn is a sheet with nothing on it.
        return null;
      }
      // A picture is looked at in passing: there or not, it is not tried for.
    }, retry: (_, _) => null);

/// The picture of [pageId], filling what room it is given from the page's top
/// left: paper, until it is drawn.
class PagePicture extends ConsumerWidget {
  const PagePicture(this.pageId, {this.radius = 4, super.key});

  /// The page, or null for paper with nothing on it.
  final String? pageId;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = pageId;
    final image = id == null ? null : ref.watch(pagePictureProvider(id)).value;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: PaperPalette.paper,
        child: SizedBox.expand(
          child: image == null
              ? null
              : RawImage(
                  image: image,
                  fit: BoxFit.cover,
                  alignment: Alignment.topLeft,
                ),
        ),
      ),
    );
  }
}
