/// Mutable editing state for one open page.
library;

import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'canvas_viewport.dart';
import 'infinite_canvas.dart' show InfiniteCanvas;
import 'lasso.dart';
import 'selection_handles.dart';
import 'spatial_index.dart';
import 'tools.dart';

/// Holds the page being edited, the viewport onto it, and the current
/// selection and tool.
///
/// The document itself stays immutable: every edit swaps in a new
/// [PageDocument]. That makes undo a matter of keeping references rather than
/// replaying inverse operations, and lets the renderer decide what to repaint
/// by comparing identity instead of diffing contents.
///
/// The page has a top-left corner, which the view never scrolls past and
/// content is kept within: see [PageDocument.shiftOntoPage].
class CanvasController extends ChangeNotifier {
  CanvasController({PageDocument? document})
    : _document = document ?? PageDocument.empty() {
    _reindex();
  }

  /// How many edits can be undone before the oldest is dropped.
  static const int undoLimit = 200;

  /// How close, in page units, a pointer must come to an element to hit it.
  static const double hitSlop = 4;

  PageDocument _document;
  final ValueNotifier<CanvasViewport> _view = ValueNotifier<CanvasViewport>(
    const CanvasViewport(),
  );
  final _Signal _contents = _Signal();
  final _Signal _wetInk = _Signal();

  /// The size of the view the canvas was last laid out in.
  ///
  /// Set by the canvas during layout, which is why assigning it does not
  /// notify: it describes the window, not the page, and nothing needs to
  /// rebuild because it changed. Sheets kept in the middle of the view are
  /// moved to the middle of a new size by [settleView].
  Size viewSize = Size.zero;

  /// The sheets the page is shown as, or null for one paper.
  SheetFold? _fold;
  CanvasTool _tool = CanvasTool.select;
  PenSettings _pen = PenSettings.defaultPen;
  PenSettings _highlighter = PenSettings.defaultHighlighter;

  /// The host's placeholders, such as the empty text box behind a caret:
  /// on the page for now, but nothing it holds yet. They are no part of
  /// what the page spans, and undo and redo never bring one back.
  Set<String> Function() placeholders = _noPlaceholders;

  static Set<String> _noPlaceholders() => const <String>{};

  /// Whether presses, and selections dragged across the page, pass over
  /// the element [id] to what lies beneath it, as though it were not there:
  /// most of the host's [placeholders].
  bool Function(String id) passesOver = _takesPresses;

  static bool _takesPresses(String id) => false;

  /// Whether the element [id] shows something at a page point — a text box
  /// its text there, not the paper about it — as the canvas showing the
  /// page has it laid out; null where all of its frame counts.
  bool? Function(String id, Offset page)? showsAt;

  final SpatialIndex _index = SpatialIndex();
  final Map<String, NoteElement> _byId = <String, NoteElement>{};
  final Set<String> _selection = <String>{};

  final List<PageDocument> _undoStack = <PageDocument>[];
  final List<PageDocument> _redoStack = <PageDocument>[];

  /// Samples of the stroke currently being drawn, as `[x, y, pressure, tilt]`.
  final List<double> _wetPoints = <double>[];

  /// The shape the stroke in progress became, or is being dragged out as,
  /// while the pointer drawing it is down.
  _ShapeDraft? _draft;

  /// How far, in screen pixels, the line being drawn trails the pointer,
  /// to steady a shaking hand: none at 0.
  ///
  /// The line is pulled along behind the pointer as if on a string that
  /// long, so a tremor shorter than the string moves nothing, and the
  /// line takes the way the hand meant. Where the pen lifts, or holds
  /// still to make a shape, it catches up.
  double inkSmoothing = 0;

  /// Where the line being drawn has got to, trailing the pointer, and the
  /// last sample the pointer gave.
  Offset _lineEnd = Offset.zero;
  ({Offset page, double pressure, double tilt})? _pointer;

  ShapeKind _shapeKind = ShapeKind.rectangle;

  /// The ink element new strokes are appended to.
  ///
  /// Consecutive strokes join one element instead of each becoming their own,
  /// so a page of handwriting stays a handful of elements. Without this, a
  /// densely written page would carry thousands, and every culling query and
  /// save would pay for them.
  String? _activeInkElementId;

  /// When the last stroke was committed; a pause longer than [inkJoinPause]
  /// starts a new ink element.
  DateTime _lastStrokeEnd = DateTime.fromMillisecondsSinceEpoch(0);

  bool _drawing = false;
  bool _dirty = false;

  /// How close, in page units, a new stroke must be to the ink written just
  /// before it to join the same element. Handwriting a paragraph stays one
  /// element; writing somewhere else on the page starts another, which can
  /// then be selected and moved on its own.
  static const double inkJoinDistance = 48;

  /// How long a pause between strokes still counts as the same writing.
  static const Duration inkJoinPause = Duration(seconds: 8);

  // ------------------------------------------------------------------- state

  PageDocument get document => _document;

  CanvasViewport get viewport => _view.value;

  /// The view, by itself. Listeners are told of every change to the view,
  /// scrolling among them, and of nothing else.
  ValueListenable<CanvasViewport> get view => _view;

  /// Told of every change but those to the view and to the stroke in
  /// progress: what the page holds, what is selected, the tools. What shows
  /// the page rebuilds for these, and follows the view without rebuilding.
  Listenable get contents => _contents;

  /// Told of each sample added to the stroke in progress, and of its start
  /// and end.
  Listenable get wetInk => _wetInk;

  CanvasTool get tool => _tool;

  /// The settings of whichever inking tool is active — the highlighter's
  /// while it is selected, the pen's otherwise.
  PenSettings get pen => _tool == CanvasTool.highlighter ? _highlighter : _pen;

  /// The pen's settings, whether or not it is the active tool.
  PenSettings get penSettings => _pen;

  /// The highlighter's settings, whether or not it is the active tool.
  PenSettings get highlighterSettings => _highlighter;

  /// Identifiers of the selected elements.
  Set<String> get selection => Set<String>.unmodifiable(_selection);

  /// Whether there are unsaved edits.
  bool get isDirty => _dirty;

  /// The stroke in progress as it would be kept now: as it is being drawn,
  /// or as the shape it became.
  List<InkStroke> get wetStrokes {
    final settings = pen;
    final draft = _draft;
    if (draft != null) {
      return draft.shape.strokes(
        tool: settings.tool,
        color: settings.strokeColor,
        width: settings.width,
        line: settings.strokeLine,
        fill: settings.shapeFill,
      );
    }
    if (_wetPoints.length < InkStroke.stride) return const <InkStroke>[];
    return <InkStroke>[
      InkStroke(
        tool: settings.tool,
        color: settings.strokeColor,
        width: settings.width,
        points: Float32List.fromList(_wetPoints),
        line: settings.strokeLine,
      ),
    ];
  }

