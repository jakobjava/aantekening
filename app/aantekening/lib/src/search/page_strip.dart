/// A strip cut from a page round the words found on it, as it looks there: with
/// the ink beside them, a formula, the edge of a picture.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../editor/page_title.dart';
import '../editor/text/text_box_editor.dart';
import '../editor/text/text_styles.dart';
import '../files/offscreen_text.dart';
import '../files/page_picture.dart';
import '../look/palette.dart';
import '../providers.dart';
import 'snippet.dart';

/// Which strip: of which page, round which words — its title, with none — and
/// how large, in pixels, [scale] of them to one of the window's.
typedef _Strip = ({
  String pageId,
  String words,
  int width,
  int height,
  double scale,
});

/// The pages strips were cut from last, read once for all the words typed.
class _PagesRead {
  static const int _most = 16;

  final LinkedHashMap<String, (int revision, PageDocument document)> _kept =
      LinkedHashMap<String, (int, PageDocument)>();

  Future<PageDocument?> of(AantekeningStore store, PageRef page) async {
    final kept = _kept.remove(page.id);
    final document = kept != null && kept.$1 == page.revision
        ? kept.$2
        : await store.pages.loadDocument(page.id);
    if (document == null) return null;
    _kept[page.id] = (page.revision, document);
    if (_kept.length > _most) _kept.remove(_kept.keys.first);
    return document;
  }
}

final _pagesReadProvider = Provider.autoDispose<_PagesRead>(
  (ref) => _PagesRead(),
);

/// The strip drawn; or null where the words are none the page shows as text: on
/// a printout, in a picture.
final _stripProvider = FutureProvider.autoDispose.family<ui.Image?, _Strip>((
  ref,
  strip,
) async {
  final pages = ref.watch(_pagesReadProvider);
  final store = await ref.watch(storeProvider.future);
  final page = await store.pages.findPage(strip.pageId);
  if (page == null || !ref.mounted) return null;
  final found = SearchTerms.parse(strip.words);
  return ref.read(pagePicturesProvider).inTurn(() => ref.mounted, () async {
    final document = await pages.of(store, page);
    if (document == null) return null;
    final region = await _regionOf(document, page.title, found, strip);
    if (region == null) return null;
    final sheets = document.canvas.sheetsShown;
    return partOfPage(
      store,
      page,
      document,
      region: region,
      width: strip.width,
      sheet: sheets?.sheetAt(region.centerY),
      found: found.isEmpty ? null : found,
    );
  });
}, retry: (_, _) => null);

/// How much of the page is in a strip from its top to its foot, in page units,
/// at least: a line of text, with little of those above and beneath it.
const double _tall = 29;

/// What of the page to cut out: round the first of the words in its text, down
/// the page; or its title, if they are in that, or there are none.
Future<Aabb?> _regionOf(
  PageDocument document,
  String title,
  SearchTerms found,
  _Strip strip,
) async {
  final width = strip.width / strip.scale;
  final height = strip.height / strip.scale;
  Aabb cut(Aabb line, Aabb words) {
    final tall = math.max(_tall, line.height + 7);
    final wide = width * tall / height;
    // From where the line begins; or, the words too far on for that, from a
    // little before them.
    var left = line.left - _before;
    if (words.right > left + wide * 0.9) left = words.left - wide * 0.3;
    final top = line.centerY - tall / 2;
    return Aabb(left, top, left + wide, top + tall);
  }

  if (!found.isEmpty) {
    final boxes = document.elements.whereType<TextElement>().toList()
      ..sort((a, b) => a.frame.y.compareTo(b.frame.y));
    for (final box in boxes) {
      if (!box.blocks.any(
        (block) => TextBoxEditor.matchesIn(block, found).isNotEmpty,
      )) {
        continue;
      }
      final place = await findWords(
        box,
        found,
        typeface: document.canvas.typeface,
      );
      if (place != null) return cut(place.line, place.words);
    }
    if (found.matchesIn(title).isEmpty) return null;
  }
  const frame = PageTitle.frame;
  final line = Aabb.fromLTWH(
    frame.x + PageTitle.inset,
    frame.y,
    frame.width,
    PageTitle.titleSize * 1.3,
  );
  return cut(line, line.copyWithWidth(1));
}

/// How far before the line the strip begins, in page units.
const double _before = 16;

extension on Aabb {
  Aabb copyWithWidth(double width) => Aabb(left, top, left + width, bottom);
}

/// The strip of [pageId] round [words], filling what room it is given: until it
/// is drawn, what it was cut round before, or paper.
class PageStrip extends ConsumerStatefulWidget {
  const PageStrip({
    required this.pageId,
    required this.words,
    this.snippet = '',
    super.key,
  });

  final String pageId;

  /// What is searched for, or nothing for the page's title.
  final String words;

  /// The words as the search found them, for where the page has them in no
  /// text of its own.
  final String snippet;

  @override
  ConsumerState<PageStrip> createState() => _PageStripState();
}

class _PageStripState extends ConsumerState<PageStrip> {
  ui.Image? _last;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.devicePixelRatioOf(context);
      final size = constraints.biggest;
      final strip = ref.watch(
        _stripProvider((
          pageId: widget.pageId,
          words: widget.words,
          width: math.max(1, (size.width * scale).round()),
          height: math.max(1, (size.height * scale).round()),
          scale: scale,
        )),
      );
      final none = strip.hasError || (strip.hasValue && strip.value == null);
      _last = none ? null : strip.value ?? _last;
      return ClipRRect(
        borderRadius: Corners.tab,
        child: ColoredBox(
          color: PaperPalette.paper,
          child: SizedBox.expand(
            child: switch (_last) {
              final image? => RawImage(
                image: image,
                fit: BoxFit.cover,
                alignment: Alignment.centerLeft,
              ),
              null when none => _said(),
              null => null,
            },
          ),
        ),
      );
    },
  );

  Widget _said() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text.rich(
        highlightedSnippet(
          widget.snippet.replaceAll('\n', ' '),
          style: const TextStyle(color: RichTextStyles.ink, fontSize: 17),
          found: const TextStyle(backgroundColor: PaperPalette.match),
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}
