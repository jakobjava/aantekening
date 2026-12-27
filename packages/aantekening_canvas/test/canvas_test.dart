import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_canvas/src/page_space.dart';
import 'package:aantekening_canvas/src/spatial_index.dart';
import 'package:aantekening_canvas/src/stroke_geometry.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

TextElement _text(String id, {double x = 0, double y = 0, double size = 100}) =>
    TextElement(
      id: id,
      frame: Frame(x: x, y: y, width: size, height: size),
      createdAt: 0,
      updatedAt: 0,
    );

void main() {
  group('CanvasViewport', () {
    test('round-trips between page and screen space', () {
      const viewport = CanvasViewport(origin: Offset(100, 50), zoom: 2);
      const page = Offset(180, 90);

      expect(viewport.toScreen(page), const Offset(160, 80));
      expect(viewport.toPage(viewport.toScreen(page)), page);
    });

    test('zooming keeps the point under the cursor fixed', () {
      const viewport = CanvasViewport(origin: Offset(10, 20));
      const focus = Offset(300, 200);
      final pageFocus = viewport.toPage(focus);

      final zoomed = viewport.zoomAround(3.5, focus);

      expect(zoomed.zoom, 3.5);
      expect(zoomed.toScreen(pageFocus).dx, closeTo(focus.dx, 1e-9));
      expect(zoomed.toScreen(pageFocus).dy, closeTo(focus.dy, 1e-9));
    });

    test('clamps zoom to the supported range', () {
      const viewport = CanvasViewport();
      expect(
        viewport.zoomAround(1000, Offset.zero).zoom,
        CanvasViewport.maxZoom,
      );
      expect(
        viewport.zoomAround(0.0001, Offset.zero).zoom,
        CanvasViewport.minZoom,
      );
    });

    test('visible bounds shrink as zoom increases', () {
      const size = Size(800, 600);
      final wide = const CanvasViewport().visibleBounds(size);
      final close = const CanvasViewport(zoom: 4).visibleBounds(size);

      expect(wide.width, 800);
      expect(close.width, 200);
    });

    test('fit frames the content inside the view', () {
      const bounds = Aabb(0, 0, 1000, 500);
      const size = Size(800, 600);

      final fitted = const CanvasViewport().fit(bounds, size);
      final visible = fitted.visibleBounds(size);

      expect(visible.containsBox(bounds), isTrue);
    });

    test('panning moves by a screen delta scaled to page units', () {
      const viewport = CanvasViewport(zoom: 2);
      expect(viewport.panBy(const Offset(100, 0)).origin.dx, -50);
    });
  });

  group('SpatialIndex', () {
    test('returns only elements that actually intersect', () {
      final index = SpatialIndex(cellSize: 100)
        ..insert('a', const Aabb(0, 0, 50, 50))
        ..insert('b', const Aabb(500, 500, 550, 550));

      expect(index.query(const Aabb(-10, -10, 10, 10)), <String>{'a'});
      expect(index.query(const Aabb(480, 480, 600, 600)), <String>{'b'});
      expect(index.query(const Aabb(200, 200, 300, 300)), isEmpty);
    });

    test('finds elements spanning many cells', () {
      final index = SpatialIndex(cellSize: 64)
        ..insert('wide', const Aabb(0, 0, 1000, 10));

      expect(index.query(const Aabb(900, 0, 950, 5)), <String>{'wide'});
      expect(index.cellCount, greaterThan(1));
    });

    test('re-inserting updates the stored bounds', () {
      final index = SpatialIndex(cellSize: 100)
        ..insert('a', const Aabb(0, 0, 10, 10))
        ..insert('a', const Aabb(900, 900, 910, 910));

      expect(index.query(const Aabb(0, 0, 50, 50)), isEmpty);
      expect(index.query(const Aabb(890, 890, 950, 950)), <String>{'a'});
      expect(index.length, 1);
    });

    test('removal clears empty buckets', () {
      final index = SpatialIndex(cellSize: 100)
        ..insert('a', const Aabb(0, 0, 10, 10))
        ..remove('a');

      expect(index.length, 0);
      expect(index.cellCount, 0);
    });

    test('takes an element of any size at once, even one not a number', () {
      final watch = Stopwatch()..start();
      final index = SpatialIndex(cellSize: 100)
        ..insert('vast', const Aabb(-1e300, -1e300, 1e300, 1e300))
        ..insert('broken', const Aabb(double.nan, 0, 10, 10))
        ..insert('endless', const Aabb(0, 0, double.infinity, 10))
        ..insert('small', const Aabb(0, 0, 10, 10));

      expect(index.query(const Aabb(0, 0, 50, 50)), <String>{
        'vast',
        'small',
        'endless',
      });
      expect(index.query(const Aabb(-1e12, -1e12, 1e12, 1e12)), <String>{
        'vast',
        'small',
        'endless',
      });
      index
        ..remove('vast')
        ..remove('broken');
      expect(index.query(const Aabb(0, 0, 50, 50)), <String>{
        'small',
        'endless',
      });
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });

    test('handles negative coordinates', () {
      final index = SpatialIndex(cellSize: 100)
        ..insert('a', const Aabb(-500, -500, -450, -450));

      expect(index.query(const Aabb(-520, -520, -400, -400)), <String>{'a'});
      expect(index.query(const Aabb(0, 0, 100, 100)), isEmpty);
    });
  });

  group('CanvasController ink capture', () {
    test('commits a stroke into a new ink element', () {
      final controller = CanvasController();

      controller
        ..beginStroke(Offset.zero)
        ..extendStroke(const Offset(10, 10))
        ..extendStroke(const Offset(20, 0));
      final element = controller.endStroke();

      expect(element, isNotNull);
      expect(element!.strokes.single.pointCount, 3);
      expect(controller.document.elements, hasLength(1));
      expect(controller.isDirty, isTrue);
    });

    test('stays unsaved after a change made while it was saved', () {
      final controller = CanvasController();
      controller
        ..beginStroke(Offset.zero)
        ..extendStroke(const Offset(10, 10))
        ..endStroke();
      final saving = controller.document;

      controller
        ..beginStroke(const Offset(0, 400))
        ..extendStroke(const Offset(10, 410))
        ..endStroke()
        ..markSaved(saving);
      expect(controller.isDirty, isTrue);

      controller.markSaved(controller.document);
      expect(controller.isDirty, isFalse);
    });

    test('tells what shows the page only of what changes it: not of a '
        'save, a pen put down with nothing picked, or a pick made again', () {
      final controller = CanvasController()..addElement(_text('box'));
      var told = 0;
      var toldAtAll = 0;
      controller
        ..contents.addListener(() => told++)
        ..addListener(() => toldAtAll++);

      controller.markSaved(controller.document);
      expect(controller.isDirty, isFalse);
      expect((told, toldAtAll), (0, 1), reason: 'saved');

      controller.select('box');
      expect(told, 1);
      controller.select('box');
      controller.selectIn(const Aabb(0, 0, 50, 50));
      controller.selectIn(const Aabb(500, 500, 600, 600), additive: true);
      expect(told, 1, reason: 'picked as it was');

      controller.beginStroke(const Offset(300, 300));
      expect(told, 2, reason: 'what was picked is let go of');
      controller.cancelStroke();
      told = 0;
      controller.beginStroke(const Offset(300, 300));
      controller.beginShape(const Offset(300, 300));
      expect(told, 0, reason: 'nothing was picked');
      controller.cancelStroke();
    });

    test('appends consecutive strokes to the same element', () {
      final controller = CanvasController();

      for (var i = 0; i < 3; i++) {
        controller
          ..beginStroke(Offset(i * 50, 0))
          ..extendStroke(Offset(i * 50 + 10, 10))
          ..endStroke();
      }

      // One element with three strokes, not three elements: a page of
      // handwriting must not become thousands of elements.
      expect(controller.document.elements, hasLength(1));
      expect(
        (controller.document.elements.single as InkElement).strokes,
        hasLength(3),
      );
    });

    test('starts a new element after the pen changes', () {
      final controller = CanvasController()
        ..setTool(CanvasTool.pen)
        ..beginStroke(Offset.zero)
        ..extendStroke(const Offset(10, 10))
        ..endStroke()
        ..setPen(PenSettings.defaultPen.copyWith(color: 0xFFDC2626))
        ..beginStroke(const Offset(12, 0))
        ..extendStroke(const Offset(20, 10))
        ..endStroke();

      expect(controller.document.elements, hasLength(2));
    });

    test('writing somewhere else on the page starts a new element', () {
      final controller = CanvasController()
        ..setTool(CanvasTool.pen)
        ..beginStroke(Offset.zero)
        ..extendStroke(const Offset(10, 10))
        ..endStroke()
        ..beginStroke(const Offset(400, 400))
        ..extendStroke(const Offset(410, 410))
        ..endStroke();

      expect(controller.document.elements, hasLength(2));
    });

    test('the highlighter keeps its own settings and translucency', () {
      final controller = CanvasController()
        ..setTool(CanvasTool.highlighter)
        ..beginStroke(Offset.zero)
        ..extendStroke(const Offset(40, 0))
        ..endStroke();

      final stroke =
          (controller.document.elements.single as InkElement).strokes.single;
      expect(stroke.tool, InkTool.highlighter);
      expect(stroke.color >>> 24, PenSettings.highlighterAlpha);
      expect(controller.penSettings, PenSettings.defaultPen);
    });

    test('keeps a tap as a dot', () {
      // Dotting an "i" or placing a decimal point is one sample, and must not
      // be thrown away as noise.
      final controller = CanvasController()..beginStroke(Offset.zero);

      expect(controller.endStroke(), isNotNull);
      expect(controller.document.elements, hasLength(1));
    });

    test('ignores an end with no stroke in progress', () {
      expect(CanvasController().endStroke(), isNull);
    });

    test('drops samples that barely moved', () {
      final controller = CanvasController()..beginStroke(Offset.zero);
      for (var i = 0; i < 50; i++) {
        controller.extendStroke(const Offset(0.01, 0.01));
      }

      expect(controller.wetStrokes.single.pointCount, 1);
    });

    test('smoothed, the line trails the pointer, steady through its '
        'trembling, and catches up where it lifts', () {
      final controller = CanvasController()
        ..inkSmoothing = 8
        ..beginStroke(Offset.zero);
      for (var x = 2.0; x <= 200; x += 2) {
        controller.extendStroke(Offset(x, x % 4 == 0 ? 3 : -3));
      }
      final drawn = controller.wetStrokes.single;
      for (var i = 1; i < drawn.pointCount; i++) {
        expect(drawn.yAt(i).abs(), lessThan(1.5));
      }
      expect(drawn.xAt(drawn.pointCount - 1), lessThan(195));

      final kept = controller.endStroke()!.strokes.single;
      expect(kept.xAt(kept.pointCount - 1), 200);
    });

    test('cancelling leaves the page untouched', () {
      final controller = CanvasController()
        ..beginStroke(Offset.zero)
        ..extendStroke(const Offset(10, 10))
        ..cancelStroke();

      expect(controller.document.elements, isEmpty);
      expect(controller.wetStrokes, isEmpty);
    });
  });

  group('CanvasController shapes', () {
    /// A stroke drawn from [points], left down.
    CanvasController drawing(List<Offset> points, {CanvasTool? tool}) {
      final controller = CanvasController();
      if (tool != null) controller.setTool(tool);
      controller.beginStroke(points.first);
      for (final point in points.skip(1)) {
        controller.extendStroke(point);
      }
      return controller;
    }

    List<Offset> straight(Offset from, Offset to) => <Offset>[
      for (var i = 0; i <= 40; i++) Offset.lerp(from, to, i / 40)!,
    ];

    test('a stroke held still becomes a line, whose far end then follows '
        'the pointer', () {
      final controller = drawing(
        straight(const Offset(100, 100), const Offset(300, 101)),
      );

      expect(controller.snapToShape(), isTrue);
      expect(controller.isShaping, isTrue);
      controller.extendStroke(const Offset(300, 161));
      final ink = controller.endStroke()!;

      final stroke = ink.strokes.single;
      expect(stroke.xAt(0), closeTo(100, 0.5));
      expect(stroke.yAt(0), closeTo(100.5, 0.5));
      expect(stroke.xAt(stroke.pointCount - 1), closeTo(300, 0.5));
      expect(stroke.yAt(stroke.pointCount - 1), closeTo(160.5, 0.5));
      expect(controller.isShaping, isFalse);
      // Nothing of the stroke as it was drawn is left showing.
      expect(controller.wetStrokes, isEmpty);
    });

    test('a stroke that is no shape stays as it was written', () {
      final controller = drawing(<Offset>[
        for (var x = 0.0; x <= 300; x += 3) Offset(x, 20 * math.sin(x / 30)),
      ]);

      expect(controller.snapToShape(), isFalse);
      controller.extendStroke(const Offset(320, 40));
      expect(
        controller.endStroke()!.strokes.single.pointCount,
        greaterThan(90),
      );
    });

    test('a highlighter is only ever straightened', () {
      final square = <Offset>[
        ...straight(Offset.zero, const Offset(100, 0)),
        ...straight(const Offset(100, 0), const Offset(100, 100)),
        ...straight(const Offset(100, 100), const Offset(0, 100)),
        ...straight(const Offset(0, 100), Offset.zero),
      ];
      expect(drawing(square).snapToShape(), isTrue);
      expect(
        drawing(square, tool: CanvasTool.highlighter).snapToShape(),
        isFalse,
      );
      expect(
        drawing(
          straight(Offset.zero, const Offset(200, 0)),
          tool: CanvasTool.highlighter,
        ).snapToShape(),
        isTrue,
      );
    });

    test('a shape is picked by itself: writing after it starts anew', () {
      final controller = drawing(straight(Offset.zero, const Offset(200, 0)))
        ..snapToShape();
      final line = controller.endStroke()!;
      controller
        ..beginStroke(const Offset(10, 10))
        ..extendStroke(const Offset(20, 20));
      final writing = controller.endStroke()!;

      expect(writing.id, isNot(line.id));
      expect(controller.document.elements, hasLength(2));
    });

    test('the shape tool drags out the shape chosen, square with Shift', () {
      final controller = CanvasController()
        ..setTool(CanvasTool.shape)
        ..setShapeKind(ShapeKind.rectangle)
        ..beginShape(const Offset(10, 10))
        ..extendStroke(const Offset(110, 60));
      expect(controller.endStroke()!.bounds.width, closeTo(102, 3));

      controller
        ..beginShape(const Offset(10, 200))
        ..extendStroke(const Offset(110, 260), constrain: true);
      final square = controller.endStroke()!;
      expect(square.bounds.height, closeTo(square.bounds.width, 1e-6));
    });

    test('a click with the shape tool puts the shape down at its usual '
        'size', () {
      final controller = CanvasController()
        ..setTool(CanvasTool.shape)
        ..setShapeKind(ShapeKind.circle)
        ..beginShape(const Offset(40, 40));
      final circle = controller.endStroke()!;

      // Ink's bounds reach half the pen's width, and a unit, past it.
      final pad = PenSettings.defaultPen.width / 2 + 1;
      expect(circle.bounds.width, closeTo(InkShape.usualWidth + 2 * pad, 1));
      expect(circle.bounds.left, closeTo(40 - pad, 1));
    });

    test('draws with the pen, the inverse of what is beneath included', () {
      final controller = CanvasController()
        ..setPen(PenSettings.defaultPen.copyWith(color: NoteColors.inverse))
        ..setTool(CanvasTool.shape)
        ..beginShape(Offset.zero)
        ..extendStroke(const Offset(100, 100));
      final strokes = controller.wetStrokes;
      final ink = controller.endStroke()!;

      expect(strokes, isNotEmpty);
      for (final stroke in ink.strokes) {
        expect(stroke.color, NoteColors.inverse);
        expect(InkLayer.inverting.accepts(stroke), isTrue);
        expect(InkLayer.above.accepts(stroke), isFalse);
      }
    });
  });

  group('CanvasController erasing', () {
    CanvasController withStroke() {
      final controller = CanvasController()
        ..beginStroke(Offset.zero)
        ..extendStroke(const Offset(50, 0))
        ..extendStroke(const Offset(100, 0));
      controller.endStroke();
      return controller;
    }

    test('removes a whole stroke that is touched', () {
      final controller = withStroke();

      expect(controller.eraseAt(const Offset(50, 0), radius: 5), isTrue);
      expect(controller.document.elements, isEmpty);
    });

    test('leaves strokes it does not touch', () {
      final controller = withStroke();

      expect(controller.eraseAt(const Offset(50, 500), radius: 5), isFalse);
      expect(controller.document.elements, hasLength(1));
    });

    test('keeps the surviving strokes of a multi-stroke element', () {
      final controller = CanvasController();
      for (final y in <double>[0, 400]) {
        controller
          ..beginStroke(Offset(0, y))
          ..extendStroke(Offset(50, y))
          ..endStroke();
      }

      controller.eraseAt(const Offset(25, 0), radius: 6);

      final ink = controller.document.elements.single as InkElement;
      expect(ink.strokes, hasLength(1));
      expect(ink.strokes.single.yAt(0), 400);
    });
  });

  group('CanvasController selection and history', () {
    test('hit testing picks the topmost element', () {
      final controller = CanvasController()
        ..addElement(_text('under'))
        ..addElement(_text('over'));

      expect(controller.hitTest(const Offset(10, 10))?.id, 'over');
      expect(controller.hitTest(const Offset(-900, -900)), isNull);
    });

    test('a lasso holds what its loop goes round', () {
      // An L: the corner it leaves out is outside.
      final lasso = Lasso(Offset.zero)
          .extendedTo(const Offset(100, 0))
          .extendedTo(const Offset(100, 50))
          .extendedTo(const Offset(50, 50))
          .extendedTo(const Offset(50, 100))
          .extendedTo(const Offset(0, 100));

      expect(lasso.containsPoint(25, 75), isTrue);
      expect(lasso.containsPoint(75, 25), isTrue);
      expect(lasso.containsPoint(75, 75), isFalse);
      expect(lasso.containsPoint(150, 25), isFalse);
      expect(lasso.bounds, const Aabb(0, 0, 100, 100));
    });

    test('marquee selection takes everything it covers', () {
      final controller = CanvasController()
        ..addElement(_text('a'))
        ..addElement(_text('b', x: 400))
        ..selectIn(const Aabb(-10, -10, 200, 200));

      expect(controller.selection, <String>{'a'});
    });

    test('moving the selection shifts its frames', () {
      final controller = CanvasController()..addElement(_text('a'));
      controller
        ..select('a')
        ..translateSelection(const Offset(25, 40));

      expect(controller.document.elementById('a')!.frame.x, 25);
      expect(controller.document.elementById('a')!.frame.y, 40);
    });

    test('deleting the selection removes it and clears the selection', () {
      final controller = CanvasController()..addElement(_text('a'));
      controller
        ..select('a')
        ..deleteSelection();

      expect(controller.document.elements, isEmpty);
      expect(controller.selection, isEmpty);
    });

    test('undo and redo walk the edit history', () {
      final controller = CanvasController()
        ..addElement(_text('a'))
        ..addElement(_text('b'));

      expect(controller.canUndo, isTrue);
      controller.undo();
      expect(controller.document.elements.map((e) => e.id), <String>['a']);

      controller.undo();
      expect(controller.document.elements, isEmpty);
      expect(controller.canUndo, isFalse);

      controller.redo();
      expect(controller.document.elements.map((e) => e.id), <String>['a']);
    });

    test('a new edit clears the redo stack', () {
      final controller = CanvasController()..addElement(_text('a'));
      controller.undo();
      expect(controller.canRedo, isTrue);

      controller.addElement(_text('b'));

      expect(controller.canRedo, isFalse);
    });

    test('a drag records one undo step, not one per sample', () {
      final controller = CanvasController()..addElement(_text('a'));
      controller.select('a');

      for (var i = 0; i < 20; i++) {
        controller.translateSelection(const Offset(1, 0), recordUndo: false);
      }

      controller.undo();
      expect(
        controller.document.elements,
        isEmpty,
        reason: 'the only recorded step was adding the element',
      );
    });

    test('what is done while undo is held is one step of it', () {
      final controller = CanvasController(document: PageDocument.empty(id: 'p'))
        ..addElement(_text('a'));
      addTearDown(controller.dispose);

      controller
        ..holdUndo()
        ..addElement(_text('b'))
        ..addElement(_text('c'))
        ..letGoUndo()
        ..addElement(_text('d'))
        ..undo();
      expect(controller.document.elements, hasLength(3));
      controller.undo();
      expect(controller.document.elements.single.id, 'a');
      controller.redo();
      expect(controller.document.elements, hasLength(3));

      // Held, and nothing done: no step at all.
      controller
        ..undo()
        ..holdUndo()
        ..letGoUndo()
        ..undo();
      expect(controller.document.elements, isEmpty);
    });

    test('undo restores the selection to what still exists', () {
      final controller = CanvasController()..addElement(_text('a'));
      controller
        ..select('a')
        ..undo();

      expect(controller.selection, isEmpty);
    });

    test('a placeholder made real arrives in history then, undone whole', () {
      final controller = CanvasController()
        ..addElement(_text('b'))
        ..addElement(_text('a'), recordUndo: false, markDirty: false)
        ..replaceElement(_text('a', x: 5), recordUndo: false, markDirty: false)
        ..replacePlaceholder(_text('a', x: 10));

      expect(controller.document.elementById('a')!.frame.x, 10);
      controller.undo();
      expect(controller.document.elementById('a'), isNull);
      expect(controller.document.elementById('b'), isNotNull);
      controller.redo();
      expect(controller.document.elementById('a')!.frame.x, 10);
    });

    test('a placeholder gone from the page before it is made real leaves '
        'history as it was', () {
      final controller = CanvasController()
        ..addElement(_text('b'))
        ..undo();
      expect(controller.canRedo, isTrue);

      controller.replacePlaceholder(_text('a', x: 10));
      expect(controller.document.elementById('a'), isNull);
      expect(controller.canUndo, isFalse, reason: 'no empty step');
      expect(controller.canRedo, isTrue, reason: 'redo kept');
    });

    test('loading a document resets history and dirty state', () {
      final controller = CanvasController()..addElement(_text('a'));
      controller.loadDocument(PageDocument.empty(id: 'fresh'));

      expect(controller.canUndo, isFalse);
      expect(controller.isDirty, isFalse);
      expect(controller.document.id, 'fresh');
    });

    test('a loaded page shows from its corner, at the zoom in use', () {
      final controller = CanvasController()
        ..viewport = const CanvasViewport(origin: Offset(300, 900), zoom: 1.5);

      controller.loadDocument(PageDocument.empty(id: 'next'));

      expect(controller.viewport.origin, Offset.zero);
      expect(controller.viewport.zoom, 1.5);
    });

    test('content is added and moved on the page, never past its corner', () {
      final controller = CanvasController()
        ..addElement(_text('a', x: -30, y: -5))
        ..addElement(_text('b', x: 10, y: 10));

      expect(controller.document.elementById('a')!.frame.x, 0);
      expect(controller.document.elementById('a')!.frame.y, 0);

      controller
        ..select('b')
        ..translateSelection(const Offset(-50, 20));
      expect(controller.document.elementById('b')!.frame.x, 0);
      expect(controller.document.elementById('b')!.frame.y, 30);
    });

    test('revealing a region scrolls only as far as needed', () {
      final controller = CanvasController()
        ..viewSize = const Size(800, 600)
        ..addElement(_text('a'))
        ..addElement(_text('far', y: 5000));

      controller.reveal(const Aabb(100, 100, 300, 200));
      expect(controller.viewport.origin, Offset.zero, reason: 'in view');

      controller.reveal(const Aabb(100, 1000, 300, 1100));
      expect(controller.viewport.origin, const Offset(0, 1100 + 48 - 600));

      controller.reveal(const Aabb(100, 3000, 300, 5000));
      expect(
        controller.viewport.origin.dy,
        3000 - 48,
        reason: 'too tall to fit: its top is shown',
      );
    });

    test('fits the page to the view, and goes back to its own size about '
        'the middle of the view', () {
      final controller = CanvasController()
        ..viewSize = const Size(800, 600)
        ..addElement(_text('a', size: 1000))
        ..addElement(_text('b', x: 1000, y: 1000, size: 1000));

      controller.zoomToFit();
      final fitted = controller.viewport;
      expect(fitted.zoom, lessThan(1));
      final seen = fitted.visibleBounds(controller.viewSize);
      expect(seen.containsBox(controller.contentBounds), isTrue);

      final middle = controller.viewCenter;
      controller.resetZoom();
      expect(controller.viewport.zoom, 1);
      expect(controller.viewCenter.dx, closeTo(middle.dx, 1e-6));
      expect(controller.viewCenter.dy, closeTo(middle.dy, 1e-6));
    });

    test('a placeholder is no part of what the page holds', () {
      final controller = CanvasController()
        ..placeholders = (() => const <String>{'caret'})
        ..addElement(_text('a'))
        ..addElement(_text('caret', y: 5000));
      expect(
        controller.contentBounds,
        controller.elementById('a')!.bounds,
        reason: 'a caret placed far down does not make the page longer',
      );
    });

    test('undo and redo never bring a placeholder back', () {
      final placed = <String>{};
      final controller = CanvasController()..placeholders = (() => placed);
      placed.add('caret');
      controller
        ..addElement(_text('caret'), recordUndo: false)
        ..select('caret')
        // Moved while it is a placeholder: no step of history holds it.
        ..translateSelection(const Offset(10, 0));
      placed.remove('caret');
      controller.removeElements(<String>{'caret'}, recordUndo: false);

      controller.undo();
      expect(controller.elementById('caret'), isNull);
      controller.redo();
      expect(controller.elementById('caret'), isNull);
    });

    test('only visible elements are returned for painting', () {
      final controller = CanvasController()
        ..addElement(_text('near'))
        ..addElement(_text('far', x: 100000, y: 100000));

      final visible = controller.elementsIn(
        controller.viewport.visibleBounds(const Size(800, 600)),
      );

      expect(visible.map((e) => e.id), <String>['near']);
    });
  });

  group('BackgroundPainter', () {
    test(
      'draws the dots of dotted paper in one call, each where it was',
      () async {
        // 24 units apart, twice as large: from the dot 7 and 7 units before
        // the view's corner, a dot every 48 pixels from (34, 34).
        final view = ValueNotifier<CanvasViewport>(
          const CanvasViewport(origin: Offset(7, 31), zoom: 2),
        );
        addTearDown(view.dispose);
        final painter = BackgroundPainter(
          background: const PageBackground(kind: PageBackgroundKind.dotted),
          view: view,
        );
        const size = Size(200, 150);
        void paint(Canvas canvas) => painter.paint(canvas, size);

        expect(paint, paintsExactlyCountTimes(#drawCircle, 0));
        expect(paint, paintsExactlyCountTimes(#drawRawPoints, 1));

        final recorder = ui.PictureRecorder();
        paint(Canvas(recorder));
        final image = await recorder.endRecording().toImage(200, 150);
        final bytes = (await image.toByteData())!.buffer.asUint8List();
        image.dispose();
        int red(int x, int y) => bytes[(y * 200 + x) * 4];
        for (final (x, y) in const <(int, int)>[
          (34, 34),
          (82, 34),
          (130, 82),
        ]) {
          expect(red(x, y), lessThan(240), reason: 'a dot at ($x, $y)');
        }
        for (final (x, y) in const <(int, int)>[
          (58, 58),
          (106, 34),
          (10, 10),
        ]) {
          expect(red(x, y), 255, reason: 'paper at ($x, $y)');
        }
      },
    );
  });

  group('InkPainter', () {
    test('repaints only when the ink itself changed', () {
      final controller = CanvasController()
        ..beginStroke(Offset.zero)
        ..extendStroke(const Offset(10, 10))
        ..endStroke();
      List<InkElement> ink() =>
          controller.document.elements.whereType<InkElement>().toList();
      InkPainter painter(List<InkElement> elements) => InkPainter(
        elements: elements,
        viewport: const CanvasViewport(),
        layer: InkLayer.above,
      );
      final before = painter(ink());

      expect(painter(ink()).shouldRepaint(before), isFalse);

      controller
        ..beginStroke(const Offset(0, 400))
        ..extendStroke(const Offset(10, 410))
        ..endStroke();
      expect(painter(ink()).shouldRepaint(before), isTrue);
    });

    test('works out the shape of each stroke once, however often the ink '
        'it joins is written on', () {
      final controller = CanvasController();
      final before = InkPainter.shapesWorkedOut;
      for (var i = 0; i < 30; i++) {
        controller
          ..beginStroke(Offset(i * 12.0, 0), pressure: 0.3)
          ..extendStroke(Offset(i * 12.0 + 4, 6), pressure: 0.8)
          ..extendStroke(Offset(i * 12.0 + 8, 12), pressure: 0.5)
          ..endStroke();
        InkPainter.record(controller.document.elements.single as InkElement);
      }
      expect(controller.document.elements, hasLength(1), reason: 'joined');
      // Recorded anew with each stroke, it was 1 + 2 + … + 30 = 465.
      expect(InkPainter.shapesWorkedOut - before, 30);
    });

    test('ink dragged is drawn as it was, moved: no stroke of it is '
        'worked out again at any step, and it looks as ink drawn there '
        'does', () async {
      InkStroke stroke(double x, double y) => InkStroke.fromPoints(
        tool: InkTool.pen,
        color: 0xFF000000,
        width: 4,
        xs: <double>[x, x + 30, x + 60],
        ys: <double>[y, y + 20, y],
        pressures: <double>[0.2, 1, 0.4],
      );
      InkElement ink(String id, List<InkStroke> strokes) => InkElement(
        id: id,
        frame: const Frame(x: 0, y: 0, width: 0, height: 0),
        createdAt: 0,
        updatedAt: 0,
      ).withStrokes(strokes);
      final controller = CanvasController()
        ..addElement(
          ink('a', <InkStroke>[stroke(20, 20), stroke(40, 60), stroke(10, 90)]),
        )
        ..selectEverything();
      addTearDown(controller.dispose);
      InkElement drawn() => controller.document.elements.single as InkElement;

      /// The ink, 200 by 160, on white.
      Future<List<int>> pixels(InkElement element) async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)
          ..drawColor(const Color(0xFFFFFFFF), BlendMode.src);
        InkPainter(
          elements: <InkElement>[element],
          viewport: const CanvasViewport(),
          layer: InkLayer.above,
        ).paint(canvas, const Size(200, 160));
        final image = await recorder.endRecording().toImage(200, 160);
        final bytes = (await image.toByteData())!.buffer.asUint8List();
        image.dispose();
        return bytes;
      }

      InkPainter.record(drawn());
      final before = InkPainter.shapesWorkedOut;
      for (var step = 0; step < 40; step++) {
        controller.translateSelection(
          const Offset(1, 0.5),
          recordUndo: step == 0,
        );
        InkPainter.record(drawn());
      }
      expect(InkPainter.shapesWorkedOut - before, 0);
      // One step back to ink whose strokes were drawn, not forty.
      expect(drawn().movedFrom!.from.movedFrom, isNull);
      expect(drawn().movedFrom!.dx, 40);
      expect(drawn().movedFrom!.dy, 20);

      final moved = await pixels(drawn());
      final there = await pixels(
        ink('b', <InkStroke>[stroke(60, 40), stroke(80, 80), stroke(50, 110)]),
      );
      var apart = 0;
      for (var i = 0; i < moved.length; i++) {
        if ((moved[i] - there[i]).abs() > 24) apart++;
      }
      expect(apart, 0);

      // Changed in any other way, it is ink of its own again.
      controller.restyleSelection((stroke) => stroke.restyled(width: 6));
      expect(drawn().movedFrom, isNull);
    });
  });

  group('InkTiles', () {
    InkElement handwriting(String id, Offset at) {
      final stroke = InkStroke.fromPoints(
        tool: InkTool.pen,
        color: 0xFF1A3C8C,
        width: 2.5,
        xs: <double>[for (var i = 0; i < 60; i++) at.dx + i * 3.0],
        ys: <double>[for (var i = 0; i < 60; i++) at.dy + math.sin(i / 4) * 9],
        pressures: <double>[
          for (var i = 0; i < 60; i++) 0.3 + 0.6 * math.sin(i / 60 * math.pi),
        ],
      );
      final bounds = stroke.bounds;
      return InkElement(
        id: id,
        frame: Frame(
          x: bounds.left,
          y: bounds.top,
          width: bounds.width,
          height: bounds.height,
        ),
        createdAt: 0,
        updatedAt: 0,
        strokes: <InkStroke>[stroke],
      );
    }

    const region = Aabb(0, 0, 800, 500);
    final ink = <InkElement>[
      handwriting('a', const Offset(20, 40)),
      handwriting('b', const Offset(500, 380)),
    ];

    /// The ink drawn over [region] on white, [scale] pixels to a unit.
    Future<List<int>> draw(
      List<InkElement> elements, {
      InkTiles? tiles,
      double scale = 1.5,
      Aabb? seen,
    }) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..drawColor(const Color(0xFFFFFFFF), BlendMode.src)
        ..scale(scale);
      InkPainter(
        elements: elements,
        viewport: const CanvasViewport(),
        layer: InkLayer.above,
        tiles: tiles,
        tileScale: scale,
        seen: seen == null ? null : () => seen,
      ).paint(canvas, Size(region.width, region.height));
      final image = await recorder.endRecording().toImage(
        (region.width * scale).round(),
        (region.height * scale).round(),
      );
      final bytes = (await image.toByteData())!.buffer.asUint8List();
      image.dispose();
      return bytes;
    }

    test('looks as the strokes drawn themselves do', () async {
      final tiles = InkTiles(InkLayer.above);
      final strokes = await draw(ink);
      final pixels = await draw(ink, tiles: tiles);
      var apart = 0;
      for (var i = 0; i < strokes.length; i++) {
        apart += (strokes[i] - pixels[i]).abs();
      }
      expect(apart / strokes.length, lessThan(0.05));
      tiles.clear();
    });

    test('draws a tile again only once its ink changes', () async {
      final tiles = InkTiles(InkLayer.above);
      await draw(ink, tiles: tiles);
      final first = tiles.drawn;
      expect(first, 2, reason: 'one tile each, the rest empty');

      await draw(ink, tiles: tiles);
      expect(tiles.drawn, first, reason: 'nothing changed');

      await draw(<InkElement>[
        ink.first,
        handwriting('b', const Offset(500, 390)),
      ], tiles: tiles);
      expect(tiles.drawn, first + 1, reason: 'only the tile b is on');

      await draw(ink, tiles: tiles, scale: 2);
      expect(tiles.drawn, greaterThan(first + 1), reason: 'a new zoom');
      tiles.clear();
    });

    test('draws again only the tiles a stroke added to ink is on', () async {
      final tiles = InkTiles(InkLayer.above);
      // One element of ink, from a tile at the top left to one at the
      // bottom right: over four tiles.
      final both = ink.first.withStrokes(<InkStroke>[
        ...ink.first.strokes,
        ...ink.last.strokes,
      ]);
      await draw(<InkElement>[both], tiles: tiles);
      expect(tiles.drawn, 4);

      // A line written beneath the first, on its tile alone.
      final written = both.withStrokes(<InkStroke>[
        ...both.strokes,
        ...handwriting('line', const Offset(20, 120)).strokes,
      ]);
      final pixels = await draw(<InkElement>[written], tiles: tiles);
      expect(tiles.drawn, 5, reason: 'only the tile the line is on');
      final fresh = InkTiles(InkLayer.above);
      expect(pixels, await draw(<InkElement>[written], tiles: fresh));

      // A stroke taken away draws again the tiles left inked: the one.
      final erased = written.withStrokes(<InkStroke>[
        written.strokes.first,
        written.strokes.last,
      ]);
      await draw(<InkElement>[erased], tiles: tiles);
      expect(tiles.drawn, 6);
      tiles.clear();
      fresh.clear();
    });

    testWidgets('draws the tiles seen first, and a few of the rest each time', (
      tester,
    ) async {
      final tiles = InkTiles(InkLayer.above);
      // A tile is 512 / 1.5 units across: one stroke on each of six.
      final everywhere = <InkElement>[
        for (final (index, at) in const <Offset>[
          Offset(20, 40),
          Offset(360, 40),
          Offset(700, 40),
          Offset(20, 380),
          Offset(360, 380),
          Offset(700, 380),
        ].indexed)
          handwriting('$index', at),
      ];
      var asked = 0;
      void ask() => asked++;
      tiles.unmade.addListener(ask);
      const corner = Aabb(0, 0, 100, 100);

      await tester.runAsync(() => draw(everywhere, tiles: tiles, seen: corner));
      expect(tiles.drawn, 1 + 2, reason: 'the one seen, and two more');
      expect(asked, 1, reason: 'painted again for the rest');
      await tester.runAsync(() => draw(everywhere, tiles: tiles, seen: corner));
      await tester.runAsync(() => draw(everywhere, tiles: tiles, seen: corner));
      expect(tiles.drawn, 6);
      tiles.dispose();
    });
  });

  group('pageRegion', () {
    test('has its corner a whole number of screen pixels from the page\'s, '
        'at any zoom', () {
      for (final zoom in <double>[0.37, 1, 1.25, 2.9]) {
        final region = pageRegion(
          CanvasViewport(origin: const Offset(123.4, 5678.9), zoom: zoom),
          const Size(1000, 700),
        );
        for (final corner in <double>[region.left, region.top]) {
          final pixels = corner * zoom / 64;
          expect(pixels, closeTo(pixels.roundToDouble(), 1e-6));
        }
      }
    });
  });

  group('StrokeGeometry', () {
    test('a single sample still leaves a mark', () {
      final stroke = InkStroke.fromPoints(
        tool: InkTool.pen,
        color: 0xFF000000,
        width: 4,
        xs: <double>[10],
        ys: <double>[10],
      );

      expect(StrokeGeometry.smoothPath(stroke).getBounds().isEmpty, isFalse);
    });

    test('keeps the corners of a shape, as OneNote keeps its shapes', () {
      // A diamond of five samples, each corner at the far side of one
      // edge: smoothed round them, it would fall short of every one.
      final diamond = InkStroke.fromPoints(
        tool: InkTool.pen,
        color: 0xFF000000,
        width: 2,
        xs: <double>[50, 100, 50, 0, 50],
        ys: <double>[0, 50, 100, 50, 0],
      );

      expect(
        StrokeGeometry.smoothPath(diamond).getBounds(),
        const Rect.fromLTRB(0, 0, 100, 100),
      );
    });

    test('still smooths the jitter of samples close together', () {
      final jitter = InkStroke.fromPoints(
        tool: InkTool.pen,
        color: 0xFF000000,
        width: 2,
        xs: <double>[0, 1, 2, 3, 4],
        ys: <double>[0, 1, 0, 1, 0],
      );

      // How far down the drawn line reaches, followed along its length.
      var lowest = 0.0;
      for (final metric in StrokeGeometry.smoothPath(jitter).computeMetrics()) {
        for (var at = 0.0; at <= metric.length; at += metric.length / 200) {
          lowest = math.max(
            lowest,
            metric.getTangentForOffset(at)!.position.dy,
          );
        }
      }
      expect(lowest, lessThan(0.9));
    });

    test('detects a constant-pressure stroke', () {
      final flat = InkStroke.fromPoints(
        tool: InkTool.pen,
        color: 0xFF000000,
        width: 2,
        xs: <double>[0, 10, 20],
        ys: <double>[0, 0, 0],
        pressures: <double>[0.5, 0.5, 0.5],
      );
      final varying = InkStroke.fromPoints(
        tool: InkTool.pen,
        color: 0xFF000000,
        width: 2,
        xs: <double>[0, 10, 20],
        ys: <double>[0, 0, 0],
        pressures: <double>[0.1, 0.9, 0.4],
      );

      expect(StrokeGeometry.hasPressureVariation(flat), isFalse);
      expect(StrokeGeometry.hasPressureVariation(varying), isTrue);
    });

    test('width follows pressure within the configured range', () {
      final stroke = InkStroke.fromPoints(
        tool: InkTool.pen,
        color: 0xFF000000,
        width: 10,
        xs: <double>[0, 10],
        ys: <double>[0, 0],
        pressures: <double>[0, 1],
      );

      expect(
        StrokeGeometry.widthAt(stroke, 0),
        closeTo(10 * StrokeGeometry.minPressureScale, 1e-6),
      );
      expect(
        StrokeGeometry.widthAt(stroke, 1),
        closeTo(10 * StrokeGeometry.maxPressureScale, 1e-6),
      );
    });

    test('a chisel covers what its nib sweeps, going every way', () {
      final random = math.Random(7);
      const width = 18.0;
      const halfHeight = width / 2;
      const halfThickness = width * StrokeGeometry.chiselThicknessRatio / 2;
      for (var run = 0; run < 40; run++) {
        // A stroke wandering every way, some steps along an axis, each
        // longer than the nib is thick, so that none is passed over.
        double step() =>
            (random.nextBool() ? 1 : -1) * (3 + random.nextDouble() * 12);
        final xs = <double>[100];
        final ys = <double>[100];
        for (var i = 0; i < 12; i++) {
          final kind = random.nextInt(4);
          xs.add(xs.last + (kind == 0 ? 0 : step()));
          ys.add(ys.last + (kind == 1 ? 0 : step()));
        }
        final stroke = InkStroke.fromPoints(
          tool: InkTool.highlighter,
          color: 0x80FFE000,
          width: width,
          xs: xs,
          ys: ys,
        );
        final chisel = StrokeGeometry.chiselPath(stroke);

        /// Whether the nib, [grown] larger, passes over ([x], [y]) on its
        /// way between any two samples.
        bool swept(double x, double y, double grown) {
          final w = halfThickness + grown;
          final h = halfHeight + grown;
          for (var i = 0; i + 1 < xs.length; i++) {
            // When along the step from one sample to the next the nib is
            // over the point, across and down: if those times meet.
            (double, double) within(
              double from,
              double to,
              double at,
              double r,
            ) {
              final step = to - from;
              if (step == 0) {
                return (at - from).abs() <= r
                    ? (0, 1)
                    : (double.infinity, double.negativeInfinity);
              }
              final a = (at - r - from) / step;
              final b = (at + r - from) / step;
              return (math.min(a, b), math.max(a, b));
            }

            final (ax, bx) = within(xs[i], xs[i + 1], x, w);
            final (ay, by) = within(ys[i], ys[i + 1], y, h);
            if (math.max(0, math.max(ax, ay)) <=
                math.min(1, math.min(bx, by))) {
              return true;
            }
          }
          return false;
        }

        for (var probe = 0; probe < 300; probe++) {
          final x = 40 + random.nextDouble() * 120;
          final y = 40 + random.nextDouble() * 120;
          if (swept(x, y, -0.01)) {
            expect(chisel.contains(Offset(x, y)), isTrue, reason: '($x, $y)');
          } else if (!swept(x, y, 0.01)) {
            expect(chisel.contains(Offset(x, y)), isFalse, reason: '($x, $y)');
          }
        }
      }
    });
  });

  group('lines dashed and dotted, and shapes filled', () {
    InkElement ink(List<InkStroke> strokes) => InkElement(
      id: 'ink',
      frame: const Frame(x: 0, y: 0, width: 0, height: 0),
      createdAt: 0,
      updatedAt: 0,
    ).withStrokes(strokes);

    InkStroke level({
      InkLine line = InkLine.solid,
      int color = 0xFF000000,
      List<double>? pressures,
    }) => InkStroke.fromPoints(
      tool: InkTool.pen,
      color: color,
      width: 4,
      xs: <double>[20, 100, 180],
      ys: <double>[50, 50, 50],
      pressures: pressures,
      line: line,
    );

    InkStroke box({InkLine line = InkLine.solid, int? fill, int? color}) =>
        InkStroke.fromPoints(
          tool: InkTool.pen,
          color: color ?? 0xFF000000,
          width: 4,
          xs: <double>[40, 160, 160, 40, 40],
          ys: <double>[20, 20, 80, 80, 20],
          line: line,
          fill: fill,
        );

    /// Every layer of [strokes] drawn on white, 200 by 100, a pixel to a
    /// unit: what is read is each pixel's red, green and blue.
    Future<(int, int, int) Function(int x, int y)> drawn(
      List<InkStroke> strokes,
    ) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..drawColor(const Color(0xFFFFFFFF), BlendMode.src);
      for (final layer in InkLayer.values) {
        InkPainter(
          elements: <InkElement>[ink(strokes)],
          viewport: const CanvasViewport(),
          layer: layer,
        ).paint(canvas, const Size(200, 100));
      }
      final image = await recorder.endRecording().toImage(200, 100);
      final bytes = (await image.toByteData())!.buffer.asUint8List();
      image.dispose();
      return (int x, int y) {
        final at = (y * 200 + x) * 4;
        return (bytes[at], bytes[at + 1], bytes[at + 2]);
      };
    }

    /// How many times the line along y = 50 starts, from 10 to 190.
    int runsAlong((int, int, int) Function(int x, int y) pixel) {
      var runs = 0;
      var inked = false;
      for (var x = 10; x < 190; x++) {
        final dark = pixel(x, 50).$1 < 128;
        if (dark && !inked) runs++;
        inked = dark;
      }
      return runs;
    }

    test('a whole line is drawn in one piece, a dashed one in a few, a '
        'dotted one in many', () async {
      expect(runsAlong(await drawn(<InkStroke>[level()])), 1);
      final dashes = runsAlong(
        await drawn(<InkStroke>[level(line: InkLine.dashed)]),
      );
      final dots = runsAlong(
        await drawn(<InkStroke>[level(line: InkLine.dotted)]),
      );
      // 160 units of a line 4 wide: a dash and its gap 20, a dot and its
      // gap 8.
      expect(dashes, inInclusiveRange(7, 9));
      expect(dots, inInclusiveRange(18, 22));
    });

    test('a dashed line begins and ends with a dash', () async {
      final pixel = await drawn(<InkStroke>[level(line: InkLine.dashed)]);
      expect(pixel(21, 50).$1, lessThan(128));
      expect(pixel(179, 50).$1, lessThan(128));
    });

    test('a dashed line is as wide all along as the pen, however it was '
        'pressed', () async {
      final pixel = await drawn(<InkStroke>[
        level(line: InkLine.dashed, pressures: <double>[0.1, 1, 0.1]),
      ]);
      // Two units either side of its middle, at its lightly pressed start.
      expect(pixel(22, 49).$1, lessThan(128));
      expect(pixel(22, 51).$1, lessThan(128));
      expect(runsAlong(pixel), inInclusiveRange(7, 9));
    });

    test('the dashes round an outline are alike, one astride where it '
        'starts', () {
      final path = StrokeGeometry.brokenPath(box(line: InkLine.dashed));
      final lengths = <double>[
        for (final metric in path.computeMetrics()) metric.length,
      ];
      // 360 units round, in dashes of 8 with gaps of about 12; the one
      // astride the corner it starts at is in two halves.
      expect(lengths.length, 19);
      expect(lengths.where((length) => (length - 8).abs() < 0.01).length, 17);
      expect(lengths.where((length) => (length - 4).abs() < 0.01).length, 2);
    });

    test('a filled shape is its fill within and its line round it; '
        'unfilled, paper within', () async {
      var pixel = await drawn(<InkStroke>[box()]);
      expect(pixel(100, 50), (255, 255, 255));
      expect(pixel(100, 20).$1, lessThan(40));

      pixel = await drawn(<InkStroke>[box(fill: 0xFFFF0000)]);
      expect(pixel(100, 50), (255, 0, 0));
      expect(pixel(100, 20).$1, lessThan(40), reason: 'its line over it');
      expect(pixel(20, 50), (255, 255, 255), reason: 'paper outside');
    });

    test('a fill not solid lets what it lies on show through', () async {
      final pixel = await drawn(<InkStroke>[box(fill: 0x80FF0000)]);
      final (red, green, blue) = pixel(100, 50);
      expect(red, 255);
      expect(green, inInclusiveRange(120, 135));
      expect(blue, inInclusiveRange(120, 135));
    });

    test('a line drawn in the inverse of what is beneath inverts its own '
        'fill, which is drawn as it is', () async {
      final pixel = await drawn(<InkStroke>[
        box(color: NoteColors.inverse, fill: 0xFFFF0000),
      ]);
      expect(pixel(100, 50), (255, 0, 0));
      expect(pixel(100, 20), (0, 255, 255));
    });

    test('a shape is dragged out dashed and filled as the pen is set, '
        'and looks so while it is dragged', () {
      final controller = CanvasController()
        ..setPen(
          PenSettings.defaultPen.copyWith(
            line: InkLine.dashed,
            fill: 0x8034A853,
          ),
        )
        ..setShapeKind(ShapeKind.rectangle)
        ..setTool(CanvasTool.shape)
        ..beginShape(const Offset(100, 100))
        ..extendStroke(const Offset(300, 220));
      addTearDown(controller.dispose);

      expect(controller.wetStrokes.single.fill, 0x8034A853);
      expect(controller.wetStrokes.single.line, InkLine.dashed);

      final stroke = controller.endStroke()!.strokes.single;
      expect(stroke.line, InkLine.dashed);
      expect(stroke.fill, 0x8034A853);
    });

    test('handwriting is dashed with the pen, and never filled; a '
        'highlighter is neither', () {
      final controller = CanvasController()
        ..setPen(
          PenSettings.defaultPen.copyWith(
            line: InkLine.dotted,
            fill: 0xFF34A853,
          ),
        )
        ..setTool(CanvasTool.pen)
        ..beginStroke(Offset.zero)
        ..extendStroke(const Offset(40, 10))
        ..extendStroke(const Offset(80, 0));
      addTearDown(controller.dispose);
      final written = controller.endStroke()!.strokes.single;
      expect(written.line, InkLine.dotted);
      expect(written.fill, isNull);

      controller
        ..setPen(
          PenSettings.defaultHighlighter.copyWith(
            line: InkLine.dashed,
            fill: 0xFF34A853,
          ),
        )
        ..setTool(CanvasTool.highlighter)
        ..beginStroke(const Offset(0, 400))
        ..extendStroke(const Offset(40, 400))
        ..extendStroke(const Offset(80, 400));
      final marked = controller.endStroke()!.strokes.single;
      expect(marked.line, InkLine.solid);
      expect(marked.fill, isNull);
    });

    test('the ink picked is drawn another way in one step, which undo '
        'takes back; what is not picked stays as it was', () {
      final controller = CanvasController()
        ..addElement(ink(<InkStroke>[box(), level()]))
        ..addElement(
          InkElement(
            id: 'other',
            frame: const Frame(x: 0, y: 0, width: 0, height: 0),
            createdAt: 0,
            updatedAt: 0,
          ).withStrokes(<InkStroke>[level()]),
        );
      addTearDown(controller.dispose);
      InkElement at(String id) => controller.elementById(id)! as InkElement;

      expect(controller.selectionHasInk, isFalse);
      controller.select('ink');
      expect(controller.selectionHasInk, isTrue);

      controller.restyleSelection(
        (stroke) => stroke.isClosed
            ? stroke.restyled(fill: 0xFFFFD60A, line: InkLine.dashed)
            : stroke,
      );
      expect(at('ink').strokes.first.fill, 0xFFFFD60A);
      expect(at('ink').strokes.first.line, InkLine.dashed);
      expect(at('ink').strokes.last.fill, isNull, reason: 'it does not close');
      expect(at('other').strokes.single.line, InkLine.solid);
      expect(controller.selection, <String>{'ink'});

      controller.undo();
      expect(at('ink').strokes.first.fill, isNull);

      // Nothing to do is nothing done: no step to undo is added.
      final before = controller.document;
      controller.restyleSelection((stroke) => stroke);
      expect(controller.document, same(before));
    });

    test('a filled shape is picked, and erased, by pressing within it', () {
      final controller = CanvasController()
        ..addElement(ink(<InkStroke>[box(fill: 0x40FF0000)]));
      addTearDown(controller.dispose);

      expect(controller.hitTest(const Offset(100, 50))?.id, 'ink');
      expect(controller.eraseAt(const Offset(100, 50)), isTrue);
      expect(controller.document.elements, isEmpty);
    });
  });
}