  /// Whether the stroke in progress is a shape now, reshaped as the
  /// pointer moves rather than drawn on.
  bool get isShaping => _draft != null;

  /// The shape the shape tool drags out.
  ShapeKind get shapeKind => _shapeKind;

  bool get canUndo => _undoStack.isNotEmpty;

  bool get canRedo => _redoStack.isNotEmpty;

  /// Replaces the open page, discarding history and selection, and shows it
  /// from its top-left corner at the zoom in use.
  void loadDocument(PageDocument document) {
    _document = document;
    _fold = _foldOf(document);
    // From the top: of one paper, its corner; of sheets, the desk above
    // the first — out from under whatever floats over the view.
    final zoom = viewport.zoom;
    _view.value = _within(
      CanvasViewport(origin: originRange(zoom).min, zoom: zoom, fold: _fold),
    );
    _undoStack.clear();
    _redoStack.clear();
    _selection.clear();
    _wetPoints.clear();
    _draft = null;
    _wetInk.signal();
    _activeInkElementId = null;
    _drawing = false;
    _dirty = false;
    _reindex();
    _changed();
  }

  /// Marks the page as persisted, if [saved] — what was written — is still
  /// what it holds: a change made while it was being written is not.
  void markSaved(PageDocument saved) {
    if (!_dirty || !identical(saved, _document)) return;
    _dirty = false;
    // Nothing that shows the page changes with it: it is not built again.
    notifyListeners();
  }

  /// Shows [document] in place of the page: the same page, as it was just
  /// changed in [other], another view of it. Undo and redo here go where
  /// they go there. The view stays where it is, and what is picked stays
  /// picked while it is still there. The change is [other]'s to save, so it
  /// leaves nothing unsaved here.
  void follow(CanvasController other, PageDocument document) {
    _undoStack
      ..clear()
      ..addAll(other._undoStack);
    _redoStack
      ..clear()
      ..addAll(other._redoStack);
    _activeInkElementId = null;
    _dirty = false;
    if (!identical(document, _document)) {
      _document = document;
      _reindex();
      _selection.removeWhere((id) => !_byId.containsKey(id));
    }
    _changed();
  }

  /// Tells what listens that the page, the selection or the tools changed.
  void _changed() {
    _contents.signal();
    notifyListeners();
  }

  /// Tells what listens that the selection changed, if it is no longer
  /// [before]: what shows the page is built again only for a change.
  void _selectionChanged(Set<String> before) {
    if (setEquals(before, _selection)) {
      notifyListeners();
    } else {
      _changed();
    }
  }

