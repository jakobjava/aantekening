import 'dart:io';

import 'package:aantekening/src/editor/page_editor.dart';
import 'package:aantekening/src/layer/layer_path.dart';
import 'package:aantekening/src/library/library_contents.dart';
import 'package:aantekening/src/library/library_pane.dart';
import 'package:aantekening/src/library/library_rows.dart';
import 'package:aantekening/src/library/library_view.dart';
import 'package:aantekening/src/look/panel_dialog.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/shell/picker.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_harness.dart' show pressChord;

final DateTime _now = DateTime(2026, 12, 17, 15);

PageRef _page(String id, String sectionId, {DateTime? at}) => PageRef(
  id: id,
  sectionId: sectionId,
  title: id,
  position: 0,
  createdAt: (at ?? _now).millisecondsSinceEpoch,
  updatedAt: (at ?? _now).millisecondsSinceEpoch,
);

Section _section(String id) => Section(
  id: id,
  notebookId: 'n',
  title: id,
  position: 0,
  createdAt: 0,
  updatedAt: 0,
);

ChatRef _chat(String id, ChatNotes notes) => ChatRef(
  id: id,
  agent: 'claudeCode',
  title: id,
  createdAt: _now.millisecondsSinceEpoch,
  updatedAt: _now.millisecondsSinceEpoch,
  notes: notes,
);

/// A notebook of two sections: Lectures, with two pages and a chat that
/// read one and changed the other, and Exercises, with one page.
NotebookContents _contents() {
  final chat = _chat(
    'Checking sheet 8',
    const ChatNotes(read: <String>['Lecture 1'], edited: <String>['Lecture 2']),
  );
  return NotebookContents(
    notebook: const Notebook(
      id: 'n',
      title: 'Linear algebra',
      position: 0,
      createdAt: 0,
      updatedAt: 0,
    ),
    sections: <SectionContents>[
      SectionContents(
        section: _section('Lectures'),
        depth: 0,
        pages: <({PageRef page, int depth})>[
          (page: _page('Lecture 1', 'Lectures'), depth: 0),
          (page: _page('Lecture 2', 'Lectures'), depth: 0),
        ],
        files: const <FileRef>[],
        chats: <ChatWork>[
          ChatWork.within(chat, <String>{'Lectures', 'Lecture 1', 'Lecture 2'}),
        ],
      ),
      SectionContents(
        section: _section('Exercises'),
        depth: 0,
        pages: <({PageRef page, int depth})>[
          (page: _page('Sheet 8', 'Exercises'), depth: 0),
        ],
        files: const <FileRef>[],
        chats: const <ChatWork>[],
      ),
    ],
    wholeNotebookChats: <ChatWork>[
      ChatWork(_chat('Which topics come up', ChatNotes.none), given: 1),
    ],
  );
}

