/// What the menu offers wherever it is opened, on a page or in what stands
/// beside one: going to other notes, what shows beside the page, and the app
/// itself.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/chat.dart';
import '../chat/chat_news.dart';
import '../commands/app_command.dart';
import '../commands/shortcuts.dart';
import '../layer/key_tips.dart';
import '../layer/layer.dart';
import '../layer/menu_sights.dart';
import '../look/line_icon.dart';
import '../modes/mode_keys.dart';
import '../preferences.dart';
import '../search/find_view.dart';
import 'library_actions.dart';
import 'picker.dart';
import 'tabs.dart';
import 'tabs_view.dart';

/// Builds the menu's groups that need no page, running commands through [ref]'s
/// handlers.
class WindowMenu {
  const WindowMenu(this.ref);

  final WidgetRef ref;

  /// What a menu opened with Space is called.
  static const String title = 'Space';

  /// The menu as it is where no page has the keys.
  KeyLayer menu() => KeyLayer(title, <KeyGroup>[go, beside, app()], start: 'p');

  /// Opens it, as Space does.
  void open(BuildContext context) =>
      openKeyLayer(context, pressed: ModeKey.space, layer: menu, atOnce: true);

  /// [key] — or any of [also] — running [command], named as it is, as it
  /// can just now.
  KeyAction command(
    String key,
    AppCommand command, {
    String? label,
    List<String> also = const <String>[],
    LineIcon? icon,
    Widget? note,
    Widget? detail,
    String? field,
    bool listed = true,
  }) {
    final action = ref.read(commandHandlersProvider)[command];
    return KeyAction(
      key,
      label ?? command.label,
      run: () => ref.read(commandHandlersProvider).run(command),
      also: also,
      enabled: action?.isEnabled ?? false,
      icon: icon,
      note: note,
      detail: detail,
      field: field,
      listed: listed,
    );
  }

  KeyGroup get go {
    final before = ref.read(pagesBeforeProvider).firstOrNull;
    return KeyGroup(title: 'Go', cards: true, share: 1.5, <KeyAction>[
      command(
        '/',
        AppCommand.search,
        icon: LineIcon.find,
        field: FindView.asks,
      ),
      // Pages from the chat as well, where the picker's own key has the chats.
      KeyAction(
        'p',
        'Pages',
        run: () => showPicker(ref),
        icon: LineIcon.pages,
        note: const PageCountSight(),
        detail: const WhereSight(),
      ),
      command(
        'o',
        AppCommand.timeline,
        icon: LineIcon.recent,
        detail: const RecentSight(),
      ),
      KeyAction(
        't',
        'Tabs',
        run: () => showTabs(ref),
        icon: LineIcon.tabs,
        note: Said('${ref.read(tabsProvider).tabs.length}'),
        detail: const TabsSight(),
      ),
      KeyAction(
        ModeKey.space,
        'The page before',
        run: before == null
            ? () {}
            : () => unawaited(
                ref.read(libraryActionsProvider).openPageId(before),
              ),
        enabled: before != null,
        icon: LineIcon.before,
        detail: before == null ? null : PageSight(before),
      ),
      command('P', AppCommand.goTo, label: 'A page by name …', listed: false),
      command(':', AppCommand.commands, label: 'Commands …', listed: false),
    ]);
  }

  /// What [AppCommand.chatTab] does just now.
  String get chatTurned =>
      ref.read(tabsProvider.notifier).isApart(SidePane.chat)
      ? 'The chat beside the page'
      : 'The chat in a tab of its own';

  /// How many chats wait for one or are at work, or else whom a new one is with.
  String get _chatSaid {
    final news = ref.read(chatNewsProvider).values;
    final waiting = news.where((each) => each.waits).length;
    if (waiting > 0) return '$waiting to look at';
    if (news.isNotEmpty) return '${news.length} at work';
    return agentChosen(ref.read(preferencesProvider).value).label;
  }

  KeyGroup get beside => KeyGroup(title: 'Beside it', share: 0.72, <KeyAction>[
    command('g', AppCommand.graph, icon: LineIcon.graph),
    command('c', AppCommand.chat, icon: LineIcon.chat, note: Said(_chatSaid)),
    command('C', AppCommand.chatTab, label: chatTurned, listed: false),
    KeyAction(
      'w',
      'Window',
      layer: windowKeys,
      icon: LineIcon.window,
      note: Said(ref.read(tabsProvider).beside == null ? 'one page' : 'split'),
    ),
  ]);

  /// The app itself; [among], what else belongs there where it is opened.
  KeyGroup app({KeyAction? among}) => KeyGroup(
    title: 'App',
    share: 0.72,
    <KeyAction>[
      KeyAction(
        'n',
        'New',
        layer: newKeys,
        icon: LineIcon.add,
        note: const SectionSight(),
      ),
      command('b', AppCommand.bin, icon: LineIcon.bin, note: const BinSight()),
      ?among,
      command(',', AppCommand.settings, icon: LineIcon.settings),
      KeyAction(
        '?',
        'Key tips',
        run: ref.read(layerProvider.notifier).toggleTips,
        stays: true,
        icon: LineIcon.keys,
        note: const TipsSaid(),
      ),
    ],
  );

  KeyLayer newKeys() => KeyLayer.of('New', <KeyAction>[
    command('p', AppCommand.newPage, label: 'Page'),
    command('s', AppCommand.newSubpage, label: 'Subpage'),
    command('S', AppCommand.newSection, label: 'Section'),
    command('N', AppCommand.newNotebook, label: 'Notebook'),
    command('t', AppCommand.newTab, label: 'Tab'),
    command('c', AppCommand.newChat, label: 'Chat'),
  ]);

  /// Splitting the window between two pages, and going between them.
  KeyLayer windowKeys() => KeyLayer('Window', <KeyGroup>[
    KeyGroup(<KeyAction>[
      command('v', AppCommand.splitSideBySide, label: 'Side by side'),
      command('s', AppCommand.splitStacked, label: 'One above the other'),
      command('q', AppCommand.unsplit, label: 'One page'),
      command('c', AppCommand.chatTab, label: chatTurned),
    ]),
    KeyGroup(<KeyAction>[
      command(
        'w',
        AppCommand.otherPane,
        also: const <String>['h', 'j', 'k', 'l'],
      ),
    ]),
  ]);
}