  @override
  void dispose() {
    _view.dispose();
    _contents.dispose();
    _wetInk.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- viewport

  /// Moves the view, stopping it at the page's edges ([originRange]).
  set viewport(CanvasViewport value) => _show(_within(value));

  /// Moves the view to [value], seen through the page's own fold, whatever
  /// [value] was made with.
  void _show(CanvasViewport value) {
    final shown = value.withFold(_fold);
    if (viewport == shown) return;
    _view.value = shown;
    notifyListeners();
  }

  /// The sheets the page is shown as, or null for one paper.
  SheetFold? get fold => _fold;

  /// How much of the view, in screen pixels from each of its edges, lies
  /// under what floats over it — a status line of glass: the view goes
  /// that much further, so the page's edges come out from under it.
  EdgeInsets get obscured => _obscured;
  EdgeInsets _obscured = EdgeInsets.zero;

  set obscured(EdgeInsets value) {
    if (value == _obscured) return;
    final range = originRange(viewport.zoom);
    final atStart = viewport.origin == range.min;
    _obscured = value;
    // A view at the page's start stays at its start: out from under it.
    if (atStart) {
      _show(viewport.copyWith(origin: originRange(viewport.zoom).min));
    } else {
      settleView();
    }
  }

  /// The part of the page the view keeps to, for a page only read
  /// (ADR 65): past it there is nothing to see, and no room is left to go
  /// on writing. Null for a page worked on, which runs on without end; a
  /// page shown as sheets keeps to its sheets either way.
  Aabb? get confinedTo => _confinedTo;
  Aabb? _confinedTo;

  set confinedTo(Aabb? value) {
    if (value == _confinedTo) return;
    _confinedTo = value;
    settleView();
  }

  /// How much desk, in screen pixels, the view shows about sheets at their
  /// edges.
  static const double deskMargin = 24;

  /// How much desk, in screen pixels, the view shows below the last sheet:
  /// room for what is put there to add another
  /// ([InfiniteCanvas.afterSheets]).
  static const double deskFoot = 72;

  /// Where the view's origin may lie at [zoom], for the view's size.
  ///
  /// One paper is seen from its top-left corner on, as far as half a view
  /// past what is on it — room to go on writing, which grows as it is
  /// written in — and never less than a view shows of it at 100%, nor than
  /// its width ([CanvasSettings.paperWidth]).
  /// Sheets are seen with a little desk about them, and no further: across,
  /// in the middle while they are narrower than the view; down, from above
  /// the first to below the last, and in the middle while they are shorter.
  /// Either goes as much further as is [obscured].
  ({Offset min, Offset max}) originRange(double zoom) {
    final fold = _fold;
    final hidden = _obscured / zoom;
    if (_confinedTo case final only? when fold == null && !only.isEmpty) {
      final shown = viewSize / zoom;
      // In the middle while it is narrower than the view; from its top
      // while it is shorter.
      final spare = (shown.width - only.width) / 2;
      final left = spare > 0 ? only.left - spare : only.left;
      final top = only.top - hidden.top;
      return (
        min: Offset(left, top),
        max: Offset(
          math.max(left, only.right - shown.width),
          math.max(top, only.bottom + hidden.bottom - shown.height),
        ),
      );
    }
    if (fold == null) {
      final content = contentBounds;
      double last(double contentEnd, double shown, double home, double after) =>
          math.max(contentEnd + shown / 2, home) + after - shown;
      final shown = viewSize / zoom;
      final min = Offset(-hidden.left, -hidden.top);
      return (
        min: min,
        max: Offset(
          math.max(
            min.dx,
            last(
              content.isEmpty ? 0 : content.right,
              shown.width,
              math.max(viewSize.width, _document.canvas.paperWidth ?? 0),
              hidden.right,
            ),
          ),
          math.max(
            min.dy,
            last(
              content.isEmpty ? 0 : content.bottom,
              shown.height,
              viewSize.height,
              hidden.bottom,
            ),
          ),
        ),
      );
    }
    final margin = deskMargin / zoom;
    (double, double) along(
      double extent,
      double shown, {
      required double before,
      required double after,
    }) {
      final free = extent + before + after - shown;
      if (free <= 0) {
        final middle = (extent + after - before - shown) / 2;
        return (middle, middle);
      }
      return (-before, extent + after - shown);
    }

    final (left, right) = along(
      fold.width,
      viewSize.width / zoom,
      before: margin + hidden.left,
      after: margin + hidden.right,
    );
    final (top, bottom) = along(
      fold.extent,
      viewSize.height / zoom,
      before: margin + hidden.top,
      after: deskFoot / zoom + hidden.bottom,
    );
    return (min: Offset(left, top), max: Offset(right, bottom));
  }

  /// [value] moved just far enough to lie within [originRange].
  ///
  /// A view of one paper already further on than that — what was there has
  /// been taken away — is left where it is: it only goes no further.
  CanvasViewport _within(CanvasViewport value) {
    final range = originRange(value.zoom);
    final origin = value.origin;
    final now = viewport.origin;
    final far = _fold == null && _confinedTo == null
        ? Offset(math.max(range.max.dx, now.dx), math.max(range.max.dy, now.dy))
        : range.max;
    final within = Offset(
      origin.dx.clamp(range.min.dx, far.dx),
      origin.dy.clamp(range.min.dy, far.dy),
    );
    return within == origin ? value : value.copyWith(origin: within);
  }

  /// Brings the view within the page's edges once more: after the view
  /// changed size, which moves where sheets lie in the middle of it.
  void settleView() => viewport = viewport;

  /// The page-space point at the centre of the view.
  Offset get viewCenter =>
      viewport.toPage(Offset(viewSize.width / 2, viewSize.height / 2));

  /// Pans by a screen-space delta.
  void panBy(Offset delta) => viewport = viewport.panBy(delta);

  /// Zooms by [factor] about a screen point.
  void zoomBy(double factor, Offset screenFocus) =>
      viewport = viewport.zoomAround(viewport.zoom * factor, screenFocus);

  /// Zooms by [factor] about the centre of the view, for keyboard and toolbar
  /// zooming where there is no pointer to anchor on.
  void zoomAtCenter(double factor) =>
      zoomBy(factor, Offset(viewSize.width / 2, viewSize.height / 2));

  /// Frames the whole page within the view: on sheets, the whole of the
  /// sheet in the middle of it.
  void zoomToFit() {
    final fold = _fold;
    final bounds = fold == null
        ? contentBounds
        : _document.canvas.sheets!.bandOf(currentSheet);
    viewport = bounds.isEmpty
        ? CanvasViewport(fold: fold)
        : viewport.fit(
            bounds,
            viewSize,
            padding: fold == null ? 48 : deskMargin,
          );
  }

  /// Resets to 100% zoom around the centre of the view.
  void resetZoom() {
    viewport = viewport
        .zoomAround(1, Offset.zero)
        .centeredOn(viewCenter, viewSize);
  }

  /// Scrolls just far enough to show [bounds] with [margin] screen pixels
  /// around it, or, if it does not fit, to show its top-left part.
  void reveal(Aabb bounds, {double margin = 48}) {
    // In the view's space, where sheets have gaps between them: what of it
    // is not under what floats over it.
    final view = viewport;
    final hidden = _obscured / view.zoom;
    final visible = Aabb(
      view.origin.dx + hidden.left,
      view.origin.dy + hidden.top,
      view.origin.dx + viewSize.width / view.zoom - hidden.right,
      view.origin.dy + viewSize.height / view.zoom - hidden.bottom,
    );
    bounds = view.inView(bounds);
    final pad = viewport.toPageDistance(margin);
    double along(double start, double end, double viewStart, double viewEnd) {
      if (start - pad >= viewStart && end + pad <= viewEnd) return viewStart;
      final length = viewEnd - viewStart;
      // The far edge in view if the whole of it fits, else its start.
      return end - start + 2 * pad <= length && start - pad >= viewStart
          ? end + pad - length
          : start - pad;
    }

    // Where what is not obscured starts, and so where the view does.
    viewport = view.copyWith(
      origin: Offset(
        along(bounds.left, bounds.right, visible.left, visible.right) -
            hidden.left,
        along(bounds.top, bounds.bottom, visible.top, visible.bottom) -
            hidden.top,
      ),
    );
  }

  // ------------------------------------------------------------------ sheets

  /// The sheets of [document], if it is shown as sheets.
  static SheetFold? _foldOf(PageDocument document) =>
      switch (document.canvas.sheetsShown) {
        final sheets? => SheetFold.of(sheets),
        null => null,
      };

  /// The sheet in the middle of the view, of a page shown as sheets; 0 on
  /// one paper.
  int get currentSheet {
    final fold = _fold;
    if (fold == null) return 0;
    return fold.sheetNear(
      viewport.origin.dy + viewSize.height / 2 / viewport.zoom,
    );
  }

  /// Shows the page as [layout]: as one paper, or cut into sheets — as
  /// wide as its widest writing, and as many as hold all of it.
  ///
  /// Nothing on the page moves: shown as it was again, it is as it was.
  /// The point in the middle of the view stays there, and sheets wider
  /// than the view are shown whole across it.
  void setLayout(NoteLayout layout) {
    final canvas = _document.canvas;
    if (canvas.layout == layout) return;
    final middle = Offset(viewSize.width / 2, viewSize.height / 2);
    final kept = viewport.toPage(middle);
    final sheets = layout == NoteLayout.pages
        ? (canvas.sheets ?? Sheets()).fittedTo(contentBounds)
        : canvas.sheets;
    // A way of seeing the page, not a change to it: no undo step.
    _apply(
      _document.copyWith(
        revision: _document.revision + 1,
        canvas: canvas.copyWith(layout: layout, sheets: sheets),
      ),
      recordUndo: false,
    );
    var zoom = viewport.zoom;
    final fold = _fold;
    if (fold != null && viewSize.width > 2 * deskMargin) {
      zoom = math.min(zoom, (viewSize.width - 2 * deskMargin) / fold.width);
    }
    final shown = CanvasViewport(zoom: zoom, fold: fold);
    viewport = shown.copyWith(origin: shown.toView(kept) - middle / zoom);
  }

  /// Sets the page in [typeface]: all its text that names none of its own.
  /// A change to the page, which can be undone — its lines may break
  /// elsewhere, and handwriting beside them does not follow.
  void setTypeface(String typeface) {
    final canvas = _document.canvas;
    if (canvas.typeface == typeface) return;
    _apply(
      _document.copyWith(
        revision: _document.revision + 1,
        canvas: canvas.copyWith(typeface: typeface),
      ),
    );
  }

  /// Adds a sheet printed with [template] before the one at [index] — after
  /// the last for [index] equal to how many there are — turned as
  /// [orientation], or as the sheet before it is; moving what lies on the
  /// sheets from there on down by one.
  void insertSheet(
    int index,
    SheetTemplate template, {
    SheetOrientation? orientation,
  }) => insertSheets(
    index,
    <SheetTemplate>[template],
    orientations: <SheetOrientation>[?orientation],
  );

  /// Adds a sheet for each of [templates] before the one at [index], each
  /// turned as [orientations] has it, or as the sheet before them is;
  /// moving what lies on the sheets from there on down by as many, and puts
  /// [onThem] on the page, placed where it is to lie on the new sheets: all
  /// one change, undone as one.
  void insertSheets(
    int index,
    List<SheetTemplate> templates, {
    List<SheetOrientation> orientations = const <SheetOrientation>[],
    List<NoteElement> onThem = const <NoteElement>[],
  }) {
    final sheets = _document.canvas.sheetsShown;
    if (sheets == null || templates.isEmpty) return;
    final at = index.clamp(0, sheets.count);
    var next = _remapSheets(
      (sheet) => sheet < at ? sheet : sheet + templates.length,
      sheets.inserting(at, templates, orientations),
    );
    for (final element in onThem) {
      next = next.withElementAdded(element);
    }
    _apply(next);
  }

  /// Takes away the sheet at [index], and what lies on it, moving what lies
  /// on the sheets after it up by one. The only sheet is kept.
  void removeSheet(int index) {
    final sheets = _document.canvas.sheetsShown;
    if (sheets == null || sheets.count < 2) return;
    if (index < 0 || index >= sheets.count) return;
    _apply(
      _remapSheets(
        (sheet) => sheet < index
            ? sheet
            : sheet == index
            ? null
            : sheet - 1,
        sheets.without(index),
      ),
    );
  }

  /// Moves the sheet at [from], with what lies on it, to be the sheet at
  /// [to], the sheets between moving up or down by one to make room.
  void moveSheet(int from, int to) {
    final sheets = _document.canvas.sheetsShown;
    if (sheets == null) return;
    final last = sheets.count - 1;
    if (from < 0 || from > last || from == to) return;
    final target = to.clamp(0, last);
    final order = <int>[for (var i = 0; i <= last; i++) i]
      ..removeAt(from)
      ..insert(target, from);
    final placeOf = <int, int>{
      for (final (place, sheet) in order.indexed) sheet: place,
    };
    _apply(
      _remapSheets((sheet) => placeOf[sheet] ?? sheet, sheets.reordered(order)),
    );
  }

  /// Prints [template] on the sheet at [sheet], or on every sheet if null.
  void setSheetTemplate(SheetTemplate template, {int? sheet}) {
    final sheets = _document.canvas.sheetsShown;
    if (sheets == null) return;
    final next = sheets.copyWith(
      templates: <SheetTemplate>[
        for (var i = 0; i < sheets.count; i++)
          sheet == null || i == sheet ? template : sheets.templates[i],
      ],
    );
    if (next == sheets) return;
    _apply(
      _document.copyWith(
        revision: _document.revision + 1,
        canvas: _document.canvas.copyWith(sheets: next),
      ),
    );
  }

  /// The page with what lies on each sheet moved to the sheet [placeOf]
  /// says — or taken away, where it says none — and shown on [sheets].
  ///
  /// What lies on a sheet is what has its middle there: each stroke of
  /// handwriting by itself, so the strokes of one run of ink written over
  /// two sheets go each with its own. It keeps its place from the top of
  /// its sheet.
  PageDocument _remapSheets(int? Function(int sheet) placeOf, Sheets sheets) {
    final was = _document.canvas.sheetsShown ?? sheets;
    final now = DateTime.now().millisecondsSinceEpoch;
    // How far down what lies on [bounds] moves, or null if it goes.
    double? moveOf(Aabb bounds) {
      final sheet = was.sheetAt(bounds.centerY);
      final place = placeOf(sheet);
      return place == null ? null : sheets.topOf(place) - was.topOf(sheet);
    }

    final elements = <NoteElement>[];
    for (final element in _document.elements) {
      if (element is InkElement) {
        var changed = false;
        final strokes = <InkStroke>[];
        for (final stroke in element.strokes) {
          final move = moveOf(stroke.bounds);
          if (move != 0) changed = true;
          if (move == null) continue;
          strokes.add(
            move == 0
                ? stroke
                : stroke.transformed(Affine2D.translation(0, move)),
          );
        }
        if (!changed) {
          elements.add(element);
        } else if (strokes.isNotEmpty) {
          elements.add(element.withStrokes(strokes, updatedAt: now));
        }
        continue;
      }
      final move = moveOf(element.bounds);
      if (move == null) continue;
      elements.add(
        move == 0
            ? element
            : element.withFrame(element.frame.translate(0, move)),
      );
    }
    return _document.copyWith(
      revision: _document.revision + 1,
      canvas: _document.canvas.copyWith(sheets: sheets),
      elements: elements,
    );
  }

  // ------------------------------------------------------------------- tools

  void setTool(CanvasTool value) {
    if (_tool == value) return;
    _tool = value;
    // Switching tools ends the current run of ink, so the next stroke starts a
    // fresh element rather than joining strokes made with a different pen.
    _activeInkElementId = null;
    if (!value.selects) _selection.clear();
    _changed();
  }

  /// Chooses the shape the shape tool drags out.
  void setShapeKind(ShapeKind value) {
    if (_shapeKind == value) return;
    _shapeKind = value;
    _changed();
  }

  /// Changes the pen's settings, or the highlighter's when [value] is a
  /// highlighter.
  void setPen(PenSettings value) {
    if (value.tool == InkTool.highlighter) {
      if (_highlighter == value) return;
      _highlighter = value;
    } else {
      if (_pen == value) return;
      _pen = value;
    }
    _activeInkElementId = null;
    _changed();
  }

  // --------------------------------------------------------------- selection

  /// The elements intersecting [region] of the page, in paint order.
  List<NoteElement> elementsIn(Aabb region) {
    final ids = _index.query(region);
    final elements = <NoteElement>[for (final id in ids) ?_byId[id]];
    elements.sort((a, b) => a.z.compareTo(b.z));
    return elements;
  }

  /// What the page's content spans, worked out once for each version of it:
  /// all but the [placeholders], such as the empty box behind a caret.
  Aabb get contentBounds => _contentBounds ??= NoteElement.boundsOf(
    _withoutPlaceholders(_document).elements,
  );
  Aabb? _contentBounds;

  /// The topmost unlocked element at a page-space point, not one presses
  /// pass over ([passesOver]).
  ///
  /// Turned elements are tested against their turned shape, and ink only near
  /// its strokes: a page of handwriting has a large bounding box that is
  /// mostly empty paper, and should not swallow clicks meant for what lies
  /// beneath it. A text box pressed on its paper, beside or below its text,
  /// passes the press to the text of a box beneath it, where there is text
  /// there before anything else ([showsAt]); the canvas's widgets are
  /// pressed alike.
  NoteElement? hitTest(Offset page) {
    final probe = Aabb(
      page.dx - hitSlop,
      page.dy - hitSlop,
      page.dx + hitSlop,
      page.dy + hitSlop,
    );
    final hits = <NoteElement>[];
    for (final id in _index.query(probe)) {
      final element = _byId[id];
      if (element == null || element.locked || passesOver(id)) continue;
      final hit = element is InkElement
          ? element.hitsStroke(page.dx, page.dy, hitSlop + 2)
          : element.frame.containsPoint(page.dx, page.dy, slop: hitSlop);
      if (hit) hits.add(element);
    }
    // Topmost first; of two at one height — which an element added never
    // is, but one read from elsewhere can be — the one the index found
    // later, as it is kept in order by a stable sort.
    final ranked = hits.reversed.toList();
    mergeSort(ranked, compare: (a, b) => b.z.compareTo(a.z));
    NoteElement? paper;
    for (final element in ranked) {
      final shows = element is InkElement
          ? null
          : showsAt?.call(element.id, page);
      if (shows == null) return paper ?? element;
      if (shows) return element;
      paper ??= element;
    }
    return paper;
  }

  /// Whether a press at [page], on [hit], lands on several things picked
  /// together, and so is for all of them: on one of them, or on the paper
  /// between them inside the box about them.
  bool pressesGroup(Offset page, NoteElement? hit) {
    if (_selection.length < 2) return false;
    if (hit != null) return _selection.contains(hit.id);
    return SelectionFrame.around(selectedElements)?.contains(page) ?? false;
  }

  /// The topmost part of the background at a page-space point: what a
  /// right-click there can take out of the background again.
  NoteElement? backgroundAt(Offset page) {
    NoteElement? best;
    for (final id in _index.query(Aabb(page.dx, page.dy, page.dx, page.dy))) {
      final element = _byId[id];
      if (element == null ||
          !element.locked ||
          !element.frame.containsPoint(page.dx, page.dy)) {
        continue;
      }
      if (best == null || element.z >= best.z) best = element;
    }
    return best;
  }

  /// Makes the element [id] part of the page's background, beneath the rest
  /// of it, or takes it out of the background again.
  ///
  /// A background is drawn beneath all ink and cannot be picked, so it is
  /// let go of from the selection. With [recordUndo] false the change is
  /// part of the undo step before it — the picture being taken out of a text
  /// box, say.
  void setBackground(
    String id, {
    required bool background,
    bool recordUndo = true,
  }) {
    if (background) {
      setAsBackground(<String>[id], recordUndo: recordUndo);
      return;
    }
    final element = _byId[id];
    if (element == null || !element.locked) return;
    _apply(
      _document.withElementReplaced(element.withLocked(false)),
      recordUndo: recordUndo,
    );
  }

  /// Makes the elements [ids] part of the page's background, in one step:
  /// beneath the rest of it, in the order they lay over one another.
  void setAsBackground(Iterable<String> ids, {bool recordUndo = true}) {
    final going = <NoteElement>[
      for (final id in ids)
        if (_byId[id] case final element? when !element.locked) element,
    ]..sort((a, b) => a.z.compareTo(b.z));
    if (going.isEmpty) return;
    var lowest = going.first.z;
    for (final other in _document.elements) {
      if (other.z < lowest) lowest = other.z;
    }
    var document = _document;
    for (final (i, element) in going.indexed) {
      _selection.remove(element.id);
      document = document.withElementReplaced(
        element.withLocked(true).withZ(lowest - going.length + i),
      );
    }
    _apply(document, recordUndo: recordUndo);
  }

  /// Selects [id], replacing the selection unless [additive] is set.
  void select(String id, {bool additive = false}) {
    final before = Set<String>.of(_selection);
    if (!additive) _selection.clear();
    if (additive && _selection.contains(id)) {
      _selection.remove(id);
    } else {
      _selection.add(id);
    }
    _selectionChanged(before);
  }

  /// Selects everything the marquee [region] takes in.
  ///
  /// Objects are taken whole when the marquee touches them. Handwriting is
  /// taken stroke by stroke: strokes mostly inside the marquee are split off
  /// into an element of their own and selected, so one word can be picked out
  /// of a page of notes.
  void selectIn(Aabb region, {bool additive = false}) => _selectWhere(
    region,
    region.containsPoint,
    takesWhole: (_) => true,
    additive: additive,
  );

  /// Selects everything [lasso] is drawn round: objects whose middle it
  /// takes in, and handwriting stroke by stroke, as [selectIn] does.
  void selectWithin(Lasso lasso, {bool additive = false}) => _selectWhere(
    lasso.bounds,
    lasso.containsPoint,
    takesWhole: (element) =>
        lasso.containsPoint(element.bounds.centerX, element.bounds.centerY),
    additive: additive,
  );

  /// Selects what lies [inside] a region about [bounds]: of the objects
  /// touching the box, those it [takesWhole], and the strokes mostly inside.
  void _selectWhere(
    Aabb bounds,
    bool Function(double x, double y) inside, {
    required bool Function(NoteElement element) takesWhole,
    required bool additive,
  }) {
    final before = Set<String>.of(_selection);
    if (!additive) _selection.clear();
    var next = _document;
    final now = DateTime.now().millisecondsSinceEpoch;

    for (final id in _index.query(bounds)) {
      final element = _byId[id];
      if (element == null || element.locked || passesOver(id)) continue;
      if (element is! InkElement) {
        if (takesWhole(element)) _selection.add(id);
        continue;
      }
      final taken = <InkStroke>[];
      final left = <InkStroke>[];
      for (final stroke in element.strokes) {
        final takes =
            stroke.bounds.intersects(bounds) &&
            stroke.fractionInside(inside) >= 0.5;
        (takes ? taken : left).add(stroke);
      }
      if (taken.isEmpty) continue;
      if (left.isEmpty) {
        _selection.add(id);
        continue;
      }
      final split = InkElement(
        id: Ulid.generate(),
        frame: element.frame,
        createdAt: element.createdAt,
        updatedAt: now,
      ).withStrokes(taken);
      next = next
          .withElementReplaced(element.withStrokes(left, updatedAt: now))
          .withElementAdded(split);
      _selection.add(split.id);
      if (_activeInkElementId == id) _activeInkElementId = null;
    }

    if (identical(next, _document)) {
      _selectionChanged(before);
    } else {
      // Splitting changes nothing that can be seen, so it is not an undo step
      // of its own; it is kept with whatever the selection is used for next.
      _apply(next, recordUndo: false);
    }
  }

  /// Selects everything on the page.
  void selectEverything() {
    _selection
      ..clear()
      ..addAll(<String>[
        for (final element in _document.elements)
          if (!element.locked && !passesOver(element.id)) element.id,
      ]);
    _changed();
  }

  void clearSelection() {
    if (_selection.isEmpty) return;
    _selection.clear();
    _changed();
  }

  /// The element of [id] on the page, if it is there: found at once, where
  /// looking through the page takes as long as it is.
  NoteElement? elementById(String id) => _byId[id];

  /// The selected elements, in paint order.
  List<NoteElement> get selectedElements =>
      <NoteElement>[for (final id in _selection) ?_byId[id]]
        ..sort((a, b) => a.z.compareTo(b.z));

  /// The bounding box of the selection, or null when nothing is selected.
  Aabb? get selectionBounds {
    final elements = selectedElements;
    return elements.isEmpty ? null : NoteElement.boundsOf(elements);
  }

  // ----------------------------------------------------------------- editing

  /// Adds [element] on top of the page.
  ///
  /// With [markDirty] false the addition does not by itself cause a save —
  /// right for a placeholder, such as the empty text box behind a caret, that
  /// only becomes content once something is typed into it.
  void addElement(
    NoteElement element, {
    bool recordUndo = true,
    bool markDirty = true,
  }) {
    _apply(
      _document.withElementAdded(_keptOnPage(<NoteElement>[element]).single),
      recordUndo: recordUndo,
      markDirty: markDirty,
    );
  }

  /// Adds several elements as one undoable step, in order, each on top of the
  /// last — the pages of an imported PDF, say.
  void addElements(List<NoteElement> elements) {
    if (elements.isEmpty) return;
    var next = _document;
    for (final element in _keptOnPage(elements)) {
      next = next.withElementAdded(element);
    }
    _apply(next);
  }

  /// Replaces several elements at once, as one change — a group being moved,
  /// resized or turned. Moved together if need be, they stay on the page.
  void replaceElements(
    Iterable<NoteElement> elements, {
    bool recordUndo = true,
  }) {
    final replacements = <String, NoteElement>{
      for (final element in _keptOnPage(elements.toList())) element.id: element,
    };
    if (replacements.isEmpty) return;
    var changed = false;
    final updated = <NoteElement>[];
    for (final element in _document.elements) {
      final replacement = replacements[element.id];
      if (replacement != null && !identical(replacement, element)) {
        changed = true;
        updated.add(replacement);
      } else {
        updated.add(element);
      }
    }
    if (!changed) return;
    _apply(
      _document.copyWith(revision: _document.revision + 1, elements: updated),
      recordUndo: recordUndo,
    );
  }

  /// Removes the elements named in [ids]. With [markDirty] false the
  /// removal does not by itself cause a save: of what was never saved.
  void removeElements(
    Set<String> ids, {
    bool recordUndo = true,
    bool markDirty = true,
  }) {
    _selection.removeAll(ids);
    _apply(
      _document.withElementsRemoved(ids),
      recordUndo: recordUndo,
      markDirty: markDirty,
    );
  }

  /// Replaces the element of [element]'s id with it, recorded in history as
  /// its arrival: undone, it is gone. For what was a placeholder until now,
  /// kept out of history — a caret on the paper, once something is written
  /// at it. One no longer on the page is not brought back, and history is
  /// left as it was.
  void replacePlaceholder(NoteElement element) {
    if (!_byId.containsKey(element.id)) return;
    _record(_document.withElementsRemoved(<String>{element.id}));
    _apply(_document.withElementReplaced(element), recordUndo: false);
  }

  /// Replaces the selection with [ids].
  void selectAll(Iterable<String> ids) {
    _selection
      ..clear()
      ..addAll(ids.where(_byId.containsKey));
    _changed();
  }

  /// Replaces the element sharing [element]'s identifier.
  ///
  /// With [markDirty] false the change is not treated as an edit: it is kept,
  /// and saved along with the next real edit, but does not on its own cause a
  /// save. That is right for layout the view derives from the content, such
  /// as a text box growing to fit text that has not changed.
  void replaceElement(
    NoteElement element, {
    bool recordUndo = true,
    bool markDirty = true,
  }) {
    _apply(
      _document.withElementReplaced(_keptOnPage(<NoteElement>[element]).single),
      recordUndo: recordUndo,
      markDirty: markDirty,
    );
  }

  /// Deletes the selected elements.
  void deleteSelection() {
    if (_selection.isEmpty) return;
    final removed = Set<String>.of(_selection);
    _selection.clear();
    _apply(_document.withElementsRemoved(removed));
  }

  /// Moves the selection by a page-space delta, or as far as it goes before
  /// reaching the page's top or left edge.
  void translateSelection(Offset delta, {bool recordUndo = true}) {
    final bounds = selectionBounds;
    if (bounds == null) return;
    final back = PageDocument.shiftOntoPage(
      bounds.translate(delta.dx, delta.dy),
    );
    // Content already past the edge, from before pages had edges, is kept
    // from going further rather than pushed back.
    final moved = Offset(
      delta.dx + math.min(back.x, math.max(0, -delta.dx)),
      delta.dy + math.min(back.y, math.max(0, -delta.dy)),
    );
    if (moved == Offset.zero) return;
    // Moved in one pass over the page, rather than the page copied once
    // for each element moved: a step of a drag of everything on a page of
    // a thousand things copied a million.
    _apply(
      _document.copyWith(
        revision: _document.revision + 1,
        elements: <NoteElement>[
          for (final element in _document.elements)
            _selection.contains(element.id)
                ? element.withFrame(element.frame.translate(moved.dx, moved.dy))
                : element,
        ],
      ),
      recordUndo: recordUndo,
    );
  }

  /// Whether any ink is picked: handwriting or shapes, not a highlighter's
  /// alone, whose line is neither dashed nor filled.
  bool get selectionHasInk {
    for (final id in _selection) {
      final element = _byId[id];
      if (element is InkElement && !element.locked) return true;
    }
    return false;
  }

  /// The ink picked, as [restyle] makes each of its strokes: in another
  /// colour, wider, dashed, filled. A stroke [restyle] gives back as it was
  /// is left as it is, and nothing is done if every one is.
  void restyleSelection(InkStroke Function(InkStroke stroke) restyle) {
    var changed = false;
    final elements = <NoteElement>[
      for (final element in _document.elements)
        if (element is InkElement &&
            !element.locked &&
            _selection.contains(element.id))
          () {
            var any = false;
            final strokes = <InkStroke>[
              for (final stroke in element.strokes)
                () {
                  final styled = restyle(stroke);
                  if (!identical(styled, stroke)) any = true;
                  return styled;
                }(),
            ];
            if (!any) return element;
            changed = true;
            return element.withStrokes(
              strokes,
              updatedAt: DateTime.now().millisecondsSinceEpoch,
            );
          }()
        else
          element,
    ];
    if (!changed) return;
    _activeInkElementId = null;
    _apply(
      _document.copyWith(revision: _document.revision + 1, elements: elements),
    );
  }

  // ------------------------------------------------------------ ink capture

  /// Begins a stroke at a page-space point, letting go of what was picked
  /// — with a pen's button, say.
  void beginStroke(Offset page, {double pressure = 1, double tilt = 0}) {
    final before = Set<String>.of(_selection);
    _selection.clear();
    _drawing = true;
    _draft = null;
    _lineEnd = page;
    _pointer = (page: page, pressure: pressure, tilt: tilt);
    _wetPoints
      ..clear()
      ..addAll(<double>[page.dx, page.dy, _pressure(pressure), tilt]);
    _wetInk.signal();
    // Nothing is built again as the pen touches the page, unless it lets
    // go of what was picked.
    _selectionChanged(before);
  }

  /// Begins dragging out a [shapeKind] from a page-space point.
  void beginShape(Offset page) {
    final at = Vec2(page.dx, page.dy);
    final shape = InkShape.begin(_shapeKind, at);
    final before = Set<String>.of(_selection);
    _selection.clear();
    _drawing = true;
    _wetPoints.clear();
    _draft = _ShapeDraft(shape, shape.draggedHandle, at, dragged: true);
    _wetInk.signal();
    _selectionChanged(before);
  }

  /// Makes the stroke in progress the shape it was drawn as, if it clearly
  /// is one — a highlighter's only a straight line — and returns whether
  /// it did. The shape is then held by its handle nearest the pointer,
  /// which reshapes it as it moves, until it lifts.
  ///
  /// The samples within [settled] page units of where the pen came to rest
  /// are its trembling there, and are left out of what is read.
  bool snapToShape({double settled = 0}) {
    if (!_drawing || _draft != null) return false;
    _catchUp();
    final points = <Vec2>[
      for (var i = 0; i < _wetPoints.length; i += InkStroke.stride)
        Vec2(_wetPoints[i], _wetPoints[i + 1]),
    ];
    if (points.isEmpty) return false;
    final shape = ShapeRecognizer.recognize(
      points,
      linesOnly: pen.tool == InkTool.highlighter,
      settled: settled,
    );
    if (shape == null) return false;
    final pointer = points.last;
    final handles = shape.handles;
    var nearest = 0;
    for (var i = 1; i < handles.length; i++) {
      if (handles[i].distanceTo(pointer) <
          handles[nearest].distanceTo(pointer)) {
        nearest = i;
      }
    }
    _draft = _ShapeDraft(shape, nearest, pointer);
    _wetInk.signal();
    notifyListeners();
    return true;
  }

  /// Adds a sample to the stroke in progress, trailing the pointer by
  /// [inkSmoothing], or, once it is a shape, reshapes it: [constrain] keeps
  /// a box square and a line on steps of 15°.
  void extendStroke(
    Offset page, {
    double pressure = 1,
    double tilt = 0,
    bool constrain = false,
  }) {
    if (!_drawing) return;
    final draft = _draft;
    if (draft != null) {
      draft.reach(Vec2(page.dx, page.dy), constrain: constrain);
      _wetInk.signal();
      notifyListeners();
      return;
    }
    _pointer = (page: page, pressure: pressure, tilt: tilt);
    final string = viewport.toPageDistance(inkSmoothing);
    if (string > 0) {
      final pull = page - _lineEnd;
      final distance = pull.distance;
      if (distance <= string) return;
      _lineEnd += pull * ((distance - string) / distance);
    } else {
      _lineEnd = page;
    }
    _addSample(_lineEnd, pressure, tilt);
  }

  /// Brings the line being drawn up to the pointer, where it trails it.
  void _catchUp() {
    final pointer = _pointer;
    if (pointer == null || pointer.page == _lineEnd) return;
    _lineEnd = pointer.page;
    _addSample(pointer.page, pointer.pressure, pointer.tilt);
  }

  /// Adds a sample at [page] to the stroke in progress.
  ///
  /// Samples closer together than a fraction of a page unit are dropped: a
  /// stylus can report faster than the display refreshes, and keeping every
  /// sample would inflate the stored page without changing what is drawn.
  void _addSample(Offset page, double pressure, double tilt) {
    final length = _wetPoints.length;
    if (length >= 4) {
      final dx = page.dx - _wetPoints[length - 4];
      final dy = page.dy - _wetPoints[length - 3];
      if (dx * dx + dy * dy < _minSampleDistanceSquared) return;
    }
    _wetPoints.addAll(<double>[page.dx, page.dy, _pressure(pressure), tilt]);
    _wetInk.signal();
    notifyListeners();
  }

  /// Ends the stroke and commits it to the page.
  ///
  /// Returns the ink element the stroke was added to, or null when the stroke
  /// held too few samples to be worth keeping.
  InkElement? endStroke() {
    if (!_drawing) return null;
    final draft = _draft;
    if (draft == null) _catchUp();
    _drawing = false;
    _pointer = null;
    final strokes = draft == null ? wetStrokes : const <InkStroke>[];
    // What was drawn goes with the stroke, the samples of one that became
    // a shape too, or the overlay goes on showing them.
    _draft = null;
    _wetPoints.clear();
    _wetInk.signal();
    if (draft != null) return _endShape(draft);
    if (strokes.isEmpty) {
      _changed();
      return null;
    }
    final stroke = strokes.single;

    final clock = DateTime.now();
    final now = clock.millisecondsSinceEpoch;
    final active = _activeInkElementId;
    final existing = active == null ? null : _byId[active];
    final joins =
        existing is InkElement &&
        !existing.locked &&
        clock.difference(_lastStrokeEnd) < inkJoinPause &&
        existing.bounds.inflate(inkJoinDistance).intersects(stroke.bounds);
    _lastStrokeEnd = clock;

    if (joins) {
      final merged = existing.withStrokes(<InkStroke>[
        ...existing.strokes,
        stroke,
      ], updatedAt: now);
      _apply(_document.withElementReplaced(merged));
      return merged;
    }
    final element = _newInk(<InkStroke>[stroke], now);
    _activeInkElementId = element.id;
    return element;
  }

  /// Commits the shape [draft] holds, as an element of its own, which
  /// the writing after it does not join: it is picked and moved by itself.
  /// A shape dragged out no further than a click is put down at its usual
  /// size.
  InkElement? _endShape(_ShapeDraft draft) {
    var shape = draft.shape;
    if (draft.dragged && shape.extent < _smallestShape) {
      shape = InkShape.placed(shape.kind, draft.grip);
    }
    if (shape.extent < _smallestShape) {
      _changed();
      return null;
    }
    final settings = pen;
    _activeInkElementId = null;
    return _newInk(
      shape.strokes(
        tool: settings.tool,
        color: settings.strokeColor,
        width: settings.width,
        line: settings.strokeLine,
        fill: settings.shapeFill,
      ),
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Adds an ink element of [strokes], made at [now].
  InkElement _newInk(List<InkStroke> strokes, int now) {
    final element = InkElement(
      id: Ulid.generate(),
      frame: const Frame(x: 0, y: 0, width: 0, height: 0),
      createdAt: now,
      updatedAt: now,
    ).withStrokes(strokes);
    _apply(_document.withElementAdded(element));
    return element;
  }

  /// Discards the stroke in progress.
  void cancelStroke() {
    if (!_drawing && _wetPoints.isEmpty && _draft == null) return;
    _drawing = false;
    _pointer = null;
    _wetPoints.clear();
    _draft = null;
    _wetInk.signal();
    _changed();
  }

  /// Erases whole strokes within [radius] of a page-space point.
  ///
  /// Strokes are removed entire rather than split, which is what makes erasing
  /// predictable: a light touch never leaves invisible fragments behind.
  /// With [recordUndo] false it joins the undo step before it, as the rest
  /// of one swipe of the eraser does its first.
  bool eraseAt(Offset page, {double radius = 8, bool recordUndo = true}) {
    final probe = Aabb(
      page.dx - radius,
      page.dy - radius,
      page.dx + radius,
      page.dy + radius,
    );

    var next = _document;
    var changed = false;
    final emptied = <String>{};

    for (final id in _index.query(probe)) {
      final element = _byId[id];
      if (element is! InkElement || element.locked) continue;

      final kept = <InkStroke>[
        for (final stroke in element.strokes)
          if (!stroke.hitTest(page.dx, page.dy, radius)) stroke,
      ];
      if (kept.length == element.strokes.length) continue;

      changed = true;
      if (kept.isEmpty) {
        emptied.add(element.id);
      } else {
        next = next.withElementReplaced(element.withStrokes(kept));
      }
    }

    if (!changed) return false;
    if (emptied.isNotEmpty) {
      next = next.withElementsRemoved(emptied);
      if (emptied.contains(_activeInkElementId)) _activeInkElementId = null;
    }
    _apply(next, recordUndo: recordUndo);
    return true;
  }

  // -------------------------------------------------------------- undo/redo

  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_withoutPlaceholders(_document));
    _document = _shownAsNow(_undoStack.removeLast());
    _afterHistoryChange();
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_withoutPlaceholders(_document));
    _document = _shownAsNow(_redoStack.removeLast());
    _afterHistoryChange();
  }

