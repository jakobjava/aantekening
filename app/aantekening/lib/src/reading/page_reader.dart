/// A page as a phone shows it (ADR 65): laid out as it is on the computer,
/// moved about with a finger, and nothing on it ever changed.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_math/aantekening_math.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../editor/element_views.dart';
import '../editor/media_views.dart';
import '../editor/page_title.dart';
import '../editor/pdf_text.dart';
import '../editor/text/block_widgets.dart';
import '../editor/text/text_box_editor.dart';
import '../editor/text/text_styles.dart';
import '../files/attached_files.dart';
import '../files/notes_location.dart';
import '../links/note_links.dart';
import '../look/controls.dart';
import '../look/motion.dart';
import '../look/tones.dart';
import '../preferences.dart';
import '../providers.dart';
import '../search/search_session.dart';
import '../shell/library_menu.dart';
import '../timeline/timeline.dart';
import 'page_outline.dart';
import 'words_dialog.dart';

/// Page [pageId], to be read.
class PageReader extends ConsumerStatefulWidget {
  const PageReader({
    required this.pageId,
    this.onScrolled,
    this.onTappedPaper,
    this.underFoot = 0,
    super.key,
  });

  final String pageId;

  /// Told as the page is scrolled: true for on down it, false for back up.
  final ValueChanged<bool>? onScrolled;

  /// A tap on nothing that does anything.
  final VoidCallback? onTappedPaper;

  /// How much of the foot of the view lies under what floats over it.
  final double underFoot;

  /// How much of the page's width is shown at most when it opens, in page
  /// units: what is wider is scrolled to.
  static const double widest = 800;

  /// The room left round what is on the page.
  static const double margin = 16;

  /// How far in a page, and a thing on it, are fitted at most.
  static const double _largestPage = 1.5;
  static const double _largestThing = 3;

  @override
  ConsumerState<PageReader> createState() => PageReaderState();
}

class PageReaderState extends ConsumerState<PageReader> {
  /// The preference the places are kept under: by page, the left and top of
  /// the view and how many units across it is — so a page is found again on
  /// a screen of any width.
  static const String _placesKey = 'reading.places';

  /// How many pages' places are kept, the last read.
  static const int _placesKept = 300;

  /// How far a scroll goes, in screen pixels, before it is told of.
  static const double _told = 24;

  final CanvasController _controller = CanvasController();
  final Map<String, GlobalKey<TextBoxEditorState>> _boxes =
      <String, GlobalKey<TextBoxEditorState>>{};
  final Map<String, (Object, Widget)> _built = <String, (Object, Widget)>{};

  Preferences? _preferences;
  Timer? _keeping;
  late final AppLifecycleListener _lifecycle;

  bool _ready = false;
  bool _gone = false;
  Object? _error;
  int _loads = 0;

  /// How wide the view was when the page was last fitted to it.
  double _width = 0;
  double _titleHeight = PageTitle.frame.height;

  /// Words a followed link points at, marked.
  ({String elementId, WordsMark words})? _marked;

  /// Where the last scroll told of was.
  double _scrolledFrom = 0;

  /// The view as it was last moved to, and whether fingers are zooming it.
  CanvasViewport _seen = const CanvasViewport();
  bool _zooming = false;

  PageDocument get document => _controller.document;

