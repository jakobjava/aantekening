import 'package:aantekening/src/commands/app_command.dart';
import 'package:aantekening/src/commands/shortcuts.dart';
import 'package:aantekening/src/layer/bar_choices.dart';
import 'package:aantekening/src/layer/field_cursor.dart';
import 'package:aantekening/src/layer/key_tips.dart';
import 'package:aantekening/src/layer/keys_view.dart';
import 'package:aantekening/src/layer/layer.dart';
import 'package:aantekening/src/layer/layer_pane.dart';
import 'package:aantekening/src/layer/layer_path.dart';
import 'package:aantekening/src/layer/menu_sights.dart';
import 'package:aantekening/src/look/line_icon.dart';
import 'package:aantekening/src/modes/key_catch.dart';
import 'package:aantekening/src/modes/mode_keys.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/shell/status_line.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_harness.dart';

const Size _window = Size(1440, 860);

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(HomeShell)));

LayerState _layer(WidgetTester tester) =>
    _container(tester).read(layerProvider);

Future<void> _press(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
  for (final key in keys) {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }
}

/// The page, as large as it shows: the sheet the canvas is on.
Rect _page(WidgetTester tester) => tester.getRect(find.byType(InfiniteCanvas));

/// The name of what the cursor is on in the layer.
String _at(WidgetTester tester) => tester
    .widgetList<CursorSpot>(find.byType(CursorSpot))
    .firstWhere(
      (spot) => (_layer(tester).places.last as KeysPlace).cursor.at == spot.id,
    )
    .id;