  /// [document], from the history, shown as the page is now: as one paper
  /// or as sheets is how the page is seen, which undo leaves as it is.
  PageDocument _shownAsNow(PageDocument document) {
    final now = _document.canvas;
    final canvas = document.canvas;
    if (canvas.layout == now.layout) return document;
    return _withSheetsHolding(
      document.copyWith(
        canvas: canvas.copyWith(
          layout: now.layout,
          sheets: canvas.sheets ?? now.sheets,
        ),
      ),
    );
  }

  /// [document] with as many sheets as hold all of it, if it is shown as
  /// sheets: what is put below the last adds sheets enough to lie on.
  static PageDocument _withSheetsHolding(PageDocument document) {
    final sheets = document.canvas.sheetsShown;
    if (sheets == null) return document;
    final holding = sheets.holding(document.contentBounds);
    if (identical(holding, sheets)) return document;
    return document.copyWith(canvas: document.canvas.copyWith(sheets: holding));
  }

  void _afterHistoryChange() {
    // What is done after it is a step of its own, held or not.
    if (_held != null) _held = _Held.nothingYet;
    _activeInkElementId = null;
    _dirty = true;
    _reindex();
    _selection.removeWhere((id) => !_byId.containsKey(id));
    _changed();
  }

  // ----------------------------------------------------------------- helpers

