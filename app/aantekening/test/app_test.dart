import 'dart:async';
import 'dart:io';

import 'package:aantekening/src/editor/page_editor.dart';
import 'package:aantekening/src/editor/page_title.dart';
import 'package:aantekening/src/editor/text/block_paragraph.dart';
import 'package:aantekening/src/files/bin_view.dart';
import 'package:aantekening/src/graph/graph_pane.dart';
import 'package:aantekening/src/graph/note_graph.dart';
import 'package:aantekening/src/layer/keys_view.dart';
import 'package:aantekening/src/layer/layer_pane.dart';
import 'package:aantekening/src/look/controls.dart';
import 'package:aantekening/src/look/dates.dart';
import 'package:aantekening/src/look/marks.dart';
import 'package:aantekening/src/look/palette.dart';
import 'package:aantekening/src/look/panel_dialog.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/look/thing_icons.dart';
import 'package:aantekening/src/look/tree_row.dart';
import 'package:aantekening/src/modes/key_catch.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/search/find_view.dart';
import 'package:aantekening/src/search/snippet.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/shell/library_actions.dart';
import 'package:aantekening/src/shell/new_page_dialog.dart';
import 'package:aantekening/src/shell/picker.dart';
import 'package:aantekening/src/shell/recent_pages.dart';
import 'package:aantekening/src/shell/status_line.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:aantekening/src/shell/tree_rows.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds the shell over an in-memory workspace.
Widget shellWith(AantekeningStore store, {Preferences? preferences}) =>
    ProviderScope(
      overrides: [
        storeProvider.overrideWith((ref) async => store),
        preferencesProvider.overrideWith(
          (ref) async => preferences ?? Preferences.inMemory(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.desk(), home: const HomeShell()),
    );

/// Fixes the surface size so a test targets a known layout.
void useSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const Size wideWindow = Size(1500, 950);
const Size phoneWindow = Size(420, 900);

PageRef page(String id, String title, {String? parentId}) => PageRef(
  id: id,
  sectionId: 'sec',
  title: title,
  position: 0,
  createdAt: 0,
  updatedAt: 0,
  parentId: parentId,
);

PageDocument withText(String pageId, String text) =>
    PageDocument.empty(id: pageId).withElementAdded(
      TextElement(
        id: Ulid.generate(),
        frame: const Frame(x: 40, y: 400, width: 300, height: 60),
        createdAt: 0,
        updatedAt: 0,
        blocks: <TextBlock>[TextBlock.plain(text)],
      ),
    );

/// The title field on the page.
Finder get titleField => find.descendant(
  of: find.byType(PageTitle),
  matching: find.byType(EditableText),
);

/// What [finder] finds in the picker, leaving out the tabs, which show
/// the names of what they have open too.
Finder inPanes(Finder finder) =>
    find.descendant(of: find.byType(Picker), matching: finder);

/// The row of the menu showing named [label].
Finder inMenu(String label) => find.widgetWithText(LayerKey, label);

/// The tab on the status line named [title].
Finder tabNamed(String title) =>
    find.descendant(of: find.byType(StatusLine), matching: find.text(title));

/// Opens the picker on the notebooks and pages, unless it is open.
Future<void> showPanes(WidgetTester tester) async {
  if (find.byType(Picker).evaluate().isNotEmpty) return;
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

/// Opens Find with Ctrl+F — / with a page open — and types [query] into it.
Future<void> searchFor(WidgetTester tester, String query) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(
      of: find.byType(FindView),
      matching: find.byType(TextField),
    ),
    query,
  );
  await tester.pump(FindView.typingPause);
  await tester.pumpAndSettle();
}

/// Right-clicks [target].
Future<void> rightClick(WidgetTester tester, Finder target) async {
  await tester.tap(
    target,
    buttons: kSecondaryMouseButton,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pumpAndSettle();
}

void main() {
  late AantekeningStore store;
  late Directory assets;

  setUp(() {
    assets = Directory.systemTemp.createTempSync('aantekening_app_test_');
    store = AantekeningStore.inMemory(assetDirectory: assets);
  });

  tearDown(() async {
    await store.close();
    if (assets.existsSync()) assets.deleteSync(recursive: true);
  });

  /// A notebook, a section and a page with [text] on it, opened in the
  /// shell.
  Future<PageRef> openPage(
    WidgetTester tester, {
    String title = 'Lecture 1',
    String text = 'Newtons second law',
    Preferences? preferences,
  }) async {
    final notebook = await store.library.createNotebook(title: 'Physics');
    final section = await store.library.createSection(
      notebookId: notebook.id,
      title: 'Mechanics',
    );
    final created = await store.pages.createPage(
      sectionId: section.id,
      title: title,
    );
    await store.pages.saveDocument(created.id, withText(created.id, text));

    useSurface(tester, wideWindow);
    await tester.pumpWidget(shellWith(store, preferences: preferences));
    await tester.pumpAndSettle();
    await showPanes(tester);
    await tester.tap(inPanes(find.text('Physics')));
    await tester.pumpAndSettle();
    await tester.tap(inPanes(find.text('Mechanics')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Picker), matching: find.text(title)),
    );
    await tester.pumpAndSettle();
    return created;
  }

  group('the window', () {
    testWidgets('shows an empty library on first run', (tester) async {
      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(PageEditor),
          matching: find.byType(Text),
        ),
        findsNothing,
        reason: 'a tab with no page is empty',
      );

      await showPanes(tester);
      expect(find.byType(Picker), findsOneWidget);
      expect(find.text('No notebooks yet: n makes one'), findsOneWidget);
    });

    testWidgets('keeps its keys when the notes cannot be opened', (
      tester,
    ) async {
      var opening = Completer<AantekeningStore>();
      useSurface(tester, wideWindow);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeProvider.overrideWith((ref) => opening.future),
            preferencesProvider.overrideWith(
              (ref) async => Preferences.inMemory(),
            ),
          ],
          retry: (_, _) => null,
          child: MaterialApp(theme: AppTheme.desk(), home: const HomeShell()),
        ),
      );
      await tester.pump();
      Future<void> press(List<LogicalKeyboardKey> keys) async {
        for (final key in keys.take(keys.length - 1)) {
          await tester.sendKeyDownEvent(key);
        }
        await tester.sendKeyEvent(keys.last);
        for (final key in keys.take(keys.length - 1).toList().reversed) {
          await tester.sendKeyUpEvent(key);
        }
        await tester.pump(const Duration(milliseconds: 500));
      }

      const search = <LogicalKeyboardKey>[
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.keyF,
      ];
      const notebooks = <LogicalKeyboardKey>[
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.shiftLeft,
        LogicalKeyboardKey.keyE,
      ];

      // The pages summoned as the notes open, which then fail to.
      await press(notebooks);
      opening.completeError(const NotesInUse());
      await tester.pumpAndSettle();
      expect(find.text('aantekening is open already'), findsOneWidget);
      expect(find.byType(Picker), findsNothing);
      expect(KeyCatch.active, isFalse, reason: 'nothing takes the keys');

      // Summoned once they have failed to, there is nothing to show.
      await press(search);
      await press(notebooks);
      await tester.pumpAndSettle();
      expect(find.byType(Picker), findsNothing);
      expect(KeyCatch.active, isFalse);

      // Find summoned as they are tried again, and fail again.
      opening = Completer<AantekeningStore>();
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await press(search);
      opening.completeError(const NotesInUse());
      await tester.pumpAndSettle();
      expect(find.text('aantekening is open already'), findsOneWidget);
      expect(KeyCatch.active, isFalse);
    });

    testWidgets('sees to the notes when they open once tried again', (
      tester,
    ) async {
      final notebook = await store.library.createNotebook(title: 'Physics');
      final section = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Mechanics',
      );
      final rescued = await store.pages.createPage(
        sectionId: section.id,
        title: 'Kept',
      );
      store.rescued = <PageRef>[rescued];
      var tries = 0;
      useSurface(tester, wideWindow);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeProvider.overrideWith(
              (ref) async => tries++ == 0 ? throw const NotesInUse() : store,
            ),
            preferencesProvider.overrideWith(
              (ref) async => Preferences.inMemory(<String, Object?>{
                'tabs': <Object?>[
                  <String, Object?>{
                    'notebook': notebook.id,
                    'section': section.id,
                    'page': 'a page long gone',
                  },
                ],
              }),
            ),
          ],
          retry: (_, _) => null,
          child: MaterialApp(theme: AppTheme.desk(), home: const HomeShell()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('aantekening is open already'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('could not be saved last time'),
        findsOneWidget,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      expect(container.read(tabsProvider).current.pageId, isNull);
    });

    testWidgets('with no page open, Space opens the menu of what needs none', (
      tester,
    ) async {
      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store));
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(inMenu('Pages'), findsOneWidget);
      expect(inMenu('Settings'), findsOneWidget);
      expect(inMenu('Paste'), findsNothing, reason: 'nothing to paste on');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyP, character: 'p');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyP);
      await tester.pumpAndSettle();
      expect(find.byType(Picker), findsOneWidget);
    });

    testWidgets('is the page, the status line a bar along its top', (
      tester,
    ) async {
      await openPage(tester);

      final line = tester.getRect(find.byType(StatusLine));
      expect(line.topLeft, Offset.zero, reason: 'along its top');
      expect(line.width, wideWindow.width, reason: 'the whole width of it');
      final page = tester.getRect(find.byType(InfiniteCanvas));
      expect(page.top, line.bottom, reason: 'beneath the bar, not behind it');
      expect(page.left, 0, reason: 'a sheet that goes on past the window');
      expect(page.bottom, wideWindow.height);
      expect(find.byType(Picker), findsNothing, reason: 'put away');
    });

    testWidgets('a tab’s name stands in the middle of it, the cross only over '
        'its end while the pointer is on it', (tester) async {
      await openPage(tester);
      final tab = find.ancestor(
        of: tabNamed('Lecture 1'),
        matching: find.byType(AnimatedContainer),
      );
      final cross = find.descendant(
        of: find.byType(StatusLine),
        matching: find.byType(MarkButton),
      );
      final before = tester.getRect(tab.first);
      expect(
        tester.getCenter(tabNamed('Lecture 1')).dx,
        closeTo(before.center.dx, 0.5),
      );
      expect(
        tester.getCenter(tabNamed('Lecture 1')).dy,
        closeTo(before.center.dy, 0.5),
      );
      expect(cross, findsNothing);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: before.center);
      await tester.pumpAndSettle();
      expect(cross, findsOneWidget);
      expect(tester.getRect(tab.first), before, reason: 'nothing moves');
      expect(tester.getRect(cross).right, before.right);
    });

    testWidgets(
      'a row of the picker fills the band behind it, its words in the '
      'middle',
      (tester) async {
        await openPage(tester);
        await showPanes(tester);
        for (final name in <String>['Physics', 'Mechanics', 'Lecture 1']) {
          final words = inPanes(find.text(name));
          final row = tester.getRect(
            find.ancestor(of: words, matching: find.byType(InkWell)).first,
          );
          expect(row.height, Sizes.row, reason: name);
          expect(
            tester.getCenter(words).dy,
            closeTo(row.center.dy, 1),
            reason: name,
          );
        }
      },
    );

    testWidgets('opens the editor when a page is selected', (tester) async {
      await openPage(tester);

      // The page takes the keys, and the text is on the canvas itself,
      // not merely echoed in the page list's preview line.
      expect(find.bySemanticsLabel('Normal mode'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(InfiniteCanvas),
          matching: find.text('Newtons second law', findRichText: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('lists notebooks, sections and pages', (tester) async {
      final notebook = await store.library.createNotebook(title: 'Analysis');
      final section = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Series',
      );
      await store.pages.createPage(
        sectionId: section.id,
        title: 'Convergence tests',
      );

      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store));
      await tester.pumpAndSettle();
      await showPanes(tester);

      await tester.tap(inPanes(find.text('Analysis')));
      await tester.pumpAndSettle();
      await tester.tap(inPanes(find.text('Series')));
      await tester.pumpAndSettle();
      expect(inPanes(find.text('Convergence tests')), findsOneWidget);
    });

    testWidgets('creates a notebook with n', (tester) async {
      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store));
      await tester.pumpAndSettle();
      await showPanes(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.pumpAndSettle();
      // Typed in the dialog, n is the name's, not the picker's again.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.pumpAndSettle();
      expect(find.byType(PanelDialog), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(PanelDialog),
          matching: find.byType(TextField),
        ),
        'Algebra',
      );
      // Settling runs the dialog's exit animation to the end, which is where a
      // controller disposed too early would be caught being used again.
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(find.byType(PanelDialog), findsNothing);
      expect(find.byType(Picker), findsNothing, reason: 'its page is open');
      await showPanes(tester);
      expect(inPanes(find.text('Algebra')), findsOneWidget);
      expect(inPanes(find.text('Notes')), findsOneWidget);
    });
  });

  group('the picker', () {
    testWidgets('shows the page the cursor is on, which Enter stays at and '
        'Esc leaves again', (tester) async {
      final first = await openPage(tester);
      final second = await store.pages.createPage(
        sectionId: first.sectionId,
        title: 'Lecture 2',
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      container.read(libraryRevisionProvider.notifier).bump();
      await tester.pumpAndSettle();
      String? open() => container.read(selectedPageProvider);
      List<String> recent() => container.read(recentPagesProvider);
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();
      }

      await showPanes(tester);
      await press(LogicalKeyboardKey.keyJ);
      expect(open(), second.id, reason: 'shown at once');
      expect(find.byType(Picker), findsOneWidget, reason: 'to go on from');
      expect(recent().first, first.id, reason: 'only looked at');
      await press(LogicalKeyboardKey.escape);
      expect(open(), first.id, reason: 'back where one was');
      expect(find.byType(Picker), findsNothing);
      expect(container.read(tabsProvider.notifier).canGoBack, isFalse);

      await showPanes(tester);
      await press(LogicalKeyboardKey.keyJ);
      await press(LogicalKeyboardKey.enter);
      expect(open(), second.id);
      expect(find.byType(Picker), findsNothing);
      expect(recent().first, second.id);
      expect(
        container.read(tabsProvider.notifier).goBack(),
        first.id,
        reason: 'one step back, however many pages were gone past',
      );
    });

    testWidgets('is where it was after a menu over it', (tester) async {
      final notebook = await store.library.createNotebook(title: 'Physics');
      for (final title in <String>['Mechanics', 'Waves']) {
        await store.library.createSection(
          notebookId: notebook.id,
          title: title,
        );
      }
      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store));
      await tester.pumpAndSettle();
      await showPanes(tester);
      for (final key in <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyL,
        LogicalKeyboardKey.keyJ,
        LogicalKeyboardKey.space,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }
      expect(inMenu('Rename'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byType(PanelDialog),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        'Waves',
        reason: 'the cursor still on it',
      );
    });

    testWidgets('holds still as notebooks of more or fewer sections are '
        'gone through', (tester) async {
      for (final (title, sections) in <(String, int)>[
        ('Long', 12),
        ('Short', 1),
      ]) {
        final notebook = await store.library.createNotebook(title: title);
        for (var i = 0; i < sections; i++) {
          await store.library.createSection(
            notebookId: notebook.id,
            title: '$title $i',
          );
        }
      }
      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store));
      await tester.pumpAndSettle();
      await showPanes(tester);
      Rect picker() => tester.getRect(find.byType(Picker));

      await tester.tap(inPanes(find.text('Long')));
      await tester.pumpAndSettle();
      final long = picker();
      await tester.tap(inPanes(find.text('Short')));
      await tester.pumpAndSettle();
      expect(picker(), long, reason: 'not shrunk, nor moved');
    });

    testWidgets('fits a narrow window, and goes once a page is picked', (
      tester,
    ) async {
      final notebook = await store.library.createNotebook(title: 'Pocket');
      final section = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Notes',
      );
      await store.pages.createPage(sectionId: section.id, title: 'Shopping');

      useSurface(tester, phoneWindow);
      await tester.pumpWidget(shellWith(store));
      await tester.pumpAndSettle();
      await showPanes(tester);

      await tester.tap(inPanes(find.text('Pocket')));
      await tester.pumpAndSettle();
      await tester.tap(inPanes(find.text('Notes')));
      await tester.pumpAndSettle();
      await tester.tap(inPanes(find.text('Shopping')));
      await tester.pumpAndSettle();

      expect(find.byType(Picker), findsNothing);
      expect(find.byType(InfiniteCanvas), findsOneWidget);
    });

    testWidgets('shows the graph of notebooks, sections and pages', (
      tester,
    ) async {
      await openPage(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.byType(GraphPane), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(GraphPane)),
      );
      expect(
        container.read(noteGraphProvider).value!.nodes.map((n) => n.label),
        <String>['Physics', 'Mechanics', 'Lecture 1'],
      );
    });
  });

  group('titles', () {
    testWidgets('the page\'s title is its name in the list, both ways', (
      tester,
    ) async {
      await openPage(tester);
      expect(
        tester.widget<EditableText>(titleField).controller.text,
        'Lecture 1',
      );

      await showPanes(tester);
      await rightClick(tester, inPanes(find.text('Lecture 1')));
      await tester.tap(inMenu('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(PanelDialog),
          matching: find.byType(TextField),
        ),
        'Kinematics',
      );
      expect(find.text('Rename the page'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(titleField).controller.text,
        'Kinematics',
      );

      await tester.enterText(titleField, 'Dynamics');
      await tester.pump(PageTitle.typingPause);
      await tester.pumpAndSettle();
      expect(inPanes(find.text('Dynamics')), findsOneWidget);
    });

    testWidgets('a title too long for one line goes on over more, the page '
        'making room for it, and Enter leaves it', (tester) async {
      await openPage(tester);
      final canvas = find.byType(InfiniteCanvas);
      double titleHeight() =>
          tester.widget<InfiniteCanvas>(canvas).header!.frame.height;
      final oneLine = titleHeight();

      await tester.enterText(
        titleField,
        'Versuch Synthese Azofarbstoff Orange II Suspension in Wasser und '
        'Umkristallisation aus Ethanol',
      );
      await tester.pumpAndSettle();
      expect(titleHeight(), greaterThan(oneLine), reason: 'over more lines');
      final date = tester.getRect(find.byTooltip('Change the date'));
      final title = tester.getRect(find.byType(PageTitle));
      expect(date.bottom, lessThanOrEqualTo(title.bottom), reason: 'room');

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(titleField).focusNode.hasFocus,
        isFalse,
      );
      expect(
        tester.widget<EditableText>(titleField).controller.text,
        isNot(contains('\n')),
      );
    });

    testWidgets('keys typed in the title are not the page\'s shortcuts', (
      tester,
    ) async {
      await openPage(tester);
      final canvas = tester
          .widget<InfiniteCanvas>(find.byType(InfiniteCanvas))
          .controller;
      canvas.selectEverything();
      await tester.pump();

      await tester.showKeyboard(titleField);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();

      expect(canvas.tool, CanvasTool.select, reason: 'd draws');
      expect(canvas.document.elements, hasLength(1));
    });

    testWidgets('shows the date and time the page was made', (tester) async {
      await openPage(tester);
      final made = DateTime.fromMillisecondsSinceEpoch(
        (await store.pages.listAllPages()).single.createdAt,
      );
      expect(find.text(dayOf(made)), findsOneWidget);
      expect(find.text(timeOf(made)), findsOneWidget);
    });

    testWidgets('Enter in the title hands the keyboard back to the page', (
      tester,
    ) async {
      await openPage(tester);
      final canvas = tester
          .widget<InfiniteCanvas>(find.byType(InfiniteCanvas))
          .controller;

      await tester.showKeyboard(titleField);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.pump();

      expect(
        tester.widget<EditableText>(titleField).focusNode.hasFocus,
        isFalse,
      );
      expect(canvas.tool, CanvasTool.pen, reason: 'the page has it');
    });

    testWidgets('a new page is named first', (tester) async {
      await openPage(tester);
      await showPanes(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.pumpAndSettle();
      // As the last page was made: one canvas, unless chosen otherwise.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      final title = tester.widget<EditableText>(titleField);
      expect(title.controller.text, isEmpty);
      expect(title.focusNode.hasFocus, isTrue);
      expect(find.byType(Picker), findsNothing, reason: 'its page is open');
      expect(tabNamed('Untitled'), findsOneWidget);
    });
  });

  group('a new page', () {
    CanvasController canvasShown(WidgetTester tester) =>
        tester.widget<InfiniteCanvas>(find.byType(InfiniteCanvas)).controller;

    testWidgets('starts as pages on the paper chosen, and the next is '
        'offered the same', (tester) async {
      await openPage(tester);
      await showPanes(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.pumpAndSettle();
      expect(find.text('Squared'), findsNothing, reason: 'a canvas has none');
      await tester.tap(
        find.descendant(
          of: find.byType(NewPageDialog),
          matching: find.text('Pages'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Squared'));
      expect(find.text('Letter'), findsNothing, reason: 'new pages are A4');
      await tester.ensureVisible(find.text('Landscape'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Landscape'));
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      final sheets = canvasShown(tester).document.canvas.sheetsShown!;
      expect(sheets.templates, <SheetTemplate>[SheetTemplate.grid]);
      expect(sheets.size, SheetSize.a4);
      expect(sheets.orientations, <SheetOrientation>[
        SheetOrientation.landscape,
      ]);
      expect(sheets.width, greaterThan(sheets.heightOf(0)));
      expect(tabNamed('Untitled'), findsOneWidget);

      await showPanes(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.pumpAndSettle();
      expect(find.text('Squared'), findsOneWidget, reason: 'pages, as before');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(inPanes(find.text('Untitled')), findsOneWidget, reason: 'one');
    });
  });

  group('menus', () {
    testWidgets('a page\'s commands come in order', (tester) async {
      await openPage(tester);
      await showPanes(tester);

      await rightClick(tester, inPanes(find.text('Lecture 1')));

      final labels = <String>[
        'New page',
        'New subpage',
        'Cut',
        'Copy',
        'Paste',
        'Rename',
        'Delete',
      ];
      // As read: along each row, the rows from the top.
      final places = <Offset>[
        for (final label in labels) tester.getTopLeft(inMenu(label)),
      ];
      int reading(Offset a, Offset b) =>
          a.dy == b.dy ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy);
      expect(places, orderedEquals(List<Offset>.of(places)..sort(reading)));
    });

    testWidgets('a page is copied and pasted after itself', (tester) async {
      await openPage(tester);
      Finder listed(String title) => inPanes(find.text(title));

      await showPanes(tester);
      await rightClick(tester, listed('Lecture 1'));
      await tester.tap(inMenu('Copy'));
      await tester.pumpAndSettle();
      await rightClick(tester, listed('Lecture 1'));
      await tester.tap(inMenu('Paste page'));
      await tester.pumpAndSettle();

      await showPanes(tester);
      expect(listed('Lecture 1'), findsNWidgets(2));
      expect(await store.search.search('newtons'), hasLength(2));
    });

    testWidgets('deleting a section moves it to the bin, and Undo brings '
        'it back', (tester) async {
      await openPage(tester);
      await showPanes(tester);

      await rightClick(tester, inPanes(find.text('Mechanics')));
      await tester.tap(inMenu('Delete'));
      await tester.pumpAndSettle();

      expect(inPanes(find.text('Mechanics')), findsNothing);
      expect(find.text('No sections yet: n makes one'), findsOneWidget);
      expect(find.text('“Mechanics” is in the bin'), findsOneWidget);
      expect((await store.bin.list()).single.title, 'Mechanics');

      // The window's own message, with the pages open or without.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(SnackBar), matching: find.text('Undo')),
      );
      await tester.pumpAndSettle();
      await showPanes(tester);
      expect(inPanes(find.text('Mechanics')), findsOneWidget);
      expect(await store.bin.list(), isEmpty);
    });

    testWidgets('the message that something is in the bin goes by itself', (
      tester,
    ) async {
      await openPage(tester);
      await showPanes(tester);

      await rightClick(tester, inPanes(find.text('Mechanics')));
      await tester.tap(inMenu('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('“Mechanics” is in the bin'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('“Mechanics” is in the bin'), findsNothing);
    });

    testWidgets('a page that cannot be pasted says so', (tester) async {
      final page = await openPage(tester);
      await showPanes(tester);
      await rightClick(tester, inPanes(find.text('Lecture 1')));
      await tester.tap(inMenu('Copy'));
      await tester.pumpAndSettle();
      // Deleted for good meanwhile, as another computer sharing the notes
      // folder may have done.
      await store.pages.deletePage(page.id);
      await store.bin.empty();

      await rightClick(tester, inPanes(find.text('Mechanics')));
      await tester.tap(inMenu('Paste page'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('The page could not be pasted: '),
        findsOneWidget,
      );
    });

    testWidgets('the bin restores what was deleted, and deletes it for good '
        'once asked', (tester) async {
      Future<void> deleteMechanics() async {
        await showPanes(tester);
        await rightClick(tester, inPanes(find.text('Mechanics')));
        await tester.tap(inMenu('Delete'));
        await tester.pumpAndSettle();
      }

      await openPage(tester);
      await deleteMechanics();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pumpAndSettle();
      expect(find.byType(BinView), findsOneWidget);
      await tester.tap(find.text('Put back'));
      await tester.pumpAndSettle();
      expect(find.text('The bin is empty'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await showPanes(tester);
      expect(inPanes(find.text('Mechanics')), findsOneWidget);

      await deleteMechanics();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Empty the bin'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete for good'));
      await tester.pumpAndSettle();
      expect(find.text('The bin is empty'), findsOneWidget);
      expect(await store.pages.listAllPages(), isEmpty);
      expect(await store.bin.list(), isEmpty);
    });
  });

  group('search', () {
    Future<void> search(WidgetTester tester, String query) =>
        searchFor(tester, query);

    bool marked(WidgetTester tester) => tester
        .renderObjectList<RenderBlockParagraph>(find.byType(BlockParagraph))
        .any((paragraph) => paragraph.decoration.matches.isNotEmpty);

    testWidgets('opens the best match with what was found marked', (
      tester,
    ) async {
      await openPage(tester, text: 'the residue theorem');
      final other = await store.pages.createPage(
        sectionId: (await store.pages.listAllPages()).single.sectionId,
        title: 'Elsewhere',
      );
      await store.pages.saveDocument(other.id, withText(other.id, 'nothing'));
      ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
          .read(libraryRevisionProvider.notifier)
          .bump();
      await tester.pumpAndSettle();
      await showPanes(tester);
      await tester.tap(inPanes(find.text('Elsewhere')));
      await tester.pumpAndSettle();

      await search(tester, 'resid');

      expect(find.widgetWithText(LayerPane, 'Pages'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(InfiniteCanvas),
          matching: find.text('the residue theorem', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(marked(tester), isTrue);

      // Kept with Enter, they stay marked, until Esc on the page.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(FindView), findsNothing);
      expect(marked(tester), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(marked(tester), isFalse);
    });

    testWidgets('steps through the pages that match', (tester) async {
      final first = await openPage(tester, text: 'contour integral');
      final second = await store.pages.createPage(
        sectionId: first.sectionId,
        title: 'Lecture 2',
      );
      await store.pages.saveDocument(
        second.id,
        withText(second.id, 'another contour'),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );

      await search(tester, 'contour');
      final opened = container.read(selectedPageProvider);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(container.read(selectedPageProvider), isNot(opened));
      expect(marked(tester), isTrue);

      // Tab steps on too, wrapping round to the first.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(container.read(selectedPageProvider), opened, reason: 'wraps');

      // And a page listed opens with a click.
      await tester.tap(
        find.descendant(
          of: find.byType(FindView),
          matching: find.text('Lecture 2'),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(selectedPageProvider), second.id);
    });

    testWidgets('goes back to where it began, past the matches typed through', (
      tester,
    ) async {
      final start = await openPage(tester, text: 'nothing here');
      for (final (title, text) in <(String, String)>[
        ('Lecture 2', 'alpha decay'),
        ('Lecture 3', 'beta decay'),
      ]) {
        final made = await store.pages.createPage(
          sectionId: start.sectionId,
          title: title,
        );
        await store.pages.saveDocument(made.id, withText(made.id, text));
      }
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );

      // Each pause in the typing opens what matches best so far.
      await search(tester, 'alpha');
      expect(container.read(selectedPageProvider), isNot(start.id));
      final field = find.descendant(
        of: find.byType(FindView),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, 'beta');
      await tester.pump(FindView.typingPause);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(container.read(selectedPageProvider), start.id);
    });
  });

  group('trees', () {
    List<({String title, TreePlace place})> rowsOf(
      List<PageRef> pages, {
      Set<String> collapsed = const <String>{},
    }) => <({String title, TreePlace place})>[
      for (final (:item, :place) in treeRows(
        PageRef.hierarchy(pages),
        collapsed,
      ))
        (title: item.title, place: place),
    ];

    final pages = <PageRef>[
      page('child', 'Child', parentId: 'parent'),
      page('parent', 'Parent'),
      page('grandchild', 'Grandchild', parentId: 'child'),
      page('sibling', 'Sibling', parentId: 'parent'),
      page('other', 'Other'),
    ];

    test('places each row under its parent, with the lines beside it', () {
      final rows = rowsOf(pages);

      expect(rows.map((row) => row.title), <String>[
        'Parent',
        'Child',
        'Grandchild',
        'Sibling',
        'Other',
      ]);
      expect(rows.map((row) => row.place.expanded), <bool?>[
        true,
        true,
        null,
        null,
        null,
      ]);
      // The parent's line goes on past the child's subtree to the sibling,
      // and ends there.
      expect(rows[2].place.ancestors, <TreeAncestor>[
        (id: 'parent', continues: true),
        (id: 'child', continues: false),
      ]);
      expect(rows[3].place.ancestors, <TreeAncestor>[
        (id: 'parent', continues: false),
      ]);
      expect(rows[4].place.ancestors, isEmpty);
    });

    test('leaves out what lies beneath a collapsed row', () {
      final rows = rowsOf(pages, collapsed: <String>{'child'});

      expect(rows.map((row) => row.title), <String>[
        'Parent',
        'Child',
        'Sibling',
        'Other',
      ]);
      expect(rows[1].place.expanded, isFalse);
    });

    testWidgets('picking a section moves none of the rows', (tester) async {
      final notebook = await store.library.createNotebook(title: 'Physics');
      for (final title in <String>['Mechanics', 'Waves', 'Optics']) {
        await store.library.createSection(
          notebookId: notebook.id,
          title: title,
        );
      }
      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store));
      await tester.pumpAndSettle();
      await showPanes(tester);
      await tester.tap(inPanes(find.text('Physics')));
      await tester.pumpAndSettle();
      Rect optics() => tester.getRect(inPanes(find.text('Optics')));
      final before = optics();

      await tester.tap(inPanes(find.text('Mechanics')));
      await tester.pumpAndSettle();
      expect(optics(), before);
    });

    testWidgets(
      'a section in a section is set in beneath it, with a line beside',
      (tester) async {
        final notebook = await store.library.createNotebook(title: 'Physics');
        final sky = await store.library.createSection(
          notebookId: notebook.id,
          title: 'Sky',
        );
        final sun = await store.library.createSection(
          notebookId: notebook.id,
          parentId: sky.id,
          title: 'Sun',
        );
        await store.pages.createPage(sectionId: sun.id, title: 'Fusion');
        useSurface(tester, wideWindow);
        await tester.pumpWidget(shellWith(store));
        await tester.pumpAndSettle();
        await showPanes(tester);
        await tester.tap(inPanes(find.text('Physics')));
        await tester.pumpAndSettle();
        TreeRow rowOf(String name) => tester.widget<TreeRow>(
          find.ancestor(
            of: inPanes(find.text(name)),
            matching: find.byType(TreeRow),
          ),
        );
        // A chevron in place of the icon, and a line down beside what is in it.
        expect(rowOf('Sky').unfolded, isTrue);
        expect(rowOf('Sun').level, rowOf('Sky').level + 1);
        double left(String name) =>
            tester.getTopLeft(inPanes(find.text(name))).dx;
        expect(left('Sun') - left('Sky'), Sizes.indent);
        expect(
          find.descendant(
            of: find.byWidget(rowOf('Sky')),
            matching: find.byType(ThingIcon),
          ),
          findsNothing,
        );
      },
    );

    testWidgets('a click on the name of a section unfolds it, and folds the '
        'one picked', (tester) async {
      final notebook = await store.library.createNotebook(title: 'Physics');
      final mechanics = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Mechanics',
      );
      await store.library.createSection(
        notebookId: notebook.id,
        parentId: mechanics.id,
        title: 'Waves',
      );
      await store.library.createSection(
        notebookId: notebook.id,
        title: 'Optics',
      );
      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store));
      await tester.pumpAndSettle();
      await showPanes(tester);
      Future<void> click(String name) async {
        await tester.tap(inPanes(find.text(name)));
        await tester.pumpAndSettle();
      }

      await click('Physics');
      await click('Optics');
      await click('Mechanics');
      expect(find.text('Waves'), findsOneWidget, reason: 'picked, still open');
      await click('Mechanics');
      expect(find.text('Waves'), findsNothing, reason: 'folded');
      await click('Optics');
      await click('Mechanics');
      expect(find.text('Waves'), findsOneWidget, reason: 'unfolded at once');
    });

    testWidgets('a row clicked with the mouse is on its band, not on black', (
      tester,
    ) async {
      await store.library.createNotebook(title: 'Physics');
      await store.library.createNotebook(title: 'Chemistry');
      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store));
      await tester.pumpAndSettle();
      await showPanes(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      for (final name in <String>['Physics', 'Chemistry']) {
        final words = inPanes(find.text(name));
        await mouse.moveTo(tester.getCenter(words));
        await tester.pumpAndSettle();
        await mouse.down(tester.getCenter(words));
        await tester.pumpAndSettle();
        await mouse.up();
        await tester.pumpAndSettle();
        expect(
          Material.of(tester.element(words)) as RenderBox,
          isNot(
            paints..something(
              (method, arguments) => arguments.whereType<Paint>().any(
                (paint) => paint.color == const Color(0xFF000000),
              ),
            ),
          ),
          reason: name,
        );
      }
    });

    testWidgets('a section collapses by its line, and opens out again', (
      tester,
    ) async {
      final preferences = Preferences.inMemory();
      final notebook = await store.library.createNotebook(title: 'Physics');
      final mechanics = await store.library.createSection(
        notebookId: notebook.id,
        title: 'Mechanics',
      );
      final waves = await store.library.createSection(
        notebookId: notebook.id,
        parentId: mechanics.id,
        title: 'Waves',
      );
      useSurface(tester, wideWindow);
      await tester.pumpWidget(shellWith(store, preferences: preferences));
      await tester.pumpAndSettle();
      await showPanes(tester);
      await tester.tap(inPanes(find.text('Physics')));
      await tester.pumpAndSettle();
      expect(find.text('Waves'), findsOneWidget);

      // Folded by the chevron before Mechanics.
      await tester.tap(
        find
            .descendant(
              of: find.ancestor(
                of: find.text('Mechanics'),
                matching: find.byType(InkWell),
              ),
              matching: find.byType(Mark),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Waves'), findsNothing);
      expect(preferences['library.collapsed'], <String>[mechanics.id]);

      // Opening it from elsewhere, as search does, shows it again.
      ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
          .read(libraryActionsProvider)
          .openSection(notebook.id, waves.id);
      await tester.pumpAndSettle();
      expect(inPanes(find.text('Waves')), findsOneWidget);
      expect(preferences['library.collapsed'], isNull);
    });
  });

  group('tabs', () {
    ProviderContainer containerOf(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(HomeShell)));

    TabsState tabsOf(WidgetTester tester) =>
        containerOf(tester).read(tabsProvider);

    /// [text] on the page showing.
    Finder onPage(String text) => find.descendant(
      of: find.byType(InfiniteCanvas),
      matching: find.text(text, findRichText: true),
    );

    Future<void> pressWithControl(
      WidgetTester tester,
      LogicalKeyboardKey key, {
      bool shift = false,
    }) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    /// A second page beside the one [openPage] made, opened in a new tab
    /// from its menu.
    Future<PageRef> openSecondInNewTab(
      WidgetTester tester,
      PageRef first,
    ) async {
      final second = await store.pages.createPage(
        sectionId: first.sectionId,
        title: 'Lecture 2',
      );
      await store.pages.saveDocument(
        second.id,
        withText(second.id, 'Energy is conserved'),
      );
      containerOf(tester).read(libraryRevisionProvider.notifier).bump();
      await tester.pumpAndSettle();
      await showPanes(tester);
      await rightClick(tester, inPanes(find.text('Lecture 2')));
      await tester.tap(inMenu('Open in new tab'));
      await tester.pumpAndSettle();
      return second;
    }

    testWidgets('a page opens in a tab of its own, and each tab shows its '
        'own page', (tester) async {
      final first = await openPage(tester);
      final second = await openSecondInNewTab(tester, first);

      expect(tabsOf(tester).tabs, hasLength(2));
      expect(tabsOf(tester).active, 1);
      expect(onPage('Energy is conserved'), findsOneWidget);
      expect(tabNamed('Lecture 1'), findsOneWidget);
      expect(tabNamed('Lecture 2'), findsOneWidget);

      await tester.tap(tabNamed('Lecture 1'));
      await tester.pumpAndSettle();
      expect(onPage('Newtons second law'), findsOneWidget);
      expect(containerOf(tester).read(selectedPageProvider), first.id);

      // The picker picks for the tab showing, and for no other.
      await showPanes(tester);
      await tester.tap(inPanes(find.text('Lecture 2')));
      await tester.pumpAndSettle();
      expect(tabsOf(tester).tabs.map((tab) => tab.pageId), <String>[
        second.id,
        second.id,
      ]);
    });

    testWidgets('a tab shows the whole of its name while all fit, and the '
        'widest are cut short only once they do not', (tester) async {
      const long =
          'A rather long title for the lecture on the laws of thermodynamics';
      final first = await openPage(tester);
      await store.pages.createPage(sectionId: first.sectionId, title: long);
      containerOf(tester).read(libraryRevisionProvider.notifier).bump();
      await tester.pumpAndSettle();
      await showPanes(tester);
      await rightClick(tester, inPanes(find.text(long)));
      await tester.tap(inMenu('Open in new tab'));
      await tester.pumpAndSettle();
      bool cut(String title) => tester
          .renderObject<RenderParagraph>(tabNamed(title))
          .didExceedMaxLines;
      expect(cut(long), isFalse);
      expect(cut('Lecture 1'), isFalse);

      for (var i = 0; i < 5; i++) {
        await pressWithControl(tester, LogicalKeyboardKey.keyT);
      }
      expect(cut(long), isTrue, reason: 'the widest gives way');
      expect(cut('Lecture 1'), isFalse, reason: 'a short one need not');
      expect(
        tester.getRect(tabNamed(long)).right,
        lessThan(tester.getRect(find.byType(StatusLine)).right),
      );
    });

    testWidgets('a search leaves the page showing as it was built, and a '
        'page opens in one change of the tabs', (tester) async {
      final first = await openPage(tester);
      final second = await store.pages.createPage(
        sectionId: first.sectionId,
        title: 'Lecture 2',
      );
      final container = containerOf(tester);
      final built = tester.widget<PageEditor>(find.byType(PageEditor));

      container.read(searchQueryProvider.notifier).set('Newtons');
      await tester.pump();
      expect(tabsOf(tester).current.search, 'Newtons');
      expect(
        tester.widget<PageEditor>(find.byType(PageEditor)),
        same(built),
        reason: 'not built again for a search',
      );

      final changes = <TabsState>[];
      final listening = container.listen<TabsState>(
        tabsProvider,
        (_, next) => changes.add(next),
      );
      addTearDown(listening.close);
      final section = (await store.library.findSection(first.sectionId))!;
      container
          .read(libraryActionsProvider)
          .openPage(
            notebookId: section.notebookId,
            sectionId: section.id,
            pageId: second.id,
          );
      await tester.pumpAndSettle();
      expect(changes, hasLength(1));
      expect(changes.single.current.pageId, second.id);
    });

    testWidgets('each tab has a search of its own', (tester) async {
      await openPage(tester);

      await pressWithControl(tester, LogicalKeyboardKey.keyT);
      expect(tabsOf(tester).tabs, hasLength(2));
      expect(tabNamed('New tab'), findsNothing, reason: 'named by its section');
      expect(
        find.descendant(
          of: find.byType(PageEditor),
          matching: find.byType(Text),
        ),
        findsNothing,
        reason: 'a tab with no page is empty',
      );

      await searchFor(tester, 'Newtons');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(FindView), findsNothing);

      await pressWithControl(tester, LogicalKeyboardKey.tab);
      expect(tabsOf(tester).active, 0);
      expect(containerOf(tester).read(searchQueryProvider), isEmpty);

      await pressWithControl(tester, LogicalKeyboardKey.tab, shift: true);
      expect(tabsOf(tester).active, 1);
      expect(
        containerOf(tester).read(searchQueryProvider),
        'Newtons',
        reason: 'its search kept',
      );
    });

    testWidgets('Ctrl+W closes the tab showing; the last makes way for a new '
        'one', (tester) async {
      final first = await openPage(tester);
      await openSecondInNewTab(tester, first);

      await pressWithControl(tester, LogicalKeyboardKey.keyW);
      expect(tabsOf(tester).tabs.single.pageId, first.id);
      expect(onPage('Newtons second law'), findsOneWidget);

      await pressWithControl(tester, LogicalKeyboardKey.keyW);
      expect(tabsOf(tester).tabs.single.pageId, isNull);
      expect(tabNamed('New tab'), findsOneWidget);

      // The tab without a page has the keys: Space opens the menu.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(inMenu('Pages'), findsOneWidget);
    });

    testWidgets('tabs are remembered, and forget what is deleted', (
      tester,
    ) async {
      final preferences = Preferences.inMemory();
      final first = await openPage(tester, preferences: preferences);
      final second = await openSecondInNewTab(tester, first);
      expect(preferences['tabs'], <Object?>[
        containsPair('page', first.id),
        containsPair('page', second.id),
      ]);

      // Opened again, the window shows the same tabs.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(shellWith(store, preferences: preferences));
      await tester.pumpAndSettle();
      expect(tabsOf(tester).tabs.map((tab) => tab.pageId), <String>[
        first.id,
        second.id,
      ]);
      expect(onPage('Energy is conserved'), findsOneWidget);

      await containerOf(tester).read(libraryActionsProvider).delete(second);
      await tester.pumpAndSettle();
      expect(tabsOf(tester).tabs.map((tab) => tab.pageId), <String?>[
        first.id,
        null,
      ]);
    });

    testWidgets('going back to a tab finds its page where it was left', (
      tester,
    ) async {
      final first = await openPage(tester);
      final canvas = containerOf(tester);
      CanvasController view() =>
          tester.widget<InfiniteCanvas>(find.byType(InfiniteCanvas)).controller;
      view().viewport = const CanvasViewport(origin: Offset(0, 300), zoom: 1.5);
      await tester.pumpAndSettle();

      await openSecondInNewTab(tester, first);
      // From its top, the status line beside it rather than over it.
      expect(view().viewport.origin, Offset.zero);
      canvas.read(tabsProvider.notifier).activate(0);
      await tester.pumpAndSettle();
      expect(
        view().viewport,
        const CanvasViewport(origin: Offset(0, 300), zoom: 1.5),
      );
    });

    test('closing and moving tabs keeps the one showing, or its neighbour', () {
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWith(
            (ref) async => Preferences.inMemory(),
          ),
        ],
      );
      addTearDown(container.dispose);
      final tabs = container.read(tabsProvider.notifier)
        ..open()
        ..open();
      expect(container.read(tabsProvider).active, 2);

      tabs.move(2, 0);
      expect(container.read(tabsProvider).active, 0);
      tabs.close(1);
      expect(container.read(tabsProvider).active, 0);
      tabs.close(0);
      expect(container.read(tabsProvider).tabs, hasLength(1));
      expect(container.read(tabsProvider).active, 0);
      tabs
        ..open()
        ..closeOthers(0);
      expect(container.read(tabsProvider).tabs, hasLength(1));
    });

    test('tabs closed together open again, each with its way back', () {
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWith(
            (ref) async => Preferences.inMemory(),
          ),
        ],
      );
      addTearDown(container.dispose);
      final tabs = container.read(tabsProvider.notifier);
      void go(String pageId) =>
          tabs.updateCurrent((tab) => tab.choosing(TabChoice.page, pageId));
      go('a');
      go('b');
      tabs.open(notebookId: 'n', sectionId: 's', pageId: 'c');
      go('d');
      tabs
        ..activate(0)
        ..closeOthers(0);
      expect(tabs.canReopen, isTrue);

      tabs.reopen();
      expect(container.read(tabsProvider).current.pageId, 'd');
      expect(tabs.canGoBack, isTrue);
      expect(tabs.goBack(), 'c');
    });
  });

  group('snippet highlighting', () {
    test('marks the matched terms', () {
      final span = highlightedSnippet(
        'the ${SnippetMarkers.start}residue${SnippetMarkers.end} theorem',
      );
      final children = span.children!.cast<TextSpan>();

      expect(children.map((c) => c.text).join(), 'the residue theorem');
      expect(
        children.firstWhere((c) => c.text == 'residue').style?.backgroundColor,
        Palette.yellow,
      );
    });

    test('passes through text with no markers', () {
      final span = highlightedSnippet('plain text');
      expect(
        span.children!.cast<TextSpan>().map((c) => c.text).join(),
        'plain text',
      );
    });

    test('tolerates an unterminated marker', () {
      final span = highlightedSnippet('a ${SnippetMarkers.start}broken');
      expect(
        span.children!.cast<TextSpan>().map((c) => c.text).join(),
        'a broken',
      );
    });
  });
}
