import 'dart:io';

import 'package:aantekening/src/editor/page_title.dart';
import 'package:aantekening/src/look/controls.dart';
import 'package:aantekening/src/look/panel.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/shell/picker.dart';
import 'package:aantekening/src/timeline/tags_dialog.dart';
import 'package:aantekening/src/timeline/timeline.dart';
import 'package:aantekening/src/timeline/timeline_view.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_harness.dart';

PageRef _page(String id, DateTime created, {DateTime? changed}) => PageRef(
  id: id,
  sectionId: 's',
  title: id,
  position: 0,
  createdAt: created.millisecondsSinceEpoch,
  updatedAt: (changed ?? created).millisecondsSinceEpoch,
);

TimelineEntry _entry(String id, DateTime created, {List<String>? tags}) =>
    TimelineEntry(
      page: _page(id, created),
      notebookId: 'n',
      where: 'Physics › Optics',
      tags: tags ?? const <String>[],
    );

void main() {
  group('the timeline’s headings', () {
    final now = DateTime(2026, 12, 4, 15, 30);

    test('name the days of the last week, then months', () {
      String heading(DateTime date) => timelineHeading(date, now: now);
      expect(heading(DateTime(2026, 12, 4, 8)), 'Today');
      expect(heading(DateTime(2026, 12, 3, 23, 59)), 'Yesterday');
      expect(heading(DateTime(2026, 12, 1, 10)), 'Tuesday');
      expect(heading(DateTime(2026, 11, 28)), 'Saturday');
      expect(heading(DateTime(2026, 11, 27)), 'November 2026');
      expect(heading(DateTime(2025, 12, 25)), 'December 2025');
      expect(heading(DateTime(2026, 12, 5)), 'Ahead');
    });

    test('count days by the calendar across a change of the clocks', () {
      final spring = DateTime(2026, 3, 30, 0, 30);
      expect(
        timelineHeading(DateTime(2026, 3, 29, 23), now: spring),
        'Yesterday',
      );
    });

    test('a row says the time under a day, the day under a month', () {
      final date = DateTime(2026, 11, 3, 9, 5);
      expect(timelineWhen(date, 'Today', hours24: true), '09:05');
      expect(timelineWhen(date, 'Monday', hours24: false), '9:05 AM');
      expect(timelineWhen(date, 'November 2026', hours24: true), 'Tue 3');
    });
  });

  group('the timeline’s groups', () {
    final now = DateTime(2026, 12, 4, 15, 30);
    final entries = <TimelineEntry>[
      _entry('old', DateTime(2026, 10, 2), tags: <String>['Exam']),
      _entry('today', DateTime(2026, 12, 4, 9)),
      _entry('later today', DateTime(2026, 12, 4, 14), tags: <String>['lab']),
      _entry('last month', DateTime(2026, 11, 2), tags: <String>['exam']),
    ];

    test('come the latest first, under their headings', () {
      final groups = timelineGroups(entries, now: now, by: TimelineDate.page);
      expect(
        <String, List<String>>{
          for (final (:label, :entries) in groups)
            label: <String>[for (final entry in entries) entry.page.id],
        },
        <String, List<String>>{
          'Today': <String>['later today', 'today'],
          'November 2026': <String>['last month'],
          'October 2026': <String>['old'],
        },
      );
    });

    test('hold only the pages with the tag chosen, in any case', () {
      final groups = timelineGroups(
        entries,
        now: now,
        by: TimelineDate.page,
        tag: 'EXAM',
      );
      expect(
        <String>[for (final row in timelineRows(groups)) row.entry.page.id],
        <String>['last month', 'old'],
      );
    });

    test('go by when each last changed, if asked', () {
      final changed = <TimelineEntry>[
        TimelineEntry(
          page: _page(
            'written long ago',
            DateTime(2025, 1, 2),
            changed: DateTime(2026, 12, 4, 10),
          ),
          notebookId: 'n',
          where: '',
        ),
        _entry('written today', DateTime(2026, 12, 4, 9)),
      ];
      String first(TimelineDate by) =>
          timelineGroups(changed, now: now, by: by).first.entries.first.page.id;
      expect(first(TimelineDate.page), 'written today');
      expect(first(TimelineDate.changed), 'written long ago');
    });
  });

  group('in the window', () {
    late AantekeningStore store;
    late Directory assets;

    setUp(() {
      assets = Directory.systemTemp.createTempSync('aantekening_timeline_');
      store = AantekeningStore.inMemory(assetDirectory: assets);
    });

    tearDown(() async {
      await store.close();
      if (assets.existsSync()) assets.deleteSync(recursive: true);
    });

    /// Three pages of optics, dated today, yesterday and two months ago,
    /// the first two tagged; the window open on the oldest.
    Future<Map<String, PageRef>> open(WidgetTester tester) async {
      final notebook = await store.library.createNotebook(title: 'Physics');
      final section = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Optics',
      );
      final now = DateTime.now();
      final pages = <String, PageRef>{};
      for (final (title, ago, tags) in <(String, Duration, List<String>)>[
        ('Lenses', Duration.zero, <String>['exam']),
        ('Mirrors', const Duration(days: 1), <String>['exam', 'lab']),
        ('Light', const Duration(days: 60), <String>[]),
      ]) {
        final page = await store.pages.createPage(
          sectionId: section.id,
          title: title,
        );
        await store.pages.setPageDate(
          page.id,
          now.subtract(ago).millisecondsSinceEpoch,
        );
        await store.tags.setTags(page.id, tags);
        pages[title] = page;
      }
      tester.view.physicalSize = const Size(1500, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final preferences = Preferences.inMemory(<String, Object?>{
        'tabs': <Object?>[
          <String, Object?>{
            'notebook': notebook.id,
            'section': section.id,
            'page': pages['Light']!.id,
          },
        ],
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeProvider.overrideWith((ref) async => store),
            preferencesProvider.overrideWith((ref) async => preferences),
          ],
          child: MaterialApp(theme: AppTheme.chalk(), home: const HomeShell()),
        ),
      );
      await tester.pumpAndSettle();
      return pages;
    }

    Future<void> showTimeline(WidgetTester tester) =>
        pressChord(tester, <LogicalKeyboardKey>[
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.keyO,
        ]);

    /// The titles in the timeline, top to bottom.
    List<String> listed(WidgetTester tester) => <String>[
      for (final row
          in tester.widget<TimelineView>(find.byType(TimelineView)).rows)
        row.entry.page.title,
    ];

    Finder inTimeline(Finder finder) =>
        find.descendant(of: find.byType(TimelineView), matching: finder);

    String openTitle(WidgetTester tester) => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byType(PageTitle),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text;

    testWidgets('lists every page, the latest first, and opens one', (
      tester,
    ) async {
      await open(tester);
      await showTimeline(tester);

      expect(find.byType(TimelineView), findsOneWidget);
      expect(listed(tester), <String>['Lenses', 'Mirrors', 'Light']);
      expect(inTimeline(find.text('Today')), findsOneWidget);
      expect(inTimeline(find.text('Yesterday')), findsOneWidget);
      expect(inTimeline(find.text('#exam  #lab')), findsOneWidget);

      // The cursor starts on the page open, and goes up from it.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(Picker), findsNothing, reason: 'its page is open');
      expect(openTitle(tester), 'Mirrors');
    });

    testWidgets('shows the pages of a tag chosen along its top', (
      tester,
    ) async {
      await open(tester);
      await showTimeline(tester);

      await tester.tap(find.widgetWithText(TagChip, '#lab'));
      await tester.pumpAndSettle();
      expect(listed(tester), <String>['Mirrors']);

      // h and l go from tag to tag, every page first.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.pumpAndSettle();
      expect(listed(tester), <String>['Lenses', 'Mirrors']);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.pumpAndSettle();
      expect(listed(tester), hasLength(3));

      // Opened again, it shows the tag it was left on.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await showTimeline(tester);
      expect(listed(tester), <String>['Lenses', 'Mirrors']);
    });

    testWidgets('Tab goes from the graph to the timeline and on', (
      tester,
    ) async {
      await open(tester);
      await pressChord(tester, <LogicalKeyboardKey>[
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.shiftLeft,
        LogicalKeyboardKey.keyG,
      ]);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.byType(TimelineView), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.byType(TimelineView), findsNothing);
      expect(find.widgetWithText(SmallCaps, 'Notebooks'), findsOneWidget);
    });

    testWidgets('a page is tagged from the timeline, and shows its tags '
        'beneath its title', (tester) async {
      final pages = await open(tester);
      expect(
        find.descendant(
          of: find.byType(PageTitle),
          matching: find.textContaining('#'),
        ),
        findsNothing,
      );
      await showTimeline(tester);
      // The cursor is on the page open.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3, character: '#');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.byType(TagsDialog), findsOneWidget);

      final field = find.descendant(
        of: find.byType(TagsDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, '#Optik');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      // An existing tag offered as its first letters are typed, taken with
      // Tab.
      await tester.enterText(field, 'la');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(await store.tags.tagsOf(pages['Light']!.id), <String>[
        'lab',
        'Optik',
      ]);

      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      expect(inTimeline(find.text('#lab  #Optik')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(PageTitle),
          matching: find.text('#lab  #Optik'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a tag given from the title shows beneath it at once', (
      tester,
    ) async {
      await open(tester);
      Finder inTitle(String text) => find.descendant(
        of: find.byType(PageTitle),
        matching: find.text(text),
      );
      final field = find.descendant(
        of: find.byType(TagsDialog),
        matching: find.byType(TextField),
      );

      await tester.tap(inTitle('+ Tag'));
      await tester.pumpAndSettle();
      await tester.enterText(field, 'exam');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(inTitle('#exam'), findsOneWidget, reason: 'behind the dialog');
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      expect(inTitle('#exam'), findsOneWidget);

      // Typed and left with Done, not Enter, it is added all the same.
      await tester.tap(inTitle('+'));
      await tester.pumpAndSettle();
      await tester.enterText(field, 'lab');
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      expect(inTitle('#exam  #lab'), findsOneWidget);

      // And with Esc; Enter on nothing closes the dialog.
      await tester.tap(inTitle('+'));
      await tester.pumpAndSettle();
      await tester.enterText(field, 'optics');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TagsDialog), findsNothing);
      expect(inTitle('#exam  #lab  #optics'), findsOneWidget);
      await tester.tap(inTitle('+'));
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(TagsDialog), findsNothing, reason: 'Enter on nothing');
      expect(
        await store.tags.listTags(),
        hasLength(3),
        reason: 'kept in the notes',
      );
    });

    testWidgets('the tags dialog stays the same size as tags are added and '
        'taken away', (tester) async {
      await open(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(PageTitle),
          matching: find.text('+ Tag'),
        ),
      );
      await tester.pumpAndSettle();
      final dialog = find.byType(TagsDialog);
      final field = find.descendant(
        of: dialog,
        matching: find.byType(TextField),
      );
      final opened = tester.getRect(dialog);

      Future<void> add(String tag) async {
        await tester.enterText(field, tag);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(tester.getRect(dialog), opened, reason: 'after adding $tag');
      }

      Future<void> remove(String tag) async {
        await tester.ensureVisible(find.byTooltip('Take “$tag” away'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Take “$tag” away'));
        await tester.pumpAndSettle();
        expect(tester.getRect(dialog), opened, reason: 'after taking $tag');
      }

      await add('exam');
      await add('lab');
      for (var i = 0; i < 8; i++) {
        await add('a tag of a few words $i');
      }
      await remove('exam');
      await remove('lab');
      for (var i = 0; i < 8; i++) {
        await remove('a tag of a few words $i');
      }
      expect(find.text('No tags yet'), findsOneWidget);
    });

    testWidgets('tags go on the date’s line, which stays one line however '
        'many there are, and its + changes them', (tester) async {
      final pages = await open(tester);
      final canvas = find.byType(InfiniteCanvas);
      double headerHeight() =>
          tester.widget<InfiniteCanvas>(canvas).header!.frame.height;
      final untagged = headerHeight();
      final plus = find.descendant(
        of: find.byType(PageTitle),
        matching: find.text('+ Tag'),
      );
      expect(plus, findsOneWidget, reason: 'shown without pointing at it');

      await tester.tap(plus);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(TagsDialog),
          matching: find.byType(TextField),
        ),
        <String>[for (var i = 0; i < 12; i++) 'a long tag of many words $i']
            .join(','),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      // Each before a comma is a tag, and the last, still typed as the
      // dialog closes, too.
      expect(await store.tags.tagsOf(pages['Light']!.id), hasLength(12));

      expect(tester.takeException(), isNull, reason: 'nothing overflows');
      expect(headerHeight(), untagged);
      final date = find.byTooltip('Change the date');
      final tags = find.descendant(
        of: find.byType(PageTitle),
        matching: find.textContaining('#a long tag'),
      );
      expect(tester.getCenter(tags).dy, tester.getCenter(date).dy);
      expect(
        find.descendant(of: find.byType(PageTitle), matching: find.text('+')),
        findsOneWidget,
      );
    });

    testWidgets('a tag is renamed on every page', (tester) async {
      final pages = await open(tester);
      await showTimeline(tester);
      await tester.tap(find.widgetWithText(TagChip, '#exam'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR, character: 'R');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(PanelDialog),
          matching: find.byType(TextField),
        ),
        'Tentamen',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
      await tester.pumpAndSettle();
      expect(await store.tags.tagsOf(pages['Mirrors']!.id), <String>[
        'lab',
        'Tentamen',
      ]);
      expect(listed(tester), <String>['Lenses', 'Mirrors']);
      expect(find.widgetWithText(TagChip, '#Tentamen'), findsOneWidget);
    });
  });
}
