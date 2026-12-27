import 'dart:io';

import 'package:aantekening/src/editor/text/text_box_editor.dart';
import 'package:aantekening/src/files/notes_location.dart';
import 'package:aantekening/src/library/library_view.dart';
import 'package:aantekening/src/look/motion.dart';
import 'package:aantekening/src/look/palette.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/look/thing_icons.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/reading/find_notes.dart';
import 'package:aantekening/src/reading/page_outline.dart';
import 'package:aantekening/src/reading/page_reader.dart';
import 'package:aantekening/src/reading/reading.dart';
import 'package:aantekening/src/reading/reading_library.dart';
import 'package:aantekening/src/reading/reading_shell.dart';
import 'package:aantekening/src/settings/about_settings.dart';
import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart' hide TableCell;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'shell_harness.dart' show windowKey;

TextElement _box(
  String id,
  List<TextBlock> blocks, {
  double x = 40,
  double y = 120,
  double width = 500,
  double height = 200,
}) => TextElement(
  id: id,
  frame: Frame(x: x, y: y, width: width, height: height),
  createdAt: 0,
  updatedAt: 0,
  blocks: blocks,
);

TextBlock _heading(String words, [int level = 1]) => TextBlock(
  kind: switch (level) {
    1 => TextBlockKind.heading1,
    2 => TextBlockKind.heading2,
    _ => TextBlockKind.heading3,
  },
  runs: <TextRun>[TextRun(words)],
);

PageDocument _pageOf(String id, List<NoteElement> elements) =>
    PageDocument(id: id, elements: elements);