  /// [elements] moved together, if need be, to lie on the page.
  static List<NoteElement> _keptOnPage(List<NoteElement> elements) {
    if (elements.isEmpty) return elements;
    final shift = PageDocument.shiftOntoPage(NoteElement.boundsOf(elements));
    if (shift.x == 0 && shift.y == 0) return elements;
    return <NoteElement>[
      for (final element in elements)
        element.withFrame(element.frame.translate(shift.x, shift.y)),
    ];
  }

  /// Minimum squared distance between kept samples, in page units.
  static const double _minSampleDistanceSquared = 0.5 * 0.5;

  /// How far across, in page units, a shape has to reach to be kept.
  static const double _smallestShape = 4;

  double _pressure(double reported) =>
      pen.pressureSensitive ? reported.clamp(0.0, 1.0) : 1.0;

  /// Makes [next] — this page changed as a whole, such as an agent's
  /// change to it switched off — the page, undone as any edit is.
  void applyDocument(PageDocument next) => _apply(next);

  /// Commits [next] as the current document.
  void _apply(
    PageDocument next, {
    bool recordUndo = true,
    bool markDirty = true,
  }) {
    if (identical(next, _document)) return;

    if (recordUndo) _record(_document);
    _document = _withSheetsHolding(next);
    if (markDirty) _dirty = true;
    _reindex();
    _selection.removeWhere((id) => !_byId.containsKey(id));
    _changed();
  }

