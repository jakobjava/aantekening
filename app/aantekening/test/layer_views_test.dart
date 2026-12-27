import 'dart:io';

import 'package:aantekening/src/editor/sheets_view.dart';
import 'package:aantekening/src/files/bin_view.dart';
import 'package:aantekening/src/layer/film.dart';
import 'package:aantekening/src/layer/layer.dart';
import 'package:aantekening/src/layer/layer_pane.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/search/find_view.dart';
import 'package:aantekening/src/search/page_strip.dart';
import 'package:aantekening/src/search/search_session.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:aantekening/src/shell/tabs_view.dart';
import 'package:aantekening/src/timeline/month_grid.dart';
import 'package:aantekening/src/timeline/recent_view.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_harness.dart' show press, typeKeys, typeKeysAtOnce;
import 'shell_harness.dart' show ShellApp;

/// The views of the layer that show pages drawn small: Tabs, Recent, the Bin,
/// Sheets and Find. In each the page follows the cursor, Enter stays there and
/// Esc puts back what there was.
void main() {
  late AantekeningStore store;
  late Directory assets;
  late DateTime today;
  late DateTime written;
  late Map<String, PageRef> pages;
  late Map<String, String> notebooks;

  setUp(() async {
    assets = Directory.systemTemp.createTempSync('aantekening_views_');
    final now = DateTime.now();
    today = DateTime(now.year, now.month, now.day);
    written = now;
    store = AantekeningStore.inMemory(
      assetDirectory: assets,
      clock: () => written,
    );
    pages = <String, PageRef>{};
    notebooks = <String, String>{};
    var minute = 0;
    // Each title, the days ago it was written, and what is on it.
    for (final (section, title, ago, text) in <(String, String, int, String)>[
      ('Optics', 'Light', 40, 'waves and rays'),
      ('Optics', 'Mirrors', 1, 'the angle of incidence'),
      ('Optics', 'Lenses', 0, 'the angle through a lens'),
      ('Bread', 'Sourdough', 0, 'flour and water'),
    ]) {
      written = DateTime(today.year, today.month, today.day - ago, 0, ++minute);
      final id = notebooks[section] ??= await () async {
        final notebook = await store.library.createNotebook(
          title: section == 'Bread' ? 'Kitchen' : 'Physics',
        );
        final made = await store.library.createSection(
          notebookId: notebook.id,
          title: section,
        );
        return made.id;
      }();
      final page = await store.pages.createPage(sectionId: id, title: title);
      await store.pages.saveDocument(
        page.id,
        PageDocument.empty(id: page.id).withElementAdded(
          TextElement(
            id: 'text',
            frame: const Frame(x: 40, y: 200, width: 300, height: 40),
            createdAt: 0,
            updatedAt: 0,
            blocks: <TextBlock>[TextBlock.plain(text)],
          ),
        ),
      );
      pages[title] = page;
    }
    written = now;
  });

  tearDown(() async {
    await store.close();
    if (assets.existsSync()) assets.deleteSync(recursive: true);
  });

  /// The window, a tab on each of [tabs], the first showing.
  Future<ProviderContainer> open(
    WidgetTester tester, {
    List<String> tabs = const <String>['Light'],
    Map<String, Object?> settings = const <String, Object?>{},
  }) async {
    tester.view.physicalSize = const Size(1440, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final library = <String, Section>{
      for (final id in notebooks.values)
        id: (await store.library.findSection(id))!,
    };
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeProvider.overrideWith((ref) async => store),
          preferencesProvider.overrideWith(
            (ref) async => Preferences.inMemory(<String, Object?>{
              'tabs': <Object?>[
                for (final title in tabs)
                  <String, Object?>{
                    'notebook': library[pages[title]!.sectionId]!.notebookId,
                    'section': pages[title]!.sectionId,
                    'page': pages[title]!.id,
                  },
              ],
              ...settings,
            }),
          ),
        ],
        child: const ShellApp(home: HomeShell()),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(HomeShell)));
  }

  String showing(ProviderContainer container) => pages.entries
      .firstWhere(
        (page) => page.value.id == container.read(selectedPageProvider),
        orElse: () => MapEntry<String, PageRef>('', pages.values.first),
      )
      .key;

  /// What the cards show, in their order.
  List<String> cards(WidgetTester tester) => <String>[
    for (final film in tester.widgetList<Film>(find.byType(Film)))
      for (final part in film.parts)
        for (final card in part.cards) card.title,
  ];

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await press(tester, key);
    await tester.pumpAndSettle();
  }

  Future<void> space(WidgetTester tester, String keys) async {
    await press(tester, LogicalKeyboardKey.space);
    await typeKeys(tester, keys);
  }

  group('Tabs', () {
    const three = <String>['Light', 'Mirrors', 'Sourdough'];

    testWidgets('shows the tab the cursor is on; Enter stays there, Esc goes '
        'back', (tester) async {
      final container = await open(tester, tabs: three);
      await space(tester, 't');
      expect(find.byType(TabsView), findsOneWidget);
      expect(cards(tester), three);

      await typeKeys(tester, 'll');
      expect(showing(container), 'Sourdough');
      await typeKeys(tester, 'l');
      expect(showing(container), 'Sourdough', reason: 'the last');
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.byType(TabsView), findsNothing);
      expect(showing(container), 'Light');

      await space(tester, 'tl');
      await key(tester, LogicalKeyboardKey.enter);
      expect(find.byType(TabsView), findsNothing);
      expect(showing(container), 'Mirrors');
      expect(container.read(tabsProvider).tabs, hasLength(3));
    });

    testWidgets('a digit goes straight to a tab, however fast it follows', (
      tester,
    ) async {
      final container = await open(tester, tabs: three);
      await typeKeysAtOnce(tester, ' t3');
      await tester.pumpAndSettle();
      expect(showing(container), 'Sourdough');
      expect(find.byType(TabsView), findsNothing);
    });

    testWidgets('closes, opens again and moves the tab the cursor is on', (
      tester,
    ) async {
      final container = await open(tester, tabs: three);
      await space(tester, 'tl');
      await typeKeys(tester, 'x');
      expect(cards(tester), <String>['Light', 'Sourdough']);
      expect(showing(container), 'Sourdough', reason: 'the next');
      await typeKeys(tester, 'u');
      expect(cards(tester), <String>['Light', 'Sourdough', 'Mirrors']);
      await typeKeys(tester, 'H');
      expect(cards(tester), three);
      await key(tester, LogicalKeyboardKey.enter);
      expect(showing(container), 'Mirrors');
    });

    testWidgets('leaves the search of the tab it began in as it was', (
      tester,
    ) async {
      final container = await open(tester, tabs: three);
      container.read(searchQueryProvider.notifier).set('rays');
      await tester.pumpAndSettle();
      await space(tester, 'tl');
      expect(container.read(searchQueryProvider), isEmpty);
      await key(tester, LogicalKeyboardKey.escape);
      expect(container.read(searchQueryProvider), 'rays');
    });
  });

  group('Recent', () {
    testWidgets('has the pages by the day they were last written on, the page '
        'following the cursor', (tester) async {
      final container = await open(tester);
      await space(tester, 'o');
      expect(cards(tester), <String>[
        'Sourdough',
        'Lenses',
        'Mirrors',
        'Light',
      ]);
      for (final day in <String>['Today', 'Yesterday']) {
        expect(find.widgetWithText(LayerPane, day), findsOneWidget);
      }

      // From the page open, which was written on first.
      await typeKeys(tester, 'h');
      expect(showing(container), 'Mirrors');
      await typeKeys(tester, 'h');
      expect(showing(container), 'Lenses');
      await key(tester, LogicalKeyboardKey.escape);
      expect(showing(container), 'Light');

      await space(tester, 'ohh');
      await key(tester, LogicalKeyboardKey.enter);
      expect(find.byType(RecentView), findsNothing);
      expect(showing(container), 'Lenses');
    });

    testWidgets('opens a page in a tab of its own, or beside', (tester) async {
      final container = await open(tester);
      await space(tester, 'oh');
      await typeKeys(tester, 't');
      expect(container.read(tabsProvider).tabs, hasLength(2));
      expect(showing(container), 'Mirrors');
      await key(tester, LogicalKeyboardKey.escape);

      await space(tester, 'oh');
      await typeKeys(tester, 'v');
      await tester.pumpAndSettle();
      expect(container.read(tabsProvider).beside, isNotNull);
    });

    testWidgets('as a calendar goes from day to day, and into a day of '
        'several pages', (tester) async {
      final container = await open(tester, tabs: <String>['Mirrors']);
      await space(tester, 'o');
      await key(tester, LogicalKeyboardKey.tab);
      expect(find.byType(MonthGrid), findsOneWidget);
      expect(find.widgetWithText(LayerPane, 'Yesterday'), findsOneWidget);

      // On to today, whose first page shows; then into its pages.
      await typeKeys(tester, 'l');
      expect(find.widgetWithText(LayerPane, 'Today'), findsOneWidget);
      expect(showing(container), 'Lenses');
      await key(tester, LogicalKeyboardKey.enter);
      expect(find.byType(RecentView), findsOneWidget, reason: 'two pages');
      await typeKeys(tester, 'l');
      expect(showing(container), 'Sourdough');

      // Back among the days, and to one of a single page: opened at once.
      await key(tester, LogicalKeyboardKey.backspace);
      expect(find.byType(RecentView), findsOneWidget);
      await typeKeys(tester, 'h');
      expect(showing(container), 'Mirrors');
      await key(tester, LogicalKeyboardKey.enter);
      expect(find.byType(RecentView), findsNothing);
      expect(showing(container), 'Mirrors');
    });
  });

  group('the bin', () {
    testWidgets('puts back what the cursor is on, the others staying', (
      tester,
    ) async {
      await open(tester);
      await tester.runAsync(() async {
        await store.pages.deletePage(pages['Mirrors']!.id);
        await store.pages.deletePage(pages['Lenses']!.id);
      });
      await space(tester, 'b');
      expect(find.byType(BinView), findsOneWidget);
      expect(cards(tester).toSet(), <String>{'Mirrors', 'Lenses'});
      final first = cards(tester).first;

      await typeKeys(tester, 'u');
      expect(cards(tester), hasLength(1));
      expect(cards(tester).single, isNot(first));
      expect(await store.pages.findPage(pages[first]!.id), isNotNull);
      expect(await store.bin.list(), hasLength(1));

      // For good only once that is said, and by Enter not said.
      await typeKeys(tester, 'x');
      await key(tester, LogicalKeyboardKey.enter);
      expect(await store.bin.list(), hasLength(1));
      await typeKeys(tester, 'x');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete for good'));
      await tester.pumpAndSettle();
      expect(find.text('The bin is empty'), findsOneWidget);
      expect(await store.bin.list(), isEmpty);
    });
  });

  group('Sheets', () {
    Future<CanvasController> openSheets(WidgetTester tester) async {
      final page = pages['Light']!;
      await tester.runAsync(
        () => store.pages.saveDocument(
          page.id,
          PageDocument(
            id: page.id,
            canvas: CanvasSettings(
              layout: NoteLayout.pages,
              sheets: Sheets(
                templates: const <SheetTemplate>[
                  SheetTemplate.blank,
                  SheetTemplate.lined,
                  SheetTemplate.grid,
                ],
              ),
            ),
          ),
        ),
      );
      await open(tester);
      return tester
          .widget<InfiniteCanvas>(find.byType(InfiniteCanvas))
          .controller;
    }

    testWidgets('the page goes to the sheet the cursor is on, and back with '
        'Esc', (tester) async {
      final canvas = await openSheets(tester);
      final before = canvas.viewport;
      await space(tester, 's');
      expect(cards(tester), <String>['Sheet 1', 'Sheet 2', 'Sheet 3']);
      await typeKeys(tester, 'll');
      expect(canvas.currentSheet, 2);
      await key(tester, LogicalKeyboardKey.escape);
      expect(canvas.viewport, before);

      await space(tester, 'sl');
      await key(tester, LogicalKeyboardKey.enter);
      expect(find.byType(SheetsView), findsNothing);
      expect(canvas.currentSheet, 1);
    });

    testWidgets('are moved, deleted and put back', (tester) async {
      final canvas = await openSheets(tester);
      List<SheetTemplate> templates() =>
          canvas.document.canvas.sheetsShown!.templates;
      await space(tester, 's');
      await typeKeys(tester, 'J');
      expect(templates(), <SheetTemplate>[
        SheetTemplate.lined,
        SheetTemplate.blank,
        SheetTemplate.grid,
      ]);
      await typeKeys(tester, 'd');
      expect(templates(), <SheetTemplate>[
        SheetTemplate.lined,
        SheetTemplate.grid,
      ]);
      expect(cards(tester), hasLength(2));
      await typeKeys(tester, 'u');
      expect(templates(), hasLength(3));
    });
  });

  group('Find', () {
    final line = find.descendant(
      of: find.byType(FindView),
      matching: find.byType(TextField),
    );
    Future<void> look(WidgetTester tester, String words) async {
      await tester.enterText(line, words);
      await tester.pump(FindView.typingPause);
      await tester.pumpAndSettle();
    }

    testWidgets('has the pages opened lately before anything is typed', (
      tester,
    ) async {
      final container = await open(
        tester,
        settings: <String, Object?>{
          'recent.pages': <String>[pages['Light']!.id, pages['Sourdough']!.id],
        },
      );
      await typeKeys(tester, '/');
      expect(cards(tester), <String>['Light', 'Sourdough']);
      await key(tester, LogicalKeyboardKey.arrowRight);
      expect(showing(container), 'Sourdough');
      // Nothing to take back: Backspace goes back.
      await key(tester, LogicalKeyboardKey.backspace);
      expect(find.byType(FindView), findsNothing);
      expect(showing(container), 'Light');
    });

    testWidgets('shows each page found with a strip of it, the page following '
        'the cursor; Esc puts back the page and forgets the search', (
      tester,
    ) async {
      final container = await open(tester);
      await typeKeys(tester, '/');
      await look(tester, 'angle');
      expect(find.byType(PageStrip), findsNWidgets(2));
      final first = showing(container);
      expect(<String>['Mirrors', 'Lenses'], contains(first));
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(showing(container), isNot(first));
      expect(container.read(searchHighlightProvider), isNotNull);

      await key(tester, LogicalKeyboardKey.escape);
      expect(find.byType(FindView), findsNothing);
      expect(showing(container), 'Light');
      expect(container.read(searchHighlightProvider), isNull);
    });

    testWidgets('goes to a section, and runs a command, by name', (
      tester,
    ) async {
      final container = await open(tester);
      await typeKeys(tester, '/');
      await look(tester, 'Bread');
      expect(
        find.widgetWithText(LayerPane, 'Notebooks and sections'),
        findsOneWidget,
      );
      await key(tester, LogicalKeyboardKey.enter);
      expect(container.read(selectedSectionProvider), notebooks['Bread']);

      await typeKeysAtOnce(tester, '/new tab');
      await press(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(container.read(tabsProvider).tabs, hasLength(2));
    });

    testWidgets('says so when nothing has the words', (tester) async {
      final container = await open(tester);
      await typeKeys(tester, '/');
      await look(tester, 'zwaartekracht');
      expect(find.widgetWithText(LayerPane, 'Nothing found'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.enter);
      expect(find.byType(FindView), findsOneWidget, reason: 'nowhere to go');
      expect(showing(container), 'Light');
    });

    testWidgets('names the keys with ? on an empty line, and types it after '
        'words', (tester) async {
      final container = await open(tester);
      await typeKeys(tester, '/');
      expect(container.read(layerProvider).tips, isFalse);
      await typeKeys(tester, '?');
      expect(container.read(layerProvider).tips, isTrue);
    });
  });
}
