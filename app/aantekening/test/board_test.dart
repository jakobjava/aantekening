/// The boards of the layer: rows of samples and sliders, set by the letters
/// there were before them, from row to row, and with the pointer.
library;

import 'package:aantekening/src/editor/page_boards.dart';
import 'package:aantekening/src/editor/page_commands.dart';
import 'package:aantekening/src/editor/page_editor.dart';
import 'package:aantekening/src/layer/board.dart';
import 'package:aantekening/src/layer/board_view.dart';
import 'package:aantekening/src/layer/layer.dart';
import 'package:aantekening/src/layer/layer_path.dart';
import 'package:aantekening/src/modes/editor_mode.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_harness.dart';
import 'shell_harness.dart';

CanvasController _canvas(WidgetTester tester) =>
    tester.widget<InfiniteCanvas>(find.byType(InfiniteCanvas)).controller;

LayerState _layer(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(PageEditor)))
        .read(layerProvider);

/// The row the cursor is on.
String? _row(WidgetTester tester) =>
    (_layer(tester).places.last as BoardPlace).cursor.at;

/// The slider of the row [id].
Finder _slider(String id) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is BoardLine && widget.row.id == id,
  ),
  matching: find.byWidgetPredicate(
    (widget) => widget is Semantics && (widget.properties.slider ?? false),
  ),
);

