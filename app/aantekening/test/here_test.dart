import 'package:aantekening/src/commands/app_command.dart';
import 'package:aantekening/src/commands/shortcuts.dart';
import 'package:aantekening/src/editor/page_title.dart';
import 'package:aantekening/src/layer/bar_choices.dart';
import 'package:aantekening/src/layer/field_cursor.dart';
import 'package:aantekening/src/look/appearance.dart' show contrastBetween;
import 'package:aantekening/src/look/choices.dart' show Dot;
import 'package:aantekening/src/look/here.dart';
import 'package:aantekening/src/look/palette.dart';
import 'package:aantekening/src/look/thing_icons.dart';
import 'package:aantekening/src/modes/editor_mode.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/shell/status_line.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_harness.dart';

/// The page as a sheet, the bar at rest, and the colour of the notebook as the
/// mark of where one is (ADR 71).
void main() {
  late AantekeningStore store;
  setUp(() => store = AantekeningStore.inMemory());
  tearDown(() => store.close());

  const window = Size(1200, 800);
  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(HomeShell)));

  Future<void> open(WidgetTester tester, {BarSide side = BarSide.top}) =>
      openLongLibrary(
        tester,
        store,
        window,
        contents: (id) => PageDocument(
          id: id,
          elements: <NoteElement>[
            TextElement(
              id: 'box',
              frame: const Frame(x: 40, y: 200, width: 300, height: 60),
              createdAt: 0,
              updatedAt: 0,
              blocks: <TextBlock>[TextBlock.plain('Golven')],
            ),
          ],
        ),
        settings: <String, Object?>{'bar.side': side.name},
      );

  Future<void> run(WidgetTester tester, AppCommand command) async {
    container(tester).read(commandHandlersProvider).run(command);
    await tester.pumpAndSettle();
  }

  testWidgets('where one is has the colour of the notebook, whichever that '
      'is', (tester) async {
    await open(tester);
    final notebook = (await tester.runAsync(store.library.listNotebooks))!
        .firstWhere(
          (one) => one.id == container(tester).read(selectedNotebookProvider),
        );
    Color here() => tester.element(find.byType(StatusLine)).here;
    final mark = find.descendant(
      of: find.byType(PageTitle),
      matching: find.byType(TitleMark),
    );
    expect(here(), Here.seen(notebookColour(notebook)));
    expect(tester.widget<TitleMark>(mark).colour, notebookColour(notebook));

    final own = Palette.things.firstWhere(
      // Blue is also what there is where one is in no notebook.
      (colour) => colour != notebookColour(notebook) && colour != Palette.blue,
    );
    final page = (await tester.runAsync(() async {
      final other = await store.library.createNotebook(
        title: 'Keuken',
        color: own.toARGB32(),
      );
      final section = await store.library.createSection(
        notebookId: other.id,
        title: 'Brood',
      );
      return store.pages.createPage(sectionId: section.id, title: 'Zuurdesem');
    }))!;
    final section = (await tester.runAsync(
      () => store.library.findSection(page.sectionId),
    ))!;
    container(tester).read(libraryRevisionProvider.notifier).bump();
    await tester.pumpAndSettle();
    container(tester)
        .read(tabsProvider.notifier)
        .open(
          notebookId: section.notebookId,
          sectionId: section.id,
          pageId: page.id,
        );
    await tester.pumpAndSettle();
    expect(here(), Here.seen(own));
    expect(tester.widget<TitleMark>(mark).colour, own);
  });

  testWidgets('a colour too dark to be seen on the greys is lightened', (
    tester,
  ) async {
    for (final dark in <Color>[Colors.black, const Color(0xFF101A60)]) {
      expect(
        contrastBetween(Here.seen(dark), Palette.float),
        greaterThanOrEqualTo(2.5),
        reason: '$dark',
      );
    }
    for (final own in Palette.things) {
      expect(Here.seen(own), own, reason: 'the app\u2019s own as they are');
    }
  });

  testWidgets('the bar says little at rest: a dot for normal mode, and no '
      'zoom that is the actual size', (tester) async {
    await open(tester);
    Finder inBar(Finder what) =>
        find.descendant(of: find.byType(StatusLine), matching: what);
    expect(inBar(find.byType(Dot)), findsOneWidget);
    expect(inBar(find.text('Normal')), findsNothing);
    expect(inBar(find.bySemanticsLabel('Normal mode')), findsOneWidget);
    expect(inBar(find.textContaining('%')), findsNothing);

    await run(tester, AppCommand.zoomIn);
    expect(inBar(find.textContaining('%')), findsOneWidget);
    await tester.tap(inBar(find.textContaining('%')));
    await tester.pumpAndSettle();
    expect(inBar(find.textContaining('%')), findsNothing);
  });

  for (final side in BarSide.values) {
    testWidgets('a bar at the ${side.name} has the colour of the mode along '
        'the edge of the window, and none in normal mode', (tester) async {
      await open(tester, side: side);
      final line = find.descendant(
        of: find.descendant(
          of: find.byType(StatusLine),
          matching: find.byType(AnimatedFractionallySizedBox),
        ),
        matching: find.byType(ColoredBox),
      );
      expect(tester.getSize(line).isEmpty, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyD, character: 'd');
      await tester.pumpAndSettle();
      expect(container(tester).read(editorModeProvider), EditorMode.draw);
      expect(tester.widget<ColoredBox>(line).color, EditorMode.draw.colour);
      const edge = 3.0;
      expect(tester.getRect(line), switch (side) {
        BarSide.top => Rect.fromLTWH(0, 0, window.width, edge),
        BarSide.bottom => Rect.fromLTWH(
          0,
          window.height - edge,
          window.width,
          edge,
        ),
        BarSide.left => Rect.fromLTWH(0, 0, edge, window.height),
        BarSide.right => Rect.fromLTWH(
          window.width - edge,
          0,
          edge,
          window.height,
        ),
      });

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tester.getSize(line).isEmpty, isTrue);
    });

    testWidgets('beside a bar at the ${side.name}, the page goes to the three '
        'other edges of the window', (tester) async {
      await open(tester, side: side);
      final bar = tester.getRect(find.byType(StatusLine));
      expect(tester.getRect(find.byType(InfiniteCanvas)), switch (side) {
        BarSide.top => Rect.fromLTRB(0, bar.bottom, 1200, 800),
        BarSide.bottom => Rect.fromLTRB(0, 0, 1200, bar.top),
        BarSide.left => Rect.fromLTRB(bar.right, 0, 1200, 800),
        BarSide.right => Rect.fromLTRB(0, 0, bar.left, 800),
      });
    });
  }

  testWidgets('the band goes to the tab showing', (tester) async {
    await open(tester);
    FieldCursor band() => tester
        .widget<CursorField>(
          find.descendant(
            of: find.byType(StatusLine),
            matching: find.byType(CursorField),
          ),
        )
        .cursor;
    final first = band().at;
    await run(tester, AppCommand.newTab);
    expect(band().at, isNot(first));
    await run(tester, AppCommand.closeTab);
    expect(band().at, first);
  });

  testWidgets('a page has one edge down its left: the title, the stroke before '
      'its date and the words of a box laid there', (tester) async {
    await open(tester);
    final title = tester.getRect(
      find.descendant(
        of: find.byType(PageTitle),
        matching: find.byType(EditableText),
      ),
    );
    final mark = tester.getRect(find.byType(TitleMark));
    final words = tester.getRect(
      find.descendant(
        of: find.byType(InfiniteCanvas),
        matching: find.text('Golven', findRichText: true),
      ),
    );
    expect(mark.left, title.left);
    expect(words.left, closeTo(title.left, 0.5));
  });
}