  @visibleForTesting
  CanvasController get controller => _controller;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onPause: _keepPlace);
    _controller
      ..obscured = EdgeInsets.only(bottom: widget.underFoot)
      ..addListener(_moved);
    unawaited(_load());
  }

  @override
  void didUpdateWidget(PageReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.underFoot != widget.underFoot) {
      _controller.obscured = EdgeInsets.only(bottom: widget.underFoot);
    }
    if (oldWidget.pageId != widget.pageId) {
      _keepPlace(oldWidget.pageId);
      _ready = false;
      _gone = false;
      _marked = null;
      _zooming = false;
      _titleHeight = PageTitle.frame.height;
      _boxes.clear();
      _built.clear();
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _keepPlace();
    _keeping?.cancel();
    _lifecycle.dispose();
    _controller.dispose();
    super.dispose();
  }

  // ── The page ──────────────────────────────────────────────────────────

  /// Reads the page; [again], because it changed elsewhere, and the view
  /// stays where it is.
  Future<void> _load({bool again = false}) async {
    final load = ++_loads;
    final pageId = widget.pageId;
    try {
      _preferences = await ref.read(preferencesProvider.future);
      final store = await ref.read(storeProvider.future);
      final page = await store.pages.findPage(pageId);
      final stored = await store.pages.loadDocument(pageId);
      if (!mounted || load != _loads) return;
      if (page == null || page.isDeleted) {
        setState(() => _gone = true);
        return;
      }
      final view = _controller.viewport;
      _controller.loadDocument(_asShown(stored, pageId));
      _controller.confinedTo = _reach();
      if (again && _ready) {
        _controller.viewport = view;
      } else {
        _place();
      }
      setState(() {
        _ready = true;
        _gone = false;
        _error = null;
      });
      // Its boxes are laid out by the next frame, and shown where a link or
      // a search points.
      if (!again) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _point());
      }
    } on Object catch (error) {
      if (mounted && load == _loads) setState(() => _error = error);
    }
  }

  /// [stored] as the editor would show it, though nothing of that is saved:
  /// no empty boxes, formulas as LaTeX, everything on the page.
  static PageDocument _asShown(PageDocument? stored, String pageId) {
    final page = stored ?? PageDocument.empty(id: pageId);
    return MathStorage.withLatexFormulas(
      page.withElementsRemoved(<String>{
        for (final element in page.elements)
          if (element is TextElement && TextBoxEditor.isEmpty(element.blocks))
            element.id,
      }),
    ).withContentOnPage();
  }

  Frame get _titleFrame => PageTitle.frame.copyWith(height: _titleHeight);

  /// What there is of the page to see: what is on it, and its title.
  Aabb _reach() {
    final all = _titleFrame.bounds
        .union(_controller.contentBounds)
        .inflate(PageReader.margin);
    return Aabb(
      math.max(0, all.left),
      math.max(0, all.top),
      all.right,
      all.bottom,
    );
  }

  /// How many units the page is across, sheets with a little desk.
  double get _across => switch (_controller.fold) {
    final fold? => fold.width + PageReader.margin,
    null => _controller.confinedTo?.width ?? PageReader.widest,
  };

  /// The zoom a page opens at: as wide as the screen, a very wide one not
  /// all of it.
  double get _fit => _zoomFor(
    _controller.fold == null ? math.min(_across, PageReader.widest) : _across,
  ).clamp(CanvasViewport.minZoom, PageReader._largestPage);

  /// The zoom that shows all of the page's width.
  double get _least =>
      math.min(_fit, math.max(CanvasViewport.minZoom, _zoomFor(_across)));

  double _zoomFor(double across) => _width <= 0 ? 1 : _width / across;

  // ── Where it is read ──────────────────────────────────────────────────

  /// Shows the page where it was read last, or from its top.
  void _place() {
    if (_width <= 0) return;
    final kept = switch (_preferences?[_placesKey]) {
      final Map<String, Object?> places => places[widget.pageId],
      _ => null,
    };
    final start = _controller.confinedTo;
    _controller.viewport = switch (kept) {
      [final num left, final num top, final num across] when across > 0 =>
        _controller.viewport.copyWith(
          zoom: _zoomFor(across.toDouble())
              .clamp(_least, CanvasViewport.maxZoom),
          origin: Offset(left.toDouble(), top.toDouble()),
        ),
      _ => _controller.viewport.copyWith(
        zoom: _fit,
        origin: Offset(start?.left ?? 0, 0),
      ),
    };
    _scrolledFrom = _controller.viewport.origin.dy;
  }

  /// The view is [width] wide: the phone was turned, say. The same part of
  /// the page is shown, larger or smaller.
  void _fitTo(double width) {
    final before = _width;
    if (!mounted || width == before) return;
    _width = width;
    if (!_ready) return;
    if (before <= 0) {
      _place();
      return;
    }
    final view = _controller.viewport;
    _controller.viewport = view.copyWith(
      zoom: (view.zoom * width / before).clamp(_least, CanvasViewport.maxZoom),
      origin: view.origin,
    );
  }

  void _moved() {
    final before = _seen;
    final view = _seen = _controller.viewport;
    if (!_ready) return;
    _keeping?.cancel();
    _keeping = Timer(const Duration(seconds: 2), _keepPlace);
    // Stretched past its top or its end, and springing back, the page is
    // scrolled no further than to there.
    final range = _controller.originRange(view.zoom);
    final at = view.origin.dy.clamp(range.min.dy, range.max.dy);
    // Zoomed about the fingers it moves too, but is not scrolled.
    if (_zooming || view.zoom != before.zoom) {
      _scrolledFrom = at;
      return;
    }
    final gone = (at - _scrolledFrom) * view.zoom;
    if (gone.abs() >= _told) {
      _scrolledFrom = at;
      widget.onScrolled?.call(gone > 0);
    } else if (view.origin.dy < before.origin.dy &&
        (range.min.dy - view.origin.dy) * view.zoom >= _told) {
      // Pulled down at its top: back up it as far as can be, and all there
      // is to scroll on a page shorter than the screen.
      widget.onScrolled?.call(false);
    }
  }

  void _keepPlace([String? pageId]) {
    _keeping?.cancel();
    final preferences = _preferences;
    if (!_ready || preferences == null || _width <= 0) return;
    final id = pageId ?? widget.pageId;
    final view = _controller.viewport;
    final places = <String, Object?>{
      if (preferences[_placesKey] case final Map<String, Object?> kept) ...kept,
    }..remove(id);
    while (places.length >= _placesKept) {
      places.remove(places.keys.first);
    }
    places[id] = <double>[view.origin.dx, view.origin.dy, _width / view.zoom];
    unawaited(preferences.set(_placesKey, places));
  }

  /// Goes to what [entry] of the page's contents names: its box first, then
  /// the very paragraph once the box is laid out.
  void goTo(OutlineEntry entry) {
    _toTop(entry.bounds);
    final block = entry.block;
    if (block == null) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        final element = _controller.elementById(entry.elementId);
        final at = _boxes[entry.elementId]?.currentState?.paragraphRect(block);
        if (element != null && at != null) _toTop(_onPage(element, at));
      })
      ..scheduleFrame();
  }

  /// Scrolls [bounds] to the top of the view, and across to its left edge
  /// if that is out of view.
  void _toTop(Aabb bounds) {
    final view = _controller.viewport;
    final at = view.inView(bounds);
    final across = _width / view.zoom;
    final room = PageReader.margin / view.zoom;
    final seen =
        at.left >= view.origin.dx && at.left < view.origin.dx + across * 0.8;
    _controller.viewport = view.copyWith(
      origin: Offset(seen ? view.origin.dx : at.left - room, at.top - room),
    );
  }

  /// [local], in [element]'s own units, as it lies on the page.
  static Aabb _onPage(NoteElement element, Rect local) {
    final toPage = element.frame.localToPage;
    var bounds = Aabb.empty;
    for (final corner in <Offset>[
      local.topLeft,
      local.topRight,
      local.bottomLeft,
      local.bottomRight,
    ]) {
      final at = toPage.apply(corner.dx, corner.dy);
      bounds = bounds.union(Aabb(at.x, at.y, at.x, at.y));
    }
    return bounds;
  }

  /// Shows the place a followed link points at, or the first words a search
  /// found.
  void _point() {
    if (!mounted || !_ready) return;
    final link = ref.read(revealRequestProvider);
    if (link != null && link.id == widget.pageId) {
      ref.read(revealRequestProvider.notifier).done();
      final id = link.elementId;
      final element = id == null ? null : _controller.elementById(id);
      if (element == null) return;
      final block = link.block;
      final words = link.words;
      setState(
        () => _marked = block == null || words == null
            ? null
            : (
                elementId: element.id,
                words: (block: block, from: words.from, to: words.to),
              ),
      );
      goTo(
        OutlineEntry(
          elementId: element.id,
          bounds: element.bounds,
          block: block,
        ),
      );
      return;
    }
    final first = _firstMatch(ref.read(searchHighlightProvider));
    if (first != null) _controller.reveal(first.bounds);
  }

  /// The first text box, reading down the page, with words of [terms].
  TextElement? _firstMatch(SearchTerms? terms) {
    if (terms == null) return null;
    TextElement? first;
    for (final box in _controller.document.elements.whereType<TextElement>()) {
      if (first != null && box.bounds.top >= first.bounds.top) continue;
      if (box.blocks.any(
        (block) => TextBoxEditor.matchesIn(block, terms).isNotEmpty,
      )) {
        first = box;
      }
    }
    return first;
  }

  // ── Fingers ───────────────────────────────────────────────────────────

  /// What lies at [page], what is on top first: handwriting is passed over
  /// for what it is written on.
  NoteElement? _thingAt(Offset page) {
    for (final element in _controller.document.sortedByZ.toList().reversed) {
      if (element is! InkElement &&
          element.frame.containsPoint(page.dx, page.dy)) {
        return element;
      }
    }
    return null;
  }

  Future<void> _tapped(Offset page, Offset global) async {
    final thing = _thingAt(page);
    if (thing is TextElement) {
      final target = _boxes[thing.id]?.currentState?.targetAt(global);
      if (target?.link case final link?) return _follow(link);
      if (target?.file case final file?) return _openFile(file);
    }
    if (thing is PdfElement) {
      final link = _wordsOn(thing)?.linkAt(_onPdf(thing, page));
      if (link?.url case final url?) return _follow('$url');
      if (link?.page case final number?) {
        final target = _controller.document.elements
            .whereType<PdfElement>()
            .where(
              (each) =>
                  each.assetId == thing.assetId && each.pageIndex == number,
            )
            .firstOrNull;
        if (target != null) return _toTop(target.bounds);
      }
    }
    widget.onTappedPaper?.call();
  }

  Future<void> _follow(String link) async {
    final opened = await ref.read(noteLinksProvider).open(link);
    if (!opened && mounted) context.say('The link leads nowhere here.');
  }

  Future<void> _openFile(BlockEmbed file) async {
    final store = await ref.read(storeProvider.future);
    final opened = await openAttachedFile(store, file);
    if (!mounted) return;
    switch (opened) {
      case OpenedFile.opened:
        break;
      case OpenedFile.runsCode:
        context.say('The file would run as a program, so it is not opened.');
      case OpenedFile.failed:
        context.say('The file could not be opened.');
    }
  }

  /// Fits what is at [page] to the screen's width; if it is, the page; and
  /// if that is all the same, shows twice as much detail.
  void _doubleTapped(Offset page) {
    final view = _controller.viewport;
    bool near(double zoom) => (view.zoom / zoom - 1).abs() < 0.04;
    final thing = _thingAt(page);
    final bounds = thing == null ? null : view.inView(thing.bounds);
    final fitted = bounds == null
        ? _fit
        : _zoomFor(bounds.width + PageReader.margin)
              .clamp(_least, PageReader._largestThing);
    final double zoom;
    double? left;
    if (bounds != null && !near(fitted)) {
      zoom = fitted;
      left = bounds.left - PageReader.margin / 2;
    } else if (!near(_fit)) {
      zoom = _fit;
    } else {
      zoom = _fit * 2;
    }
    // What was tapped stays under the finger, up and down.
    final at = view.inView(Aabb(page.dx, page.dy, page.dx, page.dy));
    final finger = (Offset(at.left, at.top) - view.origin) * view.zoom;
    _controller.viewport = view.copyWith(
      zoom: zoom,
      origin: Offset(
        left ?? at.left - finger.dx / zoom,
        at.top - finger.dy / zoom,
      ),
    );
  }

  Future<void> _held(Offset page) async {
    final thing = _thingAt(page);
    final String words;
    if (thing is TextElement) {
      words = wordsOf(thing.blocks);
    } else if (thing is PdfElement) {
      words = await _readWords(thing);
      if (!mounted) return;
    } else {
      return;
    }
    if (words.isEmpty) {
      context.say('There are no words here to copy.');
      return;
    }
    await showWords(context, words);
  }

  Future<String> _readWords(PdfElement pdf) async {
    try {
      final document = await ref.read(pdfDocumentProvider(pdf.assetId).future);
      if (document == null) return '';
      final words = await PdfWordsCache.readPage(document, pdf.pageIndex);
      return words?.text.trim() ?? '';
    } on Object {
      return '';
    }
  }

  PdfPageWords? _wordsOn(PdfElement pdf) => PdfWordsCache.shared.of(
    pdf.assetId,
    pdf.pageIndex,
    open: () => ref.read(pdfDocumentProvider(pdf.assetId).future),
  );

  static Offset _onPdf(PdfElement pdf, Offset page) {
    final local = pdf.frame.pageToLocal(page.dx, page.dy);
    return Offset(local.x / pdf.frame.width, local.y / pdf.frame.height);
  }

  // ── Drawing it ────────────────────────────────────────────────────────

  Widget _element(NoteElement element, SearchTerms? terms, String? first) {
    final mark = _marked?.elementId == element.id ? _marked!.words : null;
    final made = (element, terms, element.id == first, mark);
    if (_built[element.id] case (final Object before, final Widget widget)
        when before == made) {
      return widget;
    }
    final Widget shown;
    if (element is TextElement) {
      shown = ZoomSnapshot(
        enabled: !element.blocks.any(
          (block) =>
              block.runs.any((run) => run.marks.color == NoteColors.inverse),
        ),
        child: TextBoxEditor(
          key: _boxes[element.id] ??= GlobalKey<TextBoxEditorState>(),
          element: element,
          isEditing: false,
          interactive: false,
          highlight: terms,
          mark: mark,
          onMatchPlaced: element.id == first
              ? (local) => _controller.reveal(_onPage(element, local))
              : null,
          onSizeChanged: (size) => _sized(element.id, size),
        ),
      );
    } else {
      // Its links are read now, to be there when they are tapped.
      if (element is PdfElement) _wordsOn(element);
      shown = CanvasElementView(element: element);
    }
    // The canvas takes every press.
    final widget = IgnorePointer(child: shown);
    _built[element.id] = (made, widget);
    return widget;
  }

  /// A box is as tall as its text is laid out here: one an agent wrote, say,
  /// was only guessed at.
  void _sized(String id, Size size) {
    final element = _controller.elementById(id);
    if (element is! TextElement) return;
    _controller
      ..replaceElement(
        element.copyWith(
          frame: element.frame.resizedFromTopLeft(
            element.autoWidth ? size.width : element.frame.width,
            size.height,
          ),
        ),
        recordUndo: false,
        markDirty: false,
      )
      ..confinedTo = _reach();
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen<AsyncValue<FolderChanges>>(folderChangesProvider, (_, next) {
        final changes = next.value;
        if (changes == null) return;
        if (changes.library || changes.pages.contains(widget.pageId)) {
          unawaited(_load(again: true));
        }
      })
      ..listen<NoteLink?>(revealRequestProvider, (_, next) {
        if (next != null && _ready) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _point());
        }
      });
    final terms = ref.watch(searchHighlightProvider);
    if (_gone) return const EmptyMessage('This page is no longer there.');
    if (_error case final error?) {
      return EmptyMessage('This page could not be opened.', detail: '$error');
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth != _width) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _fitTo(constraints.maxWidth),
          );
        }
        if (!_ready) return const Loading();
        final first = _firstMatch(terms)?.id;
        return InfiniteCanvas(
          controller: _controller,
          deskColor: context.tones.desk,
          reading: CanvasReading(
            onTap: (page, global) => unawaited(_tapped(page, global)),
            onDoubleTap: _doubleTapped,
            onLongPress: (page) => unawaited(_held(page)),
            onZooming: (zooming) => _zooming = zooming,
            minZoom: _least,
          ),
          elementBuilder: (context, element) => _element(element, terms, first),
          header: CanvasHeader(
            frame: _titleFrame,
            child: _ReadTitle(
              pageId: widget.pageId,
              onHeight: (height) {
                final tall = math.max(PageTitle.frame.height, height);
                if (tall == _titleHeight || !mounted) return;
                setState(() => _titleHeight = tall);
                _controller.confinedTo = _reach();
              },
            ),
          ),
        );
      },
    );
  }
}

/// The page's title with its date and tags beneath, where and as the
/// computer shows them, but only to be read.
class _ReadTitle extends ConsumerWidget {
  const _ReadTitle({required this.pageId, required this.onHeight});

  final String pageId;
  final ValueChanged<double> onHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(pageProvider(pageId)).value;
    if (page == null) return const SizedBox.shrink();
    final tags = ref.watch(pageTagsProvider(pageId)).value ?? const <String>[];
    final date = DateTime.fromMillisecondsSinceEpoch(page.createdAt);
    return OverflowBox(
      alignment: Alignment.topLeft,
      minHeight: 0,
      maxHeight: double.infinity,
      child: SizeReporter(
        onSize: (size) => onHeight(size.height),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: context.tones.paperEmphasis),
                ),
              ),
              child: Text(
                pageTitleOrPlaceholder(page.title),
                style: RichTextStyles.paperType.copyWith(
                  fontSize: PageTitle.titleSize,
                  fontWeight: FontWeight.w300,
                  color: RichTextStyles.ink,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              <String>[
                MaterialLocalizations.of(context).formatFullDate(date),
                ...tags,
              ].join('  ·  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RichTextStyles.paperType.copyWith(
                fontSize: 12.5,
                color: RichTextStyles.inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