void main() {
  late AantekeningStore store;
  setUp(() => store = AantekeningStore.inMemory());
  tearDown(() => store.close());

  Future<void> open(
    WidgetTester tester, {
    BarSide side = BarSide.top,
    PageGives? gives,
    KeyTips tips = KeyTips.asked,
  }) => openLongLibrary(
    tester,
    store,
    _window,
    settings: <String, Object?>{
      'bar.side': side.name,
      if (gives != null) 'layer.page': gives.name,
      'layer.tips': tips.name,
    },
  );

  group('the page', () {
    for (final (side, moved) in <(BarSide, bool Function(Rect, Rect))>[
      (BarSide.top, (from, to) => to.top > from.top && to.left == from.left),
      (BarSide.bottom, (from, to) => to.top < from.top),
      (BarSide.left, (from, to) => to.left > from.left && to.top == from.top),
      (BarSide.right, (from, to) => to.left < from.left),
    ]) {
      testWidgets('moves along away from a bar at the ${side.name}, and is '
          'laid out no other for it', (tester) async {
        await open(tester, side: side, gives: PageGives.moves);
        final bar = tester.getRect(find.byType(StatusLine));
        final before = _page(tester);
        await _press(tester, <LogicalKeyboardKey>[LogicalKeyboardKey.space]);
        expect(moved(before, _page(tester)), isTrue);
        expect(_page(tester).size, before.size);
        expect(tester.getRect(find.byType(StatusLine)), bar);

        await _press(tester, <LogicalKeyboardKey>[LogicalKeyboardKey.escape]);
        expect(_page(tester), before);
        expect(find.byType(LayerKey), findsNothing);
        expect(KeyCatch.active, isFalse);
      });

      testWidgets('stays in place beside a bar at the ${side.name}, if that '
          'is chosen', (tester) async {
        await open(tester, side: side, gives: PageGives.stays);
        final before = _page(tester);
        await _press(tester, <LogicalKeyboardKey>[LogicalKeyboardKey.space]);
        expect(find.byType(LayerKey), findsWidgets);
        expect(_page(tester), before);
      });
    }

    testWidgets('does by itself what is best where the bar is', (tester) async {
      await open(tester);
      final container = _container(tester);
      expect(container.read(pageGivesProvider), PageGives.moves);
      container.read(barSideProvider.notifier).choose(BarSide.bottom);
      await tester.pumpAndSettle();
      expect(container.read(pageGivesProvider), PageGives.stays);
      container.read(pageGivesProvider.notifier).choose(PageGives.moves);
      expect(container.read(pageGivesProvider), PageGives.moves);
    });

    testWidgets('pressed, takes the layer away and nothing more', (
      tester,
    ) async {
      await open(tester);
      final canvas = tester
          .widget<InfiniteCanvas>(find.byType(InfiniteCanvas))
          .controller;
      canvas.select(canvas.document.elements.single.id);
      await _press(tester, <LogicalKeyboardKey>[LogicalKeyboardKey.space]);
      await tester.tapAt(_window.bottomRight(const Offset(-200, -60)));
      await tester.pumpAndSettle();
      expect(_layer(tester).isOpen, isFalse);
      expect(canvas.selection, isNotEmpty, reason: 'still picked');
    });
  });

  testWidgets('names each place on the way, in the bar, and goes back to one '
      'clicked', (tester) async {
    await open(tester);
    final container = _container(tester);
    Finder onWay(String name) =>
        find.descendant(of: find.byType(LayerPath), matching: find.text(name));
    await _press(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.keyM,
      LogicalKeyboardKey.keyF,
    ]);
    for (final name in <String>['Space', 'Formulas', 'Fraction']) {
      expect(onWay(name), findsOneWidget, reason: name);
    }
    await tester.tap(onWay('Formulas'));
    await tester.pumpAndSettle();
    expect(container.read(layerProvider).places.last.title, 'Formulas');
    await _press(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.backspace,
      LogicalKeyboardKey.backspace,
    ]);
    expect(_layer(tester).isOpen, isFalse, reason: 'back past the first');
  });

  testWidgets('h, j, k and l go to what stands beside, Enter opens it, and '
      'the menu opens where one was', (tester) async {
    await open(tester);
    await _press(tester, <LogicalKeyboardKey>[LogicalKeyboardKey.space]);
    expect(_at(tester), 'p');
    await _press(tester, <LogicalKeyboardKey>[LogicalKeyboardKey.keyL]);
    expect(_at(tester), 'o');
    await _press(tester, <LogicalKeyboardKey>[LogicalKeyboardKey.keyL]);
    final page = _at(tester);
    expect(page, 'm', reason: 'the row of This page beside it');
    await _press(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.keyJ,
      LogicalKeyboardKey.keyK,
    ]);
    expect(_at(tester), page);
    await _press(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.keyL,
      LogicalKeyboardKey.keyK,
      LogicalKeyboardKey.keyK,
      LogicalKeyboardKey.keyK,
    ]);
    expect(_at(tester), 'g', reason: 'and no further');
    await _press(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.keyJ,
      LogicalKeyboardKey.keyJ,
      LogicalKeyboardKey.enter,
    ]);
    expect(_layer(tester).places.last.title, 'Window');

    await _press(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.space,
    ]);
    expect(_at(tester), 'w');

    // Gone on from by its letter, it is where one comes back to as well.
    await _press(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.keyD,
      LogicalKeyboardKey.backspace,
    ]);
    expect(_at(tester), 'd');
  });

  testWidgets('names its keys once ? is pressed, or always', (tester) async {
    await open(tester);
    await _press(tester, <LogicalKeyboardKey>[LogicalKeyboardKey.space]);
    expect(find.byType(KeyCap), findsNothing);
    Future<void> tips() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
      await tester.pumpAndSettle();
    }

    final at = _at(tester);
    await tips();
    expect(_at(tester), at, reason: 'the cursor stays where it was');
    expect(find.widgetWithText(KeyCap, 'p'), findsOneWidget);
    expect(find.byType(TipsFoot), findsOneWidget);
    await tips();
    expect(find.byType(KeyCap), findsNothing);
    await tips();
    await _press(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.space,
    ]);
    expect(find.byType(KeyCap), findsNothing, reason: 'until it closes');

    _container(tester).read(keyTipsProvider.notifier).choose(KeyTips.always);
    await tester.pumpAndSettle();
    expect(find.byType(KeyCap), findsWidgets);
  });

  testWidgets('a row shows the whole of its name before anything about it', (
    tester,
  ) async {
    final cursor = FieldCursor();
    addTearDown(cursor.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 230,
            child: CursorField(
              cursor: cursor,
              child: LayerRow(
                action: KeyAction(
                  'n',
                  'A new page',
                  run: () {},
                  icon: LineIcon.insert,
                  note: const Said('in a section with a long name'),
                ),
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    );
    RenderParagraph words(String text) =>
        tester.renderObject<RenderParagraph>(find.text(text));
    expect(words('A new page').didExceedMaxLines, isFalse);
    expect(words('in a section with a long name').didExceedMaxLines, isTrue);
  });

  testWidgets('a shortcut runs, the layer out of its way', (tester) async {
    await open(tester);
    final container = _container(tester);
    await _press(tester, <LogicalKeyboardKey>[LogicalKeyboardKey.space]);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(_layer(tester).isOpen, isFalse);
    expect(container.read(tabsProvider).tabs, hasLength(2));
  });

  testWidgets('on a bar that stands upright, each tab is its page drawn small, '
      'its name under it and nothing turned', (tester) async {
    await open(tester, side: BarSide.left);
    final bar = tester.getRect(find.byType(StatusLine));
    expect(bar.width, StatusLine.width);
    expect(bar.height, _window.height);
    expect(
      find.descendant(
        of: find.byType(StatusLine),
        matching: find.byType(RotatedBox),
      ),
      findsNothing,
    );
    _container(tester).read(commandHandlersProvider).run(AppCommand.newTab);
    await tester.pumpAndSettle();
    expect(_container(tester).read(tabsProvider).active, 1);
    await tester.tap(
      find.descendant(
        of: find.byType(StatusLine),
        matching: find.textContaining('Een'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_container(tester).read(tabsProvider).active, 0);
  });

  testWidgets('panes that do not fit side by side go in more rows, as even as '
      'can be', (tester) async {
    Future<List<int>> rowsAt(double width) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: PaneRows(
                panes: <({Widget pane, double share, double least})>[
                  for (var i = 0; i < 4; i++)
                    (
                      pane: SizedBox(key: ValueKey<int>(i), height: 40),
                      share: 1,
                      least: 200,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      final tops = <double, int>{};
      for (var i = 0; i < 4; i++) {
        final top = tester.getTopLeft(find.byKey(ValueKey<int>(i))).dy;
        tops[top] = (tops[top] ?? 0) + 1;
      }
      return tops.values.toList();
    }

    expect(await rowsAt(780), <int>[4 - 2, 2]);
    expect(await rowsAt(300), <int>[1, 1, 1, 1]);
  });
}
