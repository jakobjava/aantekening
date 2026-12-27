/// What a tab is called, and its sign; and the window after the one showing.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/chat.dart';
import '../look/line_icon.dart';
import '../providers.dart';
import 'library_menu.dart' show pageTitleOrPlaceholder;
import 'tabs.dart';

/// The sign of [pane], where a page would be drawn small.
LineIcon paneIcon(SidePane pane) => switch (pane) {
  SidePane.chat => LineIcon.chat,
  SidePane.graph => LineIcon.graph,
  SidePane.settings => LineIcon.settings,
};

/// What [tab] is called: what is open in it.
final tabTitleProvider = Provider.autoDispose.family<String, NoteTab>((
  ref,
  tab,
) {
  if (tab.pane case final pane?) {
    if (pane != SidePane.chat) return pane.label;
    // Named as the chat is, once it has been asked something.
    final chat = ref.watch(
      chatProvider(tab.chatId!).select((chat) => chat.name),
    );
    return chat == null || chat.isEmpty ? 'Chat' : 'Chat: $chat';
  }
  if (tab.pageId case final pageId?) {
    final page = ref.watch(pageProvider(pageId)).value;
    return page == null ? '' : pageTitleOrPlaceholder(page.title);
  }
  if (tab.sectionId case final sectionId?) {
    return ref.watch(sectionProvider(sectionId)).value?.title ?? '';
  }
  if (tab.notebookId case final notebookId?) {
    final notebooks = ref.watch(notebooksProvider).value;
    return notebooks
            ?.where((notebook) => notebook.id == notebookId)
            .firstOrNull
            ?.title ??
        '';
  }
  return 'New tab';
});

/// What the window is called: what is open first, then the app. Null while
/// what is open is still being read, for the window to keep its name.
final windowTitleProvider = Provider.autoDispose<String?>((ref) {
  final tab = ref.watch(tabsProvider.select((tabs) => tabs.current));
  if (!tab.hasChoice && tab.pane == null) return 'aantekening';
  final open = ref.watch(tabTitleProvider(tab));
  return open.isEmpty ? null : '$open – aantekening';
});
