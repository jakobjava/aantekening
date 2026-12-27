import 'dart:io';

import 'package:aantekening/src/editor/page_title.dart';
import 'package:aantekening/src/look/panel.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/timeline/tags_dialog.dart';
import 'package:aantekening/src/timeline/timeline.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the headings of what was done lately', () {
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
      expect(timelineWhen(date, 'Today'), '09:05');
      expect(timelineWhen(date, 'Monday'), '09:05');
      expect(timelineWhen(date, 'November 2026'), 'Tue 3');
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
          child: MaterialApp(theme: AppTheme.desk(), home: const HomeShell()),
        ),
      );
      await tester.pumpAndSettle();
      return pages;
    }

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
      await tester.tap(find.byTooltip('Close  (Esc)'));
      await tester.pumpAndSettle();
      expect(inTitle('#exam'), findsOneWidget);

      // Typed and left by the cross, not Enter, it is added all the same.
      await tester.tap(inTitle('+'));
      await tester.pumpAndSettle();
      await tester.enterText(field, 'lab');
      await tester.tap(find.byTooltip('Close  (Esc)'));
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

    testWidgets('the tags dialog stays where it is as tags are added and '
        'taken away, growing down with them', (tester) async {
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
      final panel = find.descendant(of: dialog, matching: find.byType(Panel));
      final opened = tester.getRect(panel);
      final typed = tester.getRect(field);

      void still(String when) {
        expect(tester.getRect(field), typed, reason: when);
        final now = tester.getRect(panel);
        expect(now.topLeft, opened.topLeft, reason: when);
        expect(now.width, opened.width, reason: when);
      }

      Future<void> add(String tag) async {
        await tester.enterText(field, tag);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        still('after adding $tag');
      }

      Future<void> remove(String tag) async {
        await tester.ensureVisible(find.byTooltip('Take “$tag” away'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Take “$tag” away'));
        await tester.pumpAndSettle();
        still('after taking $tag');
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
      expect(tester.getRect(panel), opened, reason: 'as it opened');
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
      await tester.tap(find.byTooltip('Close  (Esc)'));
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
  });
}