/// Drags the slider [id] from the first of [levels] by way of the others.
Future<void> _drag(WidgetTester tester, String id, List<double> levels) async {
  final box = tester.getRect(_slider(id));
  Offset at(double level) =>
      Offset(box.left + level * box.width, box.center.dy);
  final gesture = await tester.startGesture(
    at(levels.first),
    kind: PointerDeviceKind.mouse,
  );
  for (final level in levels.skip(1)) {
    await gesture.moveTo(at(level));
    await tester.pump();
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  late AantekeningStore store;
  late String pageId;
  useTestPage((made, id) {
    store = made;
    pageId = id;
  });

  Future<void> menu(WidgetTester tester, String keys) async {
    await press(tester, LogicalKeyboardKey.space);
    await typeKeys(tester, keys);
  }

  /// A page with one box of text, picked.
  Future<TextElement Function()> openBox(WidgetTester tester) async {
    await tester.runAsync(
      () => store.pages.saveDocument(
        pageId,
        PageDocument.empty(id: pageId).withElementAdded(
          TextElement(
            id: 'note',
            frame: const Frame(x: 100, y: 100, width: 300, height: 60),
            createdAt: 0,
            updatedAt: 0,
            blocks: <TextBlock>[TextBlock.plain('a few words')],
          ),
        ),
      ),
    );
    await openEditor(tester, store, pageId);
    _canvas(tester).select('note');
    await tester.pumpAndSettle();
    return () => _canvas(tester).document.elementById('note')! as TextElement;
  }

  test('a slider has its stops evenly along it, and what is between them '
      'between', () {
    SlideRow slide(double value, {bool snaps = false}) => SlideRow(
      'Width',
      id: 'width',
      value: value,
      stops: const <double>[1, 2, 4],
      said: (value) => '$value',
      onSet: (_) {},
      onStep: (_) {},
      snaps: snaps,
    );
    expect(slide(1).level, 0);
    expect(slide(2).level, 0.5);
    expect(slide(3).level, 0.75);
    expect(slide(9).level, 1, reason: 'no further than its end');
    expect(slide(1).valueAt(0.75), 3);
    expect(slide(1).valueAt(-2), 1);
    expect(slide(1).valueAt(1), 4);
    expect(slide(1, snaps: true).valueAt(0.7), 2);

    double step(double value, int by) =>
        PageCommands.stepped(const <double>[1, 2, 4], value, by);
    expect(step(2, 1), 4);
    expect(step(3, 1), 4, reason: 'to the next, not past it');
    expect(step(3, -1), 2);
    expect(step(4, 1), 4);
    expect(step(9, -1), 4);
  });

  group('the letters do what they did', () {
    testWidgets('one that chooses is done with the board', (tester) async {
      await openEditor(tester, store, pageId);
      final canvas = _canvas(tester);
      await menu(tester, 'dc3');
      expect(canvas.penSettings.color, 0xFFD93025);
      expect(_layer(tester).isOpen, isFalse);
      expect(canvas.tool, CanvasTool.pen);

      // From draw mode as from the menu, those of the row before those of the
      // board: e is a shape there, not the eraser.
      await typeKeys(tester, 'se');
      expect(canvas.tool, CanvasTool.shape);
      expect(canvas.shapeKind, ShapeKind.pentagon);
      expect(_layer(tester).isOpen, isFalse);

      await menu(tester, 'de');
      expect(canvas.tool, CanvasTool.eraser);
      expect(_layer(tester).isOpen, isFalse);

      // What is stepped stays for another step, of the width still.
      await menu(tester, 'dp');
      await menu(tester, 'd-..');
      expect(canvas.penSettings.line, InkLine.dashed);
      expect(canvas.penSettings.width, 5);
      expect(_layer(tester).isOpen, isTrue);
    });

    testWidgets('and keys faster than a frame are all taken', (tester) async {
      await openEditor(tester, store, pageId);
      final canvas = _canvas(tester);
      await press(tester, LogicalKeyboardKey.space);
      await typeKeysAtOnce(tester, 'dc4');
      await tester.pumpAndSettle();
      expect(canvas.penSettings.color, 0xFFF57C00);
      expect(_layer(tester).isOpen, isFalse);
    });

    testWidgets('of the text as well, k for code as long as one has not begun '
        'to go about', (tester) async {
      final box = await openBox(tester);
      await menu(tester, 'f1');
      expect(box().blocks.single.kind, TextBlockKind.heading1);
      expect(_layer(tester).isOpen, isFalse);
      await menu(tester, 'fk');
      expect(box().blocks.single.kind, TextBlockKind.code);
      expect(_layer(tester).isOpen, isFalse);
      await menu(tester, 'fh5');
      expect(box().blocks.single.runs.single.marks.highlight, 0x66FFD60A);
      await menu(tester, 'fhx');
      expect(box().blocks.single.runs.single.marks.highlight, isNull);
      expect(box().blocks.single.kind, TextBlockKind.code, reason: 'no to-do');

      await menu(tester, 'fjjkb');
      expect(_layer(tester).isOpen, isTrue);
      expect(_row(tester), 'font');
      expect(box().blocks.single.kind, TextBlockKind.code);
      expect(box().blocks.single.runs.single.marks.bold, isTrue);
      await typeKeys(tester, 'C');
      expect(box().blocks.single.kind, TextBlockKind.paragraph);
    });
  });

  testWidgets('j and k go from row to row, where . and , set it; it stays '
      'until Enter, which draws with it', (tester) async {
    await openEditor(tester, store, pageId);
    final canvas = _canvas(tester);
    await menu(tester, 'd');
    expect(_row(tester), 'width');
    await typeKeys(tester, 'k.');
    expect(_row(tester), 'colour');
    expect(canvas.penSettings.color, 0xFF5F6368, reason: 'the next colour');
    await typeKeys(tester, ',,');
    expect(canvas.penSettings.color, NoteColors.inverse, reason: 'round');
    await typeKeys(tester, '8');
    expect(canvas.penSettings.color, 0xFF1A73E8);
    await typeKeys(tester, 'jj2');
    expect(canvas.penSettings.line, InkLine.dashed);

    // No strength while there is nothing it is of.
    await typeKeys(tester, 'jjjj');
    expect(_row(tester), 'fill');
    await typeKeys(tester, '3j,');
    expect(_row(tester), 'strength');
    expect(canvas.penSettings.fill! >>> 24, 102, reason: '40 %');
    await typeKeys(tester, 'fx');
    expect(canvas.penSettings.fill, isNull);
    expect(_row(tester), 'fill');

    expect(_layer(tester).isOpen, isTrue);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_layer(tester).isOpen, isFalse);
    expect(canvas.tool, CanvasTool.pen);
  });

  testWidgets('Enter takes the pen up that is shown, untouched as it is; '
      'Backspace goes back to the menu', (tester) async {
    await openEditor(tester, store, pageId);
    final canvas = _canvas(tester);
    await menu(tester, 'd');
    await press(tester, LogicalKeyboardKey.backspace);
    await tester.pumpAndSettle();
    expect(_layer(tester).places.single.title, 'Space');
    expect(canvas.tool, CanvasTool.select);
    await typeKeys(tester, 'd');
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(canvas.tool, CanvasTool.pen);
  });

  testWidgets('the pen draws on the page with its board open; with none in '
      'hand a press takes the board away', (tester) async {
    await openEditor(tester, store, pageId);
    final canvas = _canvas(tester);
    await menu(tester, 'd');
    await tester.tapAt(const Offset(600, 600));
    await tester.pumpAndSettle();
    expect(_layer(tester).isOpen, isFalse);
    expect(canvas.document.elements, isEmpty);

    await typeKeys(tester, 'd');
    await menu(tester, 'd');
    await tester.tap(boardSample('Green', row: PageBoards.colour));
    await tester.pumpAndSettle();
    await tester.dragFrom(
      const Offset(400, 500),
      const Offset(200, 60),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(_layer(tester).isOpen, isTrue, reason: 'to try another');
    final drawn = canvas.document.elements.single as InkElement;
    expect(drawn.strokes.single.color, 0xFF34A853);
    // Where the pointer was, on the page as it stood.
    final page = tester.getTopLeft(find.byType(InfiniteCanvas));
    expect(
      drawn.bounds.left,
      closeTo(canvas.viewport.toPage(Offset(400 - page.dx, 0)).dx, 6),
    );
    await typeKeys(tester, '.');
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(canvas.tool, CanvasTool.pen);
  });

  testWidgets('a slider is dragged to a width, between the steps of the keys', (
    tester,
  ) async {
    await openEditor(tester, store, pageId);
    final canvas = _canvas(tester);
    await menu(tester, 'd');
    await _drag(tester, 'width', <double>[0, 0.5, 0.7]);
    expect(canvas.penSettings.width, closeTo(4.25, 0.1));
    expect(_row(tester), 'width');
    await typeKeys(tester, '.');
    expect(canvas.penSettings.width, 5, reason: 'the next step');
    await _drag(tester, 'width', <double>[0.5, 2]);
    expect(canvas.penSettings.width, 8, reason: 'its end');
  });

  testWidgets('a size dragged on the text is one step of undo', (tester) async {
    final box = await openBox(tester);
    double? size() => box().blocks.single.runs.single.marks.size;
    final before = size();
    await menu(tester, 'f');
    await _drag(tester, 'size', <double>[0.4, 0.5, 0.6, 0.9, 1]);
    expect(size(), 72);
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    _canvas(tester).undo();
    expect(size(), before);
    expect(_canvas(tester).canUndo, isFalse);
  });

  testWidgets('the ink picked is set the same way, its width dragged one step '
      'of undo', (tester) async {
    await tester.runAsync(
      () => store.pages.saveDocument(
        pageId,
        PageDocument.empty(id: pageId).withElementAdded(
          InkElement(
            id: 'drawn',
            frame: const Frame(x: 0, y: 0, width: 0, height: 0),
            createdAt: 0,
            updatedAt: 0,
          ).withStrokes(<InkStroke>[
            InkStroke.fromPoints(
              tool: InkTool.pen,
              color: 0xFF000000,
              width: 2.2,
              xs: <double>[100, 300],
              ys: <double>[300, 300],
            ),
          ]),
        ),
      ),
    );
    await openEditor(tester, store, pageId);
    final canvas = _canvas(tester);
    InkStroke stroke() =>
        (canvas.document.elements.single as InkElement).strokes.single;
    await typeKeys(tester, 'vas');
    await _drag(tester, 'width', <double>[0.2, 0.5, 1]);
    expect(stroke().width, 8);
    canvas.undo();
    expect(stroke().width, closeTo(2.2, 0.01));

    // Nothing here has h or l for a letter: they go along the row.
    await typeKeys(tester, 'jl');
    expect(stroke().line, InkLine.dashed);
    await typeKeys(tester, 'h');
    expect(stroke().line, InkLine.solid);
  });

  group('what is picked is what is set', () {
    InkStroke line(double y) => InkStroke.fromPoints(
      tool: InkTool.pen,
      color: 0xFF000000,
      width: 2.2,
      xs: <double>[100, 300],
      ys: <double>[y, y],
    );

    /// A page with two lines drawn on it, each by itself.
    Future<InkStroke Function(int)> openInk(WidgetTester tester) async {
      var page = PageDocument.empty(id: pageId);
      for (final (index, y) in const <double>[200, 300].indexed) {
        page = page.withElementAdded(
          InkElement(
            id: 'drawn $index',
            frame: const Frame(x: 0, y: 0, width: 0, height: 0),
            createdAt: 0,
            updatedAt: 0,
          ).withStrokes(<InkStroke>[line(y)]),
        );
      }
      await tester.runAsync(() => store.pages.saveDocument(pageId, page));
      await openEditor(tester, store, pageId);
      return (int index) =>
          (_canvas(tester).document.elements[index] as InkElement)
              .strokes
              .single;
    }

    for (final (mode, keys) in const <(String, String)>[
      ('normal', 'j'),
      ('select', 'vj'),
    ]) {
      testWidgets('by the drawing menu, in $mode mode: the ink, not the pen', (
        tester,
      ) async {
        final stroke = await openInk(tester);
        final canvas = _canvas(tester);
        final pen = canvas.penSettings;
        await typeKeys(tester, keys);
        expect(canvas.selection, hasLength(1));
        await menu(tester, 'dc3');
        expect(stroke(0).color, 0xFFD93025);
        expect(_layer(tester).isOpen, isFalse);
        await menu(tester, 'd-..');
        expect(stroke(0).line, InkLine.dashed);
        expect(stroke(0).width, 5);

        expect(stroke(1).color, 0xFF000000, reason: 'not picked');
        expect(canvas.penSettings, pen, reason: 'as it was');
        expect(canvas.selection, hasLength(1), reason: 'still picked');
      });
    }

    testWidgets('with the lasso from the menu of what is in hand, and with a '
        'press on the bar', (tester) async {
      final stroke = await openInk(tester);
      final canvas = _canvas(tester);
      await typeKeys(tester, 'dd');
      await tester.tap(boardSample('Lasso select', row: 'tool'));
      await tester.pumpAndSettle();
      expect(_layer(tester).isOpen, isTrue);
      // Round the first of the two.
      final page = tester.getTopLeft(find.byType(InfiniteCanvas));
      Offset at(double x, double y) =>
          page + canvas.viewport.toScreen(Offset(x, y));
      final loop = await tester.startGesture(
        at(60, 160),
        kind: PointerDeviceKind.stylus,
      );
      for (final (x, y) in const <(double, double)>[
        (340, 160),
        (340, 240),
        (60, 240),
        (60, 162),
      ]) {
        await loop.moveTo(at(x, y));
        await tester.pump();
      }
      await loop.up();
      await tester.pumpAndSettle();
      expect(canvas.selection, <String>{'drawn 0'});
      await tester.tap(boardSample('Green', row: PageBoards.colour));
      await tester.pumpAndSettle();
      expect(stroke(0).color, 0xFF34A853);
      expect(stroke(1).color, 0xFF000000);
      expect(canvas.penSettings.color, 0xFF000000);
      expect(canvas.selection, <String>{'drawn 0'});
    });
  });

  group('what is in hand has a menu of its own', () {
    List<String> rows(WidgetTester tester) => <String>[
      for (final row in (_layer(tester).places.last as BoardPlace).board().rows)
        row.id,
    ];

    testWidgets('with that alone on it, which its key opens and closes', (
      tester,
    ) async {
      await openEditor(tester, store, pageId);
      final canvas = _canvas(tester);
      await typeKeys(tester, 'dd');
      expect(_layer(tester).places.last.title, 'Pen');
      expect(rows(tester), <String>['tool', 'colour', 'width', 'line']);
      await typeKeys(tester, 'd');
      expect(_layer(tester).isOpen, isFalse);
      expect(canvas.tool, CanvasTool.pen);

      // The highlighter's line is always whole.
      await typeKeys(tester, 'hd');
      expect(_layer(tester).places.last.title, 'Highlighter');
      expect(rows(tester), <String>['tool', 'colour', 'width']);
      await press(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_layer(tester).isOpen, isFalse);
      expect(canvas.tool, CanvasTool.highlighter, reason: 'drawing still');

      // By way of the menu it is the same.
      await menu(tester, 'd');
      expect(rows(tester), <String>['tool', 'colour', 'width']);
    });

    testWidgets('the shapes and their fill come as they are asked for', (
      tester,
    ) async {
      await openEditor(tester, store, pageId);
      final canvas = _canvas(tester);
      await typeKeys(tester, 'dds');
      expect(canvas.tool, CanvasTool.shape);
      expect(_row(tester), 'shape');
      await typeKeys(tester, 'e');
      expect(canvas.shapeKind, ShapeKind.pentagon);
      expect(_layer(tester).isOpen, isFalse);
      await typeKeys(tester, 'd');
      expect(rows(tester), containsAll(<String>['shape', 'fill', 'strength']));

      // Outlines the pen's strokes become are filled as well.
      await typeKeys(tester, 'p');
      await typeKeys(tester, 'df');
      expect(_row(tester), 'fill');
      await typeKeys(tester, '4');
      expect(canvas.penSettings.fill! & 0xFFFFFF, 0xF57C00);
      expect(canvas.tool, CanvasTool.pen);
    });

    testWidgets('stays while one draws, with undo; any other key is the '
        'page’s', (tester) async {
      await openEditor(tester, store, pageId);
      final canvas = _canvas(tester);
      await typeKeys(tester, 'dd');
      Future<void> draw(double y) async {
        await tester.dragFrom(
          Offset(400, y),
          const Offset(200, 60),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
      }

      await draw(400);
      await tester.tap(boardSample('Red', row: PageBoards.colour));
      await tester.pumpAndSettle();
      await draw(500);
      Iterable<InkStroke> strokes() => canvas.document.elements
          .whereType<InkElement>()
          .expand((element) => element.strokes);
      expect(strokes().last.color, 0xFFD93025);
      final drawn = strokes().length;
      await typeKeys(tester, 'u');
      expect(strokes().length, lessThan(drawn));
      await typeKeys(tester, 'U');
      expect(strokes(), hasLength(drawn));
      expect(_layer(tester).isOpen, isTrue);

      // Space is the menu of everything, as ever.
      await press(tester, LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(_layer(tester).places.single.title, 'Space');
      await press(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await typeKeys(tester, 'dv');
      expect(canvas.tool, CanvasTool.lasso);
      expect(_layer(tester).isOpen, isFalse);
    });

    testWidgets('is all there with its keys named, in little room too', (
      tester,
    ) async {
      for (final width in const <double>[1440, 820, 640]) {
        await openEditor(tester, store, pageId, size: Size(width, 700));
        await typeKeys(tester, 'ddf');
        await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$width wide');
        expect(_slider('strength'), findsOneWidget);
        await press(tester, LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await press(tester, LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('comes and goes with a press on what the bar says is in hand', (
      tester,
    ) async {
      await openLongLibrary(tester, store, const Size(1200, 800));
      await typeKeys(tester, 'd');
      final said = find.textContaining('Pen  2.2 pt');
      await tester.tap(said);
      await tester.pumpAndSettle();
      expect(_layer(tester).places.single.title, 'Pen');
      // The bar goes on saying what it does, there being no way to say.
      expect(find.byType(LayerPath), findsNothing);
      expect(said, findsOneWidget);
      await tester.tap(said);
      await tester.pumpAndSettle();
      expect(_layer(tester).isOpen, isFalse);

      // With nothing in hand any more, it goes.
      await tester.tap(said);
      await tester.pumpAndSettle();
      await typeKeys(tester, 'l');
      expect(said, findsNothing);
    });

    testWidgets('leaves the keys to what one types in beside it', (
      tester,
    ) async {
      await openEditor(tester, store, pageId);
      await typeKeys(tester, 'dd');
      final title = find.byType(EditableText).first;
      tester.widget<EditableText>(title).focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.pumpAndSettle();
      expect(_canvas(tester).tool, isNot(CanvasTool.highlighter));
      expect(_layer(tester).isOpen, isFalse);
    });
  });

  testWidgets('the view is zoomed from anywhere on its board, and 0 is done '
      'with it', (tester) async {
    await openEditor(tester, store, pageId);
    final canvas = _canvas(tester);
    await menu(tester, 'z+');
    expect(canvas.viewport.zoom, 1.25);
    await typeKeys(tester, 'j--');
    expect(canvas.viewport.zoom, closeTo(0.8, 0.001));
    await _drag(tester, 'zoom', <double>[0.2, 0.75]);
    expect(canvas.viewport.zoom, closeTo(2, 0.001));
    await press(tester, LogicalKeyboardKey.escape);
    await menu(tester, 'z0');
    expect(canvas.viewport.zoom, 1);
    expect(_layer(tester).isOpen, isFalse);
  });

  testWidgets('a page is shown as sheets there, and they are printed on', (
    tester,
  ) async {
    await openEditor(tester, store, pageId);
    final canvas = _canvas(tester);
    await menu(tester, 'z');
    expect(boardSample('Lined'), findsNothing);
    await tester.tap(boardSample('Sheets'));
    await tester.pumpAndSettle();
    expect(canvas.document.canvas.sheetsShown, isNotNull);
    await tester.tap(boardSample('Lined'));
    await tester.pumpAndSettle();
    expect(
      canvas.document.canvas.sheetsShown!.templates.first,
      SheetTemplate.lined,
    );
    await typeKeys(tester, 'l');
    expect(canvas.document.canvas.sheetsShown, isNull);
    expect(_layer(tester).isOpen, isTrue, reason: 'one is looking about');
    await press(tester, LogicalKeyboardKey.escape);
    await menu(tester, 'zl');
    expect(canvas.document.canvas.sheetsShown, isNotNull);
    expect(_layer(tester).isOpen, isFalse);
    expect(
      ProviderScope.containerOf(tester.element(find.byType(PageEditor)))
          .read(editorModeProvider),
      EditorMode.normal,
    );
  });
}