  /// [document] as history keeps it: without the [placeholders], which
  /// were never anything on the page.
  PageDocument _withoutPlaceholders(PageDocument document) =>
      document.withElementsRemoved(placeholders());

  /// Keeps what is done from now until [letGoUndo] as one step of undo: what a
  /// slider changes on its way is one thing done.
  void holdUndo() => _held = _Held.nothingYet;

  /// Keeps each thing done as a step of undo again.
  void letGoUndo() => _held = null;
  _Held? _held;

  /// Keeps [before] as what undo goes back to.
  void _record(PageDocument before) {
    if (_held == _Held.something) return;
    if (_held != null) _held = _Held.something;
    _undoStack.add(_withoutPlaceholders(before));
    if (_undoStack.length > undoLimit) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  /// Brings the lookups up to date with the document: only the elements
  /// changed, added or removed, so a keystroke in one box of a page full
  /// of handwriting does not index all of it again.
  void _reindex() {
    _contentBounds = null;
    final fold = _foldOf(_document);
    if (fold != _fold) {
      _fold = fold;
      _view.value = _within(viewport.withFold(fold));
    }
    final gone = _byId.keys.toSet();
    for (final element in _document.elements) {
      final id = element.id;
      gone.remove(id);
      if (identical(_byId[id], element)) continue;
      _byId[id] = element;
      _index.insert(id, element.bounds);
    }
    for (final id in gone) {
      _byId.remove(id);
      _index.remove(id);
    }
  }
}

/// Whether anything has been done since undo was held.
enum _Held { nothingYet, something }

/// A shape being drawn: as it was when the pointer took hold of it, by
/// which handle, and where the pointer was then.
class _ShapeDraft {
  _ShapeDraft(this.held, this.handle, this.grip, {this.dragged = false})
    : shape = held;

  final InkShape held;
  final int handle;
  final Vec2 grip;

  /// Whether it is being dragged out with the shape tool, rather than a
  /// stroke that became it.
  final bool dragged;

  /// The shape as it is now.
  InkShape shape;

  /// Moves the handle held as far as the pointer, now at [pointer], has
  /// moved since it took hold: measured from there, so nothing drifts.
  void reach(Vec2 pointer, {required bool constrain}) {
    shape = held.withHandle(
      handle,
      held.handles[handle] + (pointer - grip),
      constrain: constrain,
    );
  }
}

/// A change with nothing to say but that it happened.
class _Signal extends ChangeNotifier {
  void signal() => notifyListeners();
}
