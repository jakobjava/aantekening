import 'package:aantekening/src/chat/chat.dart';
import 'package:aantekening/src/chat/chat_pane.dart';
import 'package:aantekening/src/commands/app_command.dart';
import 'package:aantekening/src/commands/shortcuts.dart';
import 'package:aantekening/src/editor/page_editor.dart';
import 'package:aantekening/src/graph/graph_pane.dart';
import 'package:aantekening/src/graph/note_graph.dart';
import 'package:aantekening/src/layer/bar_choices.dart';
import 'package:aantekening/src/layer/key_tips.dart';
import 'package:aantekening/src/layer/layer_path.dart';
import 'package:aantekening/src/look/controls.dart';
import 'package:aantekening/src/look/palette.dart';
import 'package:aantekening/src/search/find_view.dart';
import 'package:aantekening/src/settings/appearance_settings.dart';
import 'package:aantekening/src/settings/pen_settings.dart';
import 'package:aantekening/src/settings/settings_pane.dart';
import 'package:aantekening/src/shell/picker.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_harness.dart' show press, typeKeys;
import 'small_library.dart';

/// What stands beside the page in a window of its own: the graph, the settings
/// and the chat (ADR 74).
void main() {
  late SmallLibrary library;
  setUp(() async => library = await SmallLibrary.made());
  tearDown(() => library.gone());

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await press(tester, key);
    await tester.pumpAndSettle();
  }

  Future<void> space(WidgetTester tester, String keys) async {
    await press(tester, LogicalKeyboardKey.space);
    await typeKeys(tester, keys);
    await tester.pumpAndSettle();
  }

  TabsState tabsOf(ProviderContainer container) => container.read(tabsProvider);

  group('a pane', () {
    testWidgets('opens beside the page with the keys; Esc gives them to the '
        'page, the same key takes them back, and then closes it', (
      tester,
    ) async {
      final container = await library.open(tester);
      await space(tester, 'g');
      final page = tester.getRect(find.byType(PageEditor));
      final graph = tester.getRect(find.byType(GraphPane));
      expect(page.right, lessThan(graph.left), reason: 'side by side');
      expect(tabsOf(container).current.pane, SidePane.graph);
      expect(tabsOf(container).notes.pageId, library.pages['Light']!.id);

      await key(tester, LogicalKeyboardKey.escape);
      expect(find.byType(GraphPane), findsOneWidget, reason: 'it stays');
      expect(tabsOf(container).current.pane, isNull);
      await space(tester, 'g');
      expect(tabsOf(container).current.pane, SidePane.graph);
      await space(tester, 'g');
      expect(find.byType(GraphPane), findsNothing);
      expect(tabsOf(container).tabs, hasLength(1));
    });

    testWidgets('is closed by q and by its cross', (tester) async {
      await library.open(tester);
      await space(tester, ',');
      expect(find.byType(SettingsPane), findsOneWidget);
      await typeKeys(tester, 'q');
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPane), findsNothing);

      await space(tester, ',');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPane), findsNothing);
      expect(find.byType(PageEditor), findsOneWidget);
    });

    testWidgets('gives way to another in the same place', (tester) async {
      final container = await library.open(tester);
      await space(tester, 'g');
      await space(tester, ',');
      expect(find.byType(SettingsPane), findsOneWidget);
      expect(find.byType(GraphPane), findsNothing);
      expect(tabsOf(container).notes.pageId, library.pages['Light']!.id);
      await space(tester, 'g');
      expect(find.byType(GraphPane), findsOneWidget);
      expect(find.byType(SettingsPane), findsNothing);
      expect(find.byType(PageEditor), findsOneWidget);
    });

    testWidgets('lies in the grey as the page does, both casting a shadow '
        'between them', (tester) async {
      // Tests draw none otherwise.
      debugDisableShadows = false;
      await library.open(tester);
      await space(tester, ',');
      final page = tester.getRect(find.byType(PageEditor));
      final layer =
          RendererBinding.instance.renderViews.first.debugLayer! as OffsetLayer;
      final seen = (await tester.runAsync(() async {
        final image = await layer.toImage(
          Rect.fromLTWH(page.right + Sizes.sheetGap / 2, page.center.dy, 1, 1),
        );
        final bytes = await image.toByteData();
        image.dispose();
        return bytes!.getUint8(0);
      }))!;
      debugDisableShadows = true;
      expect(seen, lessThan((Palette.side.r * 255).round() - 8));
    });

    testWidgets('has the menu, Find and the commands as the page has', (
      tester,
    ) async {
      final container = await library.open(tester);
      await space(tester, 'g');
      await key(tester, LogicalKeyboardKey.space);
      expect(find.byType(LayerPath), findsOneWidget);
      expect(find.text('Beside it'), findsOneWidget);
      await typeKeys(tester, 'p');
      expect(find.byType(Picker), findsOneWidget);
      await key(tester, LogicalKeyboardKey.escape);
      await typeKeys(tester, '/');
      expect(find.byType(FindView), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(FindView),
          matching: find.byType(TextField),
        ),
        'flour',
      );
      await tester.pump(FindView.typingPause);
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.enter);
      expect(library.showing(container), 'Sourdough');
      expect(find.byType(GraphPane), findsOneWidget, reason: 'still beside');
    });

    testWidgets('names its keys as ? is pressed, and always if so set', (
      tester,
    ) async {
      await library.open(tester);
      await space(tester, 'g');
      expect(find.byType(KeyHint), findsNothing);
      await typeKeys(tester, '?');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(GraphPane),
          matching: find.byType(KeyHint),
        ),
        findsWidgets,
      );
      await typeKeys(tester, '?');
      await tester.pumpAndSettle();
      expect(find.byType(KeyHint), findsNothing);
    });

    testWidgets('is there again as the app opens, among the tabs', (
      tester,
    ) async {
      final container = await library.open(
        tester,
        settings: <String, Object?>{
          'tabs': <Object?>[
            library.tabOn('Light'),
            <String, Object?>{'pane': 'graph'},
            // As the chat was kept before.
            <String, Object?>{'chat': true},
            // And something a newer app may have there.
            <String, Object?>{'pane': 'telescope'},
          ],
        },
      );
      expect(
        <SidePane?>[for (final tab in tabsOf(container).tabs) tab.pane],
        <SidePane?>[null, SidePane.graph, SidePane.chat, null],
      );
    });
  });

  group('the graph', () {
    /// The page the graph's cursor would go to, going each way in turn from
    /// where it is, for a test to go there however the graph is laid out.
    Future<String> elsewhere(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      final before = library.showing(container);
      for (final way in <String>['h', 'j', 'k', 'l', 'h', 'j', 'k', 'l']) {
        await typeKeys(tester, way);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();
        if (library.showing(container) != before) break;
      }
      return library.showing(container);
    }

    testWidgets('has every notebook, section and page', (tester) async {
      final container = await library.open(tester);
      await space(tester, 'g');
      expect(
        container.read(noteGraphProvider).value!.nodes.map((n) => n.label),
        unorderedEquals(<String>[
          'Physics',
          'Kitchen',
          'Optics',
          'Bread',
          ...library.pages.keys,
        ]),
      );
      expect(find.text('4 pages in 2 notebooks'), findsOneWidget);
    });

    testWidgets('has the page follow its cursor; Esc goes back, Enter stays '
        'and gives the page the keys', (tester) async {
      final container = await library.open(tester);
      await space(tester, 'g');
      expect(await elsewhere(tester, container), isNot('Light'));
      expect(tabsOf(container).current.pane, SidePane.graph);
      expect(tabsOf(container).tabs, hasLength(2), reason: 'in the same tab');
      await key(tester, LogicalKeyboardKey.escape);
      expect(library.showing(container), 'Light');
      expect(tabsOf(container).current.pane, isNull);

      await space(tester, 'g');
      final there = await elsewhere(tester, container);
      expect(there, isNot('Light'));
      await key(tester, LogicalKeyboardKey.enter);
      expect(library.showing(container), there);
      expect(tabsOf(container).current.pane, isNull, reason: 'the page’s keys');
      expect(find.byType(GraphPane), findsOneWidget);

      // One step back is the page it was gone from.
      container.read(commandHandlersProvider).run(AppCommand.back);
      await tester.pumpAndSettle();
      expect(library.showing(container), 'Light');
    });

    testWidgets('zooms with + and -, all of it in view with 0', (tester) async {
      await library.open(tester);
      await space(tester, 'g');
      await typeKeys(tester, '++-0');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('the settings', () {
    testWidgets('go from page to page, and along the rows of one', (
      tester,
    ) async {
      final container = await library.open(tester);
      await space(tester, ',');
      expect(find.byType(AppearanceSettings), findsOneWidget);

      // Into the page, to the bar, which goes from side to side.
      await typeKeys(tester, 'l.');
      await tester.pumpAndSettle();
      expect(container.read(barSideProvider), BarSide.bottom);
      await typeKeys(tester, '3');
      await tester.pumpAndSettle();
      expect(container.read(barSideProvider), BarSide.left);
      expect(library.preferences['bar.side'], BarSide.left.name);
      await typeKeys(tester, ',,');
      await tester.pumpAndSettle();
      expect(container.read(barSideProvider), BarSide.top);

      // Down to whether the page moves; Enter takes the next.
      await typeKeys(tester, 'j');
      await key(tester, LogicalKeyboardKey.enter);
      expect(container.read(pageGivesProvider), PageGives.stays);

      // Back to the pages, and to the next.
      await typeKeys(tester, 'hj');
      await tester.pumpAndSettle();
      expect(find.byType(PenSettingsPage), findsOneWidget);
      await typeKeys(tester, 'K');
      await tester.pumpAndSettle();
      expect(find.byType(AppearanceSettings), findsOneWidget);
    });

    testWidgets('are pressed by the pointer too', (tester) async {
      final container = await library.open(tester);
      await space(tester, ',');
      await tester.tap(find.text('Always'));
      await tester.pumpAndSettle();
      expect(container.read(keyTipsProvider), KeyTips.always);
      expect(find.byType(KeyHint), findsWidgets, reason: 'at once');

      await tester.tap(find.text('Pen'));
      await tester.pumpAndSettle();
      expect(find.byType(PenSettingsPage), findsOneWidget);
      final before = tester
          .widget<InfiniteCanvas>(find.byType(InfiniteCanvas))
          .shapesOnHold;
      await tester.ensureVisible(find.byType(SwitchKnob));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchKnob));
      await tester.pumpAndSettle();
      expect(
        tester.widget<InfiniteCanvas>(find.byType(InfiniteCanvas)).shapesOnHold,
        !before,
        reason: 'the page beside it follows',
      );
    });

    testWidgets('leave what is typed in a field alone; Esc is done with it', (
      tester,
    ) async {
      final container = await library.open(tester);
      container
          .read(settingsShownProvider.notifier)
          .show(SettingsPage.keyboard, within: true);
      container.read(tabsProvider.notifier).showPane(SidePane.settings);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(SettingsPane),
          matching: find.byType(TextField),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyQ, character: 'q');
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPane), findsOneWidget, reason: 'typed');
      await key(tester, LogicalKeyboardKey.escape);
      expect(tabsOf(container).current.pane, SidePane.settings);
      await typeKeys(tester, 'q');
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPane), findsNothing);
    });

    testWidgets('are along the top where there is little room', (tester) async {
      await library.open(tester, window: const Size(760, 600));
      await space(tester, ',');
      final first = tester.getRect(find.text('Appearance').first);
      final second = tester.getRect(find.text('Pen').first);
      expect(second.left, greaterThan(first.right));
      await typeKeys(tester, 'l');
      await tester.pumpAndSettle();
      expect(find.byType(PenSettingsPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the chats about something', () {
    setUp(() async {
      await library.store.chats.saveChat(
        const ChatRef(
          id: 'c1',
          agent: 'claudeCode',
          title: 'Why is the image upside down?',
          createdAt: 1,
          updatedAt: 1,
        ),
        const <Object?>[],
      );
      await library.store.chats.addNotes(
        'c1',
        ChatNotes(read: <String>[library.pages['Light']!.id]),
      );
    });

    testWidgets('are a key away in Pages, for a page and what it is in', (
      tester,
    ) async {
      for (final to in <String>['', 'h', 'hh']) {
        final container = await library.open(tester);
        await space(tester, 'p$to');
        await typeKeys(tester, 'c');
        await tester.pumpAndSettle();
        expect(find.text('Why is the image upside down?'), findsOneWidget);
        await typeKeys(tester, '1');
        await tester.pumpAndSettle();
        expect(find.byType(Picker), findsNothing);
        expect(find.byType(ChatPane), findsOneWidget);
        expect(container.read(chatProvider).id, 'c1');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('are found by their words', (tester) async {
      final container = await library.open(tester);
      await typeKeys(tester, '/');
      await tester.enterText(
        find.descendant(
          of: find.byType(FindView),
          matching: find.byType(TextField),
        ),
        'upside',
      );
      await tester.pump(FindView.typingPause);
      await tester.pumpAndSettle();
      expect(find.text('Chats'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.enter);
      expect(tabsOf(container).current.pane, SidePane.chat);
      expect(container.read(chatProvider).id, 'c1');
    });
  });
}