void main() {
  group('the contents', () {
    List<String> titles(List<LibraryRow> rows) => <String>[
      for (final row in rows) row.title,
    ];

    test('show what an unfolded section holds', () {
      final rows = notebookRows(
        _contents(),
        unfolded: <String>{'Lectures'},
        now: _now,
      );
      expect(titles(rows), <String>[
        'Linear algebra',
        'Lectures',
        'Lecture 1',
        'Lecture 2',
        'Checking sheet 8',
        'Exercises',
        'Chats about the whole notebook',
        'Which topics come up',
      ]);
      final lectures = rows[1];
      expect(lectures.detail, '2');
      expect(lectures.unfolded, isTrue);
      expect(rows[5].unfolded, isFalse);
      expect(rows[4].mark, 'read 1 · changed 1');
      expect(rows[7].mark, 'asked about it');
      expect(rows[6].selectable, isFalse, reason: 'a head');
      expect(rows[2].detail, 'today');
      expect(
        rows[2].depth,
        lectures.depth + 1,
        reason: 'it lies in its section',
      );
    });

    test('count with what lies in the sections in one, and nothing there is '
        'none of', () {
      SectionContents holding(String title, int depth, List<String> pages) =>
          SectionContents(
            section: _section(title),
            depth: depth,
            pages: <({PageRef page, int depth})>[
              for (final page in pages) (page: _page(page, title), depth: 0),
            ],
            files: const <FileRef>[],
            chats: const <ChatWork>[],
          );
      final contents = NotebookContents(
        notebook: _contents().notebook,
        sections: <SectionContents>[
          holding('Waves', 0, <String>['Travelling waves']),
          holding('Standing waves', 1, <String>['Strings', 'Harmonics']),
          holding('Forces', 0, <String>['Friction']),
          holding('Energy', 0, <String>[]),
        ],
        wholeNotebookChats: const <ChatWork>[],
      );
      final rows = notebookRows(
        contents,
        unfolded: <String>{'Waves'},
        now: _now,
      );
      expect(
        <String, String>{
          for (final row in rows)
            if (row.kind == LibraryRowKind.section) row.title: row.detail,
        },
        <String, String>{
          'Waves': '3',
          'Standing waves': '2',
          'Forces': '1',
          'Energy': '',
        },
      );
      expect(contents.counts.words, '4 pages');
      expect(const Counts(files: 1, chats: 2).words, '1 file, 2 chats');
      // A section in a section is set in under it, like its pages.
      final depths = <String, int>{
        for (final row in rows) row.title: row.depth,
      };
      expect(depths['Standing waves'], depths['Waves']! + 1);
      expect(depths['Travelling waves'], depths['Waves']! + 1);
    });

    test('show the chats of a page beneath it, if asked', () {
      final rows = notebookRows(
        _contents(),
        unfolded: <String>{'Lectures'},
        pagesWithChats: <String>{'Lecture 2'},
        now: _now,
      );
      final at = rows.indexWhere((row) => row.title == 'Lecture 2');
      expect(rows[at].unfolded, isTrue);
      expect(rows[at + 1].title, 'Checking sheet 8');
      expect(rows[at + 1].mark, 'changed 1');
      expect(rows[at + 1].depth, rows[at].depth + 1);
    });

    test('fold a section with the sections in it, which has a chevron even '
        'with nothing else in it', () {
      SectionContents holding(String title, int depth, List<String> pages) =>
          SectionContents(
            section: _section(title),
            depth: depth,
            pages: <({PageRef page, int depth})>[
              for (final page in pages) (page: _page(page, title), depth: 0),
            ],
            files: const <FileRef>[],
            chats: const <ChatWork>[],
          );
      final contents = NotebookContents(
        notebook: _contents().notebook,
        sections: <SectionContents>[
          holding('Sky', 0, <String>[]),
          holding('Sun', 1, <String>['Fusion']),
          holding('Spots', 2, <String>['Cycle']),
          holding('Moon', 0, <String>['Tides']),
          holding('Empty', 0, <String>[]),
        ],
        wholeNotebookChats: const <ChatWork>[],
      );
      List<LibraryRow> rows(Set<String> unfolded) =>
          notebookRows(contents, unfolded: unfolded, now: _now).sublist(1);

      final folded = rows(<String>{'Sun'});
      expect(titles(folded), <String>['Sky', 'Moon', 'Empty']);
      expect(folded.first.unfolded, isFalse);
      expect(folded.last.unfolded, isNull, reason: 'nothing in it');
      expect(titles(rows(<String>{'Sky', 'Sun'})), <String>[
        'Sky',
        'Sun',
        'Fusion',
        'Spots',
        'Moon',
        'Empty',
      ]);
    });

    test('narrowed by words, keep what has them, its sections unfolded', () {
      final rows = notebookRows(
        _contents(),
        unfolded: const <String>{},
        filter: (kinds: LibraryKinds.all, query: 'sheet', matches: const {}),
        now: _now,
      );
      expect(titles(rows), <String>[
        'Linear algebra',
        'Lectures',
        'Checking sheet 8',
        'Exercises',
        'Sheet 8',
      ]);
    });

    test('narrowed to a kind, show only that kind', () {
      final rows = notebookRows(
        _contents(),
        unfolded: <String>{'Lectures', 'Exercises'},
        filter: (kinds: LibraryKinds.chats, query: '', matches: const {}),
        now: _now,
      );
      expect(rows.where((row) => row.kind == LibraryRowKind.page), isEmpty);
      expect(
        rows
            .where((row) => row.kind == LibraryRowKind.chat)
            .map((r) => r.title),
        <String>['Checking sheet 8', 'Which topics come up'],
      );
    });

    test('date a row by the day', () {
      expect(shortDay(_now, now: _now), 'today');
      expect(shortDay(DateTime(2026, 12, 16), now: _now), 'yesterday');
      expect(shortDay(DateTime(2026, 11, 26), now: _now), '26 Nov');
      expect(shortDay(DateTime(2025, 11, 26), now: _now), '26 Nov 2025');
    });

    test('list all the notebooks, and what they hold', () {
      final rows = shelfRows(
        ShelfContents(
          notebooks: <NotebookSummary>[
            (
              notebook: const Notebook(
                id: 'a',
                title: 'Physics',
                position: 0,
                createdAt: 0,
                updatedAt: 0,
              ),
              counts: const Counts(pages: 3, files: 1, chats: 2),
            ),
          ],
          looseChats: <ChatRef>[_chat('A question of nothing', ChatNotes.none)],
        ),
        now: _now,
      );
      expect(titles(rows), <String>[
        'Physics',
        'Chats with no notebook',
        'A question of nothing',
      ]);
      expect(rows.first.detail, '3 pages, 1 file, 2 chats');
    });
  });

  group('in the window', () {
    late AantekeningStore store;
    late Directory assets;
    late Map<String, PageRef> pages;
    late String notebookId;

    setUp(() {
      assets = Directory.systemTemp.createTempSync('aantekening_library_');
      store = AantekeningStore.inMemory(assetDirectory: assets);
    });

    tearDown(() async {
      await store.close();
      if (assets.existsSync()) assets.deleteSync(recursive: true);
    });

    /// A notebook of waves and optics, the window open on Staande golven.
    Future<void> open(WidgetTester tester) async {
      final notebook = await store.library.createNotebook(title: 'Natuurkunde');
      notebookId = notebook.id;
      final waves = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Golven',
      );
      final optics = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Optica',
      );
      pages = <String, PageRef>{};
      for (final (section, title) in <(Section, String)>[
        (waves, 'Staande golven'),
        (waves, 'Lopende golven'),
        (optics, 'Lenzen'),
      ]) {
        pages[title] = await store.pages.createPage(
          sectionId: section.id,
          title: title,
        );
      }
      const chat = ChatRef(
        id: 'c1',
        agent: 'claudeCode',
        title: 'Waarom staan ze stil?',
        createdAt: 1,
        updatedAt: 1,
      );
      await store.chats.saveChat(chat, const <Object?>[]);
      await store.chats.addNotes(
        'c1',
        ChatNotes(
          read: <String>[pages['Staande golven']!.id],
          edited: <String>[pages['Lopende golven']!.id],
        ),
      );
      final music = await store.library.createNotebook(title: 'Muziek');
      final baroque = await store.library.createSection(
        notebookId: music.id,
        title: 'Barok',
      );
      pages['Generalbass'] = await store.pages.createPage(
        sectionId: baroque.id,
        title: 'Generalbass',
      );

      tester.view.physicalSize = const Size(1500, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final preferences = Preferences.inMemory(<String, Object?>{
        'tabs': <Object?>[
          <String, Object?>{
            'notebook': notebook.id,
            'section': waves.id,
            'page': pages['Staande golven']!.id,
          },
        ],
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeProvider.overrideWith((ref) async => store),
            preferencesProvider.overrideWith((ref) async => preferences),
          ],
          child: MaterialApp(theme: AppTheme.desk(), home: const HomeShell()),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> showLibrary(WidgetTester tester) =>
        pressChord(tester, <LogicalKeyboardKey>[
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.keyB,
        ]);

    TabsState tabsOf(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
            .read(tabsProvider);

    /// The titles of the contents, top to bottom.
    List<String> contents(WidgetTester tester) => <String>[
      for (final row
          in tester
              .widget<LibraryContentsList>(find.byType(LibraryContentsList))
              .rows)
        row.title,
    ];

    /// The title of the row the cursor is on in the contents.
    String? cursor(WidgetTester tester) {
      final list = tester.widget<LibraryContentsList>(
        find.byType(LibraryContentsList),
      );
      return switch (list.cursor) {
        final at? => list.rows[at].title,
        null => null,
      };
    }

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    testWidgets('turns the tab into the library, open where its page is', (
      tester,
    ) async {
      await open(tester);
      await showLibrary(tester);

      expect(find.byType(LibraryPane), findsOneWidget);
      expect(find.byType(PageEditor), findsNothing, reason: 'in its place');
      expect(tabsOf(tester).tabs, hasLength(1), reason: 'in the same tab');
      expect(contents(tester), <String>[
        'Natuurkunde',
        'Golven',
        'Staande golven',
        'Lopende golven',
        'Waarom staan ze stil?',
        'Optica',
      ]);
      expect(cursor(tester), 'Staande golven');
      expect(find.byType(RecentList), findsOneWidget, reason: 'beside it');
    });

    testWidgets('Enter opens a page in the tab, which shows it again', (
      tester,
    ) async {
      await open(tester);
      await showLibrary(tester);
      await press(tester, LogicalKeyboardKey.keyJ);
      expect(cursor(tester), 'Lopende golven');
      await press(tester, LogicalKeyboardKey.enter);

      expect(find.byType(LibraryPane), findsNothing);
      final tabs = tabsOf(tester);
      expect(tabs.tabs, hasLength(1));
      expect(tabs.current.pageId, pages['Lopende golven']!.id);
      expect(tabs.current.library, isFalse);
    });

    testWidgets('v opens the page beside, the library staying', (tester) async {
      await open(tester);
      await showLibrary(tester);
      await press(tester, LogicalKeyboardKey.keyJ);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV, character: 'v');
      await tester.pumpAndSettle();

      final tabs = tabsOf(tester);
      expect(tabs.current.pageId, pages['Lopende golven']!.id);
      expect(tabs.besideTab?.library, isTrue);
      expect(tabs.stacked, isFalse);
      expect(find.byType(LibraryPane), findsOneWidget);
      expect(find.byType(PageEditor), findsOneWidget);
    });

    testWidgets('l and h unfold and fold; - goes up to all the notebooks', (
      tester,
    ) async {
      await open(tester);
      await showLibrary(tester);
      // Down to Optica, and into it.
      for (var i = 0; i < 4; i++) {
        await press(tester, LogicalKeyboardKey.keyJ);
      }
      expect(cursor(tester), 'Optica');
      await press(tester, LogicalKeyboardKey.keyL);
      expect(contents(tester).last, 'Lenzen');
      await press(tester, LogicalKeyboardKey.keyH);
      expect(contents(tester).last, 'Optica');

      await tester.sendKeyEvent(LogicalKeyboardKey.minus, character: '-');
      await tester.pumpAndSettle();
      expect(contents(tester), <String>['Natuurkunde', 'Muziek']);
      expect(cursor(tester), 'Natuurkunde');
      await press(tester, LogicalKeyboardKey.enter);
      expect(contents(tester).first, 'Natuurkunde');
      expect(contents(tester), contains('Golven'));
    });

    testWidgets('/ narrows the contents by words', (tester) async {
      await open(tester);
      await showLibrary(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(LibraryPane),
          matching: find.byType(TextField),
        ),
        'lenzen',
      );
      await tester.pumpAndSettle();
      expect(contents(tester), <String>['Natuurkunde', 'Optica', 'Lenzen']);
    });

    testWidgets('Esc gives the tab its page back', (tester) async {
      await open(tester);
      await showLibrary(tester);
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(LibraryPane), findsNothing);
      expect(tabsOf(tester).current.pageId, pages['Staande golven']!.id);
      expect(find.byType(PageEditor), findsOneWidget);
    });

    testWidgets('a number before a key counts; dd deletes and u puts back; '
        'Esc leaves the words typed, and then widens before it leaves', (
      tester,
    ) async {
      await open(tester);
      await showLibrary(tester);
      final all = contents(tester);
      Future<void> keys(String typed) async {
        for (final key in typed.split('')) {
          await tester.sendKeyEvent(LogicalKeyboardKey.keyA, character: key);
          await tester.pump();
        }
        await tester.pumpAndSettle();
      }

      await keys('gg');
      final first = cursor(tester);
      await keys('jj');
      final third = cursor(tester);
      expect(third, isNot(first));
      await keys('gg2j');
      expect(cursor(tester), third);

      await keys('gg');
      while (cursor(tester) != 'Lopende golven') {
        final before = cursor(tester);
        await keys('j');
        expect(cursor(tester), isNot(before));
      }
      await keys('d');
      expect(contents(tester), contains('Lopende golven'));
      await keys('d');
      expect(contents(tester), isNot(contains('Lopende golven')));
      await keys('u');
      expect(contents(tester), contains('Lopende golven'));

      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'lenzen');
      await tester.pumpAndSettle();
      final narrowed = contents(tester);
      expect(narrowed, contains('Lenzen'));
      await press(tester, LogicalKeyboardKey.escape);
      expect(contents(tester), narrowed, reason: 'what was typed stays');
      await press(tester, LogicalKeyboardKey.escape);
      expect(contents(tester), hasLength(greaterThan(narrowed.length)));
      expect(contents(tester).toSet(), containsAll(all.take(1)));
      expect(find.byType(LibraryPane), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(LibraryPane), findsNothing);
    });

    testWidgets('[ and ] and the line of notebooks go to another notebook', (
      tester,
    ) async {
      await open(tester);
      await showLibrary(tester);
      expect(find.byType(NotebookStrip), findsOneWidget);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.bracketRight,
        character: ']',
      );
      await tester.pumpAndSettle();
      expect(contents(tester).first, 'Muziek');
      await tester.sendKeyEvent(
        LogicalKeyboardKey.bracketRight,
        character: ']',
      );
      await tester.pumpAndSettle();
      expect(contents(tester).first, 'Natuurkunde', reason: 'round again');

      await tester.tap(
        find.descendant(
          of: find.byType(NotebookStrip),
          matching: find.textContaining('Muziek'),
        ),
      );
      await tester.pumpAndSettle();
      expect(contents(tester), <String>['Muziek', 'Barok']);
    });

    testWidgets('the history is of every notebook, and says what happened', (
      tester,
    ) async {
      await open(tester);
      await showLibrary(tester);
      final lines = <Activity>[
        for (final (heading: _, :entry)
            in tester.widget<RecentList>(find.byType(RecentList)).lines)
          ?entry,
      ];
      String said(String title, ActivityKind kind) => lines
          .firstWhere((line) => line.title == title && line.kind == kind)
          .label;
      // From the other notebook too, saying where.
      final bass = lines.firstWhere((line) => line.title == 'Generalbass');
      expect(bass.where, 'Muziek › Barok');
      expect(said('Generalbass', ActivityKind.pageMade), 'new page');
      expect(
        said('Lopende golven', ActivityKind.agentChanged),
        'changed by Claude Code',
      );
      expect(
        said('Waarom staan ze stil?', ActivityKind.chat),
        'chat Claude Code',
      );
    });

    testWidgets('what is typed to narrow it is typed, not done', (
      tester,
    ) async {
      await open(tester);
      await showLibrary(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR, character: 'r');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD, character: 'd');
      await tester.pumpAndSettle();
      expect(
        find.byType(PanelDialog),
        findsNothing,
        reason: 'no rename, no delete',
      );
      expect(find.byType(LibraryPane), findsOneWidget);
    });

    testWidgets('J and K move a page among its own, as in the picker', (
      tester,
    ) async {
      await open(tester);
      await showLibrary(tester);
      expect(cursor(tester), 'Staande golven');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ, character: 'J');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      final listed = contents(tester);
      expect(
        listed.indexOf('Lopende golven'),
        lessThan(listed.indexOf('Staande golven')),
      );
      expect(cursor(tester), 'Staande golven', reason: 'it goes with it');
    });

    testWidgets('N on a page makes a subpage of it', (tester) async {
      await open(tester);
      await showLibrary(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN, character: 'N');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      final made = tabsOf(tester).current.pageId!;
      final page = await store.pages.findPage(made);
      expect(page!.parentId, pages['Staande golven']!.id);
    });

    testWidgets('O offers how the list is ordered; a right-click what can be '
        'done to a row', (tester) async {
      await open(tester);
      await showLibrary(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyO, character: 'O');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(LayerPath),
          matching: find.text('Order of the pages'),
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(LibraryContentsList),
          matching: find.text('Lopende golven'),
        ),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      expect(cursor(tester), 'Lopende golven');
      expect(find.text('New subpage'), findsOneWidget);
      expect(find.text('Open in new tab'), findsOneWidget);
    });

    testWidgets('v in the picker opens the page beside, as in the library', (
      tester,
    ) async {
      await open(tester);
      await pressChord(tester, <LogicalKeyboardKey>[
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.shiftLeft,
        LogicalKeyboardKey.keyE,
      ]);
      await press(tester, LogicalKeyboardKey.keyJ);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV, character: 'v');
      await tester.pumpAndSettle();
      expect(find.byType(Picker), findsNothing);
      final tabs = tabsOf(tester);
      expect(tabs.current.pageId, pages['Lopende golven']!.id);
      expect(tabs.besideTab?.pageId, pages['Staande golven']!.id);
      expect(find.byType(PageEditor), findsNWidgets(2));
    });

    testWidgets('Tab in the picker gives way to the library', (tester) async {
      await open(tester);
      await pressChord(tester, <LogicalKeyboardKey>[
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.shiftLeft,
        LogicalKeyboardKey.keyE,
      ]);
      expect(find.byType(Picker), findsOneWidget);
      await press(tester, LogicalKeyboardKey.tab);
      expect(find.byType(Picker), findsNothing);
      expect(find.byType(LibraryPane), findsOneWidget);
      expect(notebookId, isNotEmpty);
    });
  });
}