/// The notes read on a phone (ADR 65).
void main() {
  group("a page's contents", () {
    test('are its headings and the pages of its PDFs, down the page', () {
      final outline = outlineOf(
        _pageOf('p', <NoteElement>[
          _box('low', <TextBlock>[_heading('Exercises')], y: 3000),
          const PdfElement(
            id: 'pdf',
            frame: Frame(x: 0, y: 1000, width: 700, height: 900),
            createdAt: 0,
            updatedAt: 0,
            assetId: 'lecture',
            pageIndex: 4,
          ),
          _box('high', <TextBlock>[
            _heading('Waves'),
            TextBlock.plain('Something about them.'),
            _heading('Standing', 2),
            _heading('  '),
          ]),
        ]),
      );
      expect(
        <Object?>[for (final entry in outline) entry.pdfPage ?? entry.title],
        <Object?>['Waves', 'Standing', 4, 'Exercises'],
      );
      expect(outline[1].level, 1);
      expect(outline[1].block, 2);
    });

    test('its words are copied plain, formulas as LaTeX, cells by tabs', () {
      expect(
        wordsOf(const <TextBlock>[
          TextBlock(
            runs: <TextRun>[
              TextRun('Force '),
              TextRun.math('F = ma', MathMode.latex),
            ],
          ),
          TextBlock(cell: TableCell(0, 0), runs: <TextRun>[TextRun('a')]),
          TextBlock(cell: TableCell(0, 1), runs: <TextRun>[TextRun('b')]),
          TextBlock(cell: TableCell(1, 0), runs: <TextRun>[TextRun('c')]),
        ]),
        'Force \$F = ma\$\na\tb\nc',
      );
    });
  });

  test('the notes are found wherever a sync app put them', () async {
    final root = Directory.systemTemp.createTempSync('aantekening_find_');
    addTearDown(() => root.deleteSync(recursive: true));
    final notes = p.join(root.path, 'OneDrive', 'school', 'aantekening');
    final hidden = p.join(root.path, '.trash', 'aantekening');
    for (final folder in <String>[notes, hidden]) {
      final store = await AantekeningStore.open(
        notesFolder: folder,
        indexFolder: p.join(root.path, 'Android', 'index'),
        automatic: false,
      );
      await store.close();
    }
    Directory(p.join(root.path, 'Pictures')).createSync();
    expect(notesFoldersIn(root.path), <String>[notes]);
    expect(notesFoldersIn(p.join(root.path, 'nowhere')), isEmpty);
  });

  test(
    'the app opens the notes only to read, its index in its own folder',
    () async {
      final root = Directory.systemTemp.createTempSync('aantekening_open_');
      addTearDown(() => root.deleteSync(recursive: true));
      final notes = p.join(root.path, 'synced', 'notes');
      final writing = await AantekeningStore.open(
        notesFolder: notes,
        indexFolder: p.join(root.path, 'computer'),
        automatic: false,
      );
      await writing.library.createNotebook(title: 'Physics');
      await writing.close();

      final support = p.join(root.path, 'phone');
      final container = ProviderContainer(
        overrides: [
          readingProvider.overrideWithValue(true),
          supportFolderProvider.overrideWith((ref) async => support),
          preferencesProvider.overrideWith(
            (ref) async =>
                Preferences.inMemory(<String, Object?>{notesFolderKey: notes}),
          ),
        ],
      );
      final store = await container.read(storeProvider.future);
      expect(store.mirror!.reading, isTrue);
      expect((await store.library.listNotebooks()).single.title, 'Physics');
      expect(
        Directory(p.join(root.path, 'synced')).listSync().single.path,
        notes,
      );
      expect(Directory(support).existsSync(), isTrue);
      container.dispose();
      // Closed as it is let go of, before its folder is deleted.
      await store.close();
    },
  );

  testWidgets('with no notes yet, those found are offered and opened', (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync('aantekening_offer_');
    addTearDown(() => root.deleteSync(recursive: true));
    final notes = p.join(root.path, 'OneDrive', 'notes');
    await tester.runAsync(() async {
      final store = await AantekeningStore.open(
        notesFolder: notes,
        indexFolder: p.join(root.path, 'Android'),
        automatic: false,
      );
      await store.close();
    });
    final preferences = Preferences.inMemory();
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          readingProvider.overrideWithValue(true),
          notesSearchedProvider.overrideWithValue(root.path),
          storeProvider.overrideWith(
            (ref) => Future<AantekeningStore>.error(
              const NotesFolderMissing('nowhere'),
            ),
          ),
          preferencesProvider.overrideWith((ref) async => preferences),
        ],
        child: MaterialApp(theme: AppTheme.phone(), home: const ReadingShell()),
      ),
    );
    // The looking is done on an isolate of its own, in real time.
    final offered = find.text(p.join('OneDrive', 'notes'));
    for (var i = 0; i < 100 && offered.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.tap(offered);
    await tester.pump();
    expect(preferences[notesFolderKey], notes);
  });

  group('the window', () {
    late Directory assets;
    late AantekeningStore store;
    late Preferences preferences;
    late String notebook;
    late String section;
    late String waves;
    late String forces;

    setUp(() async {
      assets = Directory.systemTemp.createTempSync('aantekening_reading_');
      store = AantekeningStore.inMemory(assetDirectory: assets);
      notebook = (await store.library.createNotebook(title: 'Physics')).id;
      section = (await store.library.createSection(
        notebookId: notebook,
        title: 'Lectures',
      )).id;
      forces = (await store.pages.createPage(
        sectionId: section,
        title: 'Forces',
      )).id;
      waves = (await store.pages.createPage(
        sectionId: section,
        title: 'Waves',
      )).id;
      await store.pages.saveDocument(
        forces,
        _pageOf(forces, <NoteElement>[
          _box('f', <TextBlock>[TextBlock.plain('Newton and his apple')]),
        ]),
      );
      await store.pages.saveDocument(
        waves,
        _pageOf(waves, <NoteElement>[
          _box('w', <TextBlock>[
            TextBlock(
              runs: <TextRun>[
                TextRun(
                  'See the page on forces',
                  TextMarks(link: NoteLink.page(forces).toString()),
                ),
              ],
            ),
          ]),
          _box('far', <TextBlock>[
            _heading('Standing waves'),
            TextBlock.plain('A string held at both ends'),
          ], y: 4000),
          _box('last', <TextBlock>[TextBlock.plain('The end')], y: 9000),
          _box(
            'aside',
            <TextBlock>[TextBlock.plain('In the margin')],
            x: 1300,
            y: 600,
            width: 200,
          ),
        ]),
      );
      await store.chats.saveChat(
        ChatRef(
          id: Ulid.generate(),
          agent: 'claudeCode',
          title: 'About waves',
          createdAt: 1,
          updatedAt: 1,
          notes: ChatNotes(read: <String>[waves]),
        ),
        TranscriptJson.encode(
          const Transcript()
              .asked('What is a standing wave?', at: 1)
              .told(const AgentText('Two waves running against each other.')),
        ),
      );
      preferences = Preferences.inMemory();
    });

    tearDown(() async {
      await store.close();
      if (assets.existsSync()) assets.deleteSync(recursive: true);
    });

    Future<void> open(
      WidgetTester tester, {
      String? page,
      Size size = const Size(412, 900),
    }) async {
      if (page != null) {
        await preferences.set('tabs', <Object?>[
          <String, Object?>{
            'notebook': notebook,
            'section': section,
            'page': page,
          },
        ]);
      }
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: windowKey,
          child: ProviderScope(
            retry: (_, _) => null,
            overrides: [
              readingProvider.overrideWithValue(true),
              storeProvider.overrideWith((ref) async => store),
              preferencesProvider.overrideWith((ref) async => preferences),
            ],
            // The app waits for the preferences before it shows its window.
            child: Consumer(
              builder: (context, ref, _) =>
                  ref.watch(preferencesProvider).isLoading
                  ? const SizedBox()
                  : MaterialApp(
                      debugShowCheckedModeBanner: false,
                      theme: AppTheme.phone(),
                      home: const ReadingShell(),
                    ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    PageReaderState reader(WidgetTester tester) =>
        tester.state<PageReaderState>(find.byType(PageReader));

    Future<void> back(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    testWidgets('opens at the library, and goes down it and back up', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Physics'));
      await tester.pumpAndSettle();
      expect(find.text('Waves'), findsNothing);
      await tester.tap(find.text('Lectures'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(LibraryRowView, 'Waves'));
      await tester.pumpAndSettle();
      expect(find.byType(PageReader), findsOneWidget);

      await back(tester);
      expect(find.byType(ReadingNotebookView), findsOneWidget);
      await back(tester);
      expect(find.byType(ReadingShelfView), findsOneWidget);
    });

    testWidgets('each thing has its icon, and its name beside it', (
      tester,
    ) async {
      await open(tester);
      final row = find.widgetWithText(LibraryRowView, 'Physics');
      final icon = tester.widget<ThingIcon>(
        find.descendant(of: row, matching: find.byType(ThingIcon)),
      );
      expect(icon.thing, Thing.notebook);
      expect(
        tester.getTopLeft(find.text('Physics')).dx -
            tester.getTopLeft(find.byWidget(icon)).dx,
        Sizes.touchIconRoom,
      );
    });

    testWidgets('it says beneath the notebooks what it is made with', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('What the app is made with …'));
      await tester.pumpAndSettle();
      for (final paragraph in madeWith()) {
        expect(find.text(paragraph), findsOneWidget);
      }
    });

    testWidgets('every row is as tall as a finger needs', (tester) async {
      await preferences.set('library.unfolded', <Object?>[section]);
      await open(tester);
      await tester.tap(find.text('Physics'));
      await tester.pumpAndSettle();
      for (final row in tester.widgetList(find.byType(LibraryRowView))) {
        expect(
          tester.getSize(find.byWidget(row)).height,
          greaterThanOrEqualTo(Sizes.touchRow),
        );
      }
    });

    testWidgets('a page opens as wide as the screen, a wide one not all', (
      tester,
    ) async {
      await open(tester, page: waves);
      final view = reader(tester).controller;
      expect(412 / view.viewport.zoom, closeTo(800, 1));
      expect(view.viewport.origin.dy, 0 + view.confinedTo!.top);

      // Two fingers show all of its width, and no more.
      final one = await tester.startGesture(const Offset(20, 400));
      final two = await tester.startGesture(
        const Offset(390, 400),
        pointer: 77,
      );
      for (var i = 0; i < 17; i++) {
        await one.moveBy(const Offset(10, 0));
        await two.moveBy(const Offset(-10, 0));
      }
      await one.up();
      await two.up();
      await tester.pumpAndSettle();
      expect(412 / view.viewport.zoom, closeTo(view.confinedTo!.width, 1));
    });

    testWidgets('a scroll puts the foot line away, and a tap brings it back', (
      tester,
    ) async {
      await open(tester, page: waves);
      expect(find.text('Contents').hitTestable(), findsOneWidget);
      await tester.dragFrom(const Offset(200, 600), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('Contents').hitTestable(), findsNothing);
      await tester.tapAt(const Offset(300, 500));
      await tester.pumpAndSettle();
      expect(find.text('Contents').hitTestable(), findsOneWidget);
    });

    testWidgets('zooming leaves the foot line as it is, wherever on the page', (
      tester,
    ) async {
      await open(tester, page: waves);
      final view = reader(tester).controller;
      // Two fingers, [apart] at first, moved together or away by [by] each,
      // and both down the screen by [down].
      Future<void> pinch(double apart, double by, {double down = 0}) async {
        final one = await tester.startGesture(Offset(200, 450 - apart / 2));
        final two = await tester.startGesture(
          Offset(200, 450 + apart / 2),
          pointer: 77,
        );
        for (var i = 0; i < 10; i++) {
          await one.moveBy(Offset(0, (down - by) / 10));
          await two.moveBy(Offset(0, (down + by) / 10));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await one.up();
        await two.up();
        await tester.pumpAndSettle();
      }

      final before = view.viewport.zoom;
      await pinch(200, 100);
      expect(view.viewport.zoom, greaterThan(before * 1.5));
      expect(
        find.text('Contents').hitTestable(),
        findsOneWidget,
        reason: 'zoomed in',
      );
      await pinch(400, -150);
      expect(view.viewport.zoom, lessThan(before * 1.1));
      expect(
        find.text('Contents').hitTestable(),
        findsOneWidget,
        reason: 'out, at the top',
      );
      await pinch(400, -150, down: -200);
      expect(
        find.text('Contents').hitTestable(),
        findsOneWidget,
        reason: 'out, moving up',
      );

      // Put away far down the page, it stays away.
      reader(tester).goTo(
        const OutlineEntry(elementId: 'far', bounds: Aabb(0, 4000, 500, 4100)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Contents').hitTestable(), findsNothing);
      await pinch(200, 100);
      await pinch(400, -150);
      expect(
        find.text('Contents').hitTestable(),
        findsNothing,
        reason: 'put away before',
      );
    });

    testWidgets('pulled past its top, a page keeps the foot line', (
      tester,
    ) async {
      await open(tester, page: forces);
      await tester.dragFrom(const Offset(200, 300), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.text('Contents').hitTestable(), findsOneWidget);
      // Put away by a tap on a page too short to scroll, it comes back by
      // another.
      await tester.tapAt(const Offset(300, 600));
      await tester.pumpAndSettle();
      expect(find.text('Contents').hitTestable(), findsNothing);
      await tester.tapAt(const Offset(300, 600));
      await tester.pumpAndSettle();
      expect(find.text('Contents').hitTestable(), findsOneWidget);
    });

    testWidgets('zoomed in, a tap fits the page to the width again', (
      tester,
    ) async {
      await open(tester, page: forces);
      final view = reader(tester).controller;
      final before = view.viewport.zoom;
      view.zoomBy(2, const Offset(200, 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contents'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fit it to the width'));
      await tester.pumpAndSettle();
      expect(view.viewport.zoom, closeTo(before, 0.001));
    });

    testWidgets('what a long press copies can be reached by tapping', (
      tester,
    ) async {
      await open(tester, page: forces);
      await tester.tap(find.text('Contents'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy the words in view …'));
      await tester.pumpAndSettle();
      expect(find.text('Newton and his apple'), findsOneWidget);
      expect(find.text('Copy it all'), findsOneWidget);
    });

    testWidgets('what is said stays until something else is done', (
      tester,
    ) async {
      await open(tester, page: forces);
      tester.element(find.byType(PageReader)).say('The link leads nowhere');
      await tester.pump();
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('The link leads nowhere'), findsOneWidget);
      await tester.tapAt(const Offset(300, 600));
      await tester.pumpAndSettle();
      expect(find.text('The link leads nowhere'), findsNothing);
    });

    testWidgets('a tablet shows the library beside the page', (tester) async {
      await open(tester, page: waves, size: const Size(1000, 800));
      expect(find.byType(ReadingNotebookView), findsOneWidget);
      expect(tester.getSize(find.byType(PageReader)).width, 1000 - 360);
      await tester.tap(find.text('Recent'));
      await tester.pumpAndSettle();
      expect(find.byType(ReadingRecentView), findsOneWidget);
      expect(find.byType(PageReader), findsOneWidget);
    });

    testWidgets('a page is found again where it was left, however wide the '
        'screen', (tester) async {
      await open(tester, page: waves);
      await tester.dragFrom(const Offset(200, 700), const Offset(0, -500));
      await tester.pumpAndSettle();
      final left = reader(tester).controller.viewport;
      await tester.tap(find.byType(PageReader));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      expect(find.byType(PageReader), findsNothing);
      await tester.tap(find.text('Page'));
      await tester.pumpAndSettle();
      final again = reader(tester).controller.viewport;
      expect(again.origin.dy, closeTo(left.origin.dy, 1));
      expect(again.zoom, closeTo(left.zoom, 0.001));

      // Turned on its side, the same place, larger.
      tester.view.physicalSize = const Size(900, 412);
      await tester.pumpAndSettle();
      final turned = reader(tester).controller.viewport;
      expect(turned.origin.dy, closeTo(left.origin.dy, 1));
      expect(turned.zoom, closeTo(left.zoom * 900 / 412, 0.01));
    });

    testWidgets('a tap follows a link to another page, and back returns', (
      tester,
    ) async {
      await open(tester, page: waves);
      final at = tester.getTopLeft(find.byType(TextBoxEditor).first);
      await tester.tapAt(at + const Offset(30, 14));
      await tester.pumpAndSettle();
      expect(reader(tester).widget.pageId, forces);
      await back(tester);
      expect(reader(tester).widget.pageId, waves);
    });

    testWidgets('the contents go to a heading far down the page', (
      tester,
    ) async {
      await open(tester, page: waves);
      await tester.tap(find.text('Contents'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ReadingRow, 'Standing waves'));
      await tester.pumpAndSettle();
      final top = reader(tester).controller.viewport.origin.dy;
      expect(top, inInclusiveRange(3900, 4010));
    });

    testWidgets('a long press shows the words to copy', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        },
      );
      await open(tester, page: forces);
      final view = reader(tester).controller.viewport;
      await tester.longPressAt(view.toScreen(const Offset(120, 135)));
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsOneWidget);
      await tester.tap(find.text('Copy it all'));
      await tester.pumpAndSettle();
      expect(copied, 'Newton and his apple');
      expect(find.byType(SelectableText), findsNothing);
    });

    testWidgets('words are found in pages and chats, and marked on the page', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'string');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ReadingRow, 'Waves'));
      await tester.pumpAndSettle();
      // Brought into view, far down.
      final view = reader(tester).controller.viewport;
      expect(
        view.toScreen(const Offset(100, 4050)).dy,
        inInclusiveRange(0, 900),
      );

      await back(tester);
      await tester.enterText(find.byType(TextField), 'standing wave');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ReadingRow, 'About waves'), findsOneWidget);
    });

    testWidgets('a chat is read, and cannot be gone on with', (tester) async {
      await preferences.set('library.unfolded', <Object?>[section]);
      await open(tester);
      await tester.tap(find.text('Physics'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(LibraryRowView, 'About waves'));
      await tester.pumpAndSettle();
      expect(find.text('What is a standing wave?'), findsOneWidget);
      expect(
        find.textContaining('Two waves running', findRichText: true),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      await back(tester);
      expect(find.byType(ReadingNotebookView), findsOneWidget);
    });

    testWidgets('nothing read is written', (tester) async {
      final before = await store.pages.loadDocument(waves);
      await open(tester, page: waves);
      await tester.dragFrom(const Offset(200, 300), const Offset(30, -200));
      await tester.pumpAndSettle();
      await tester.longPressAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      expect(
        (await store.pages.loadDocument(waves))!.encode(),
        before!.encode(),
      );
    });

    testWidgets('it fits a small phone with large words', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await preferences.set('library.unfolded', <Object?>[section]);
      await open(tester, page: waves, size: const Size(330, 600));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await back(tester);
      await tester.tap(find.text('Recent'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
