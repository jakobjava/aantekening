/// What the window's own commands do: the tabs, the picker and the search,
/// going from page to page, making and naming things, and the settings.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/chat_pane.dart';
import '../chat/chats.dart';
import '../commands/app_command.dart';
import '../commands/shortcuts.dart';
import '../editor/agent_changes_view.dart';
import '../editor/page_minimap.dart';
import '../files/backup_settings.dart';
import '../files/bin_view.dart';
import '../files/pdf_export.dart';
import '../providers.dart';
import '../search/find_view.dart';
import '../search/found.dart' show commandSign;
import '../settings/settings_pane.dart';
import '../spelling/spelling.dart';
import '../timeline/recent_view.dart';
import '../timeline/tags_dialog.dart';
import 'library_actions.dart';
import 'library_menu.dart';
import 'new_page_dialog.dart';
import 'picker.dart';
import 'tabs.dart';
import 'window_menu.dart';

/// The commands the window carries out, for [CommandHandlers], acting in
/// [context] through [ref].
///
/// The page editor carries out the page's own commands; everything else
/// is here.
Map<AppCommand, CommandAction> windowCommands(
  BuildContext context,
  WidgetRef ref,
) {
  TabsController tabs() => ref.read(tabsProvider.notifier);
  LibraryActions library() => ref.read(libraryActionsProvider);
  NoteTab tab() => ref.read(tabsProvider).notes;

  /// Whether the notes are open, or opening: the window shows only why
  /// they could not be opened otherwise, with no picker or Find in
  /// it to take the keys they would catch.
  bool notesThere() {
    final store = ref.read(storeProvider);
    return store.isLoading || !store.hasError;
  }

  CommandAction settings(SettingsPage page) =>
      CommandAction(() => showSettings(ref, page), enabled: notesThere);

  /// Shows what stands beside the page, or takes it away.
  CommandAction beside(SidePane pane) =>
      CommandAction(() => tabs().togglePane(pane), enabled: notesThere);

  /// Goes to the page [take] gives, if it is still there.
  Future<void> travel(String? Function() take) async {
    final pageId = take();
    if (pageId == null) return;
    if (!await library().openPageId(pageId)) tabs().cancelTravel();
  }

  /// Splits the window; a new tab beside the page, with nothing chosen
  /// yet, has the picker open on it to choose a page.
  void split({required bool stacked}) {
    tabs().split(stacked: stacked);
    if (tab().pageId == null) showPicker(ref);
  }

  Future<void> savePdf() async {
    final store = await ref.read(storeProvider.future);
    final page = await store.pages.findPage(tab().pageId!);
    if (page != null && context.mounted) await exportPdf(context, page);
  }

  Future<void> deletePage() async {
    final pageId = tab().pageId;
    if (pageId == null) return;
    final page = await ref.read(pageProvider(pageId).future);
    if (page == null || !context.mounted) return;
    await deleteToBin(context, ref, page);
  }

  Future<void> tagPage() async {
    final pageId = tab().pageId;
    if (pageId == null) return;
    final page = await ref.read(pageProvider(pageId).future);
    if (page == null || !context.mounted) return;
    await editPageTags(context, ref, pageId: page.id, title: page.title);
  }

  return <AppCommand, CommandAction>{
    AppCommand.goTo: CommandAction(() => showFind(ref), enabled: notesThere),
    AppCommand.commands: CommandAction(
      () => showFind(ref, typed: commandSign),
      enabled: notesThere,
    ),
    AppCommand.back: CommandAction(
      () => unawaited(travel(tabs().goBack)),
      enabled: () => tabs().canGoBack,
    ),
    AppCommand.forward: CommandAction(
      () => unawaited(travel(tabs().goForward)),
      enabled: () => tabs().canGoForward,
    ),
    AppCommand.previousPage: CommandAction(
      () => unawaited(library().stepPage(-1)),
      enabled: () => tab().sectionId != null,
    ),
    AppCommand.nextPage: CommandAction(
      () => unawaited(library().stepPage(1)),
      enabled: () => tab().sectionId != null,
    ),
    AppCommand.previousSection: CommandAction(
      () => unawaited(library().stepSection(-1)),
      enabled: () => tab().notebookId != null,
    ),
    AppCommand.nextSection: CommandAction(
      () => unawaited(library().stepSection(1)),
      enabled: () => tab().notebookId != null,
    ),
    AppCommand.newTab: CommandAction(() => tabs().open()),
    AppCommand.closeTab: CommandAction(() => tabs().closeShowing()),
    AppCommand.reopenTab: CommandAction(
      () => tabs().reopen(),
      enabled: () => tabs().canReopen,
    ),
    AppCommand.nextTab: CommandAction(() => tabs().step(1)),
    AppCommand.splitSideBySide: CommandAction(() => split(stacked: false)),
    AppCommand.splitStacked: CommandAction(() => split(stacked: true)),
    AppCommand.unsplit: CommandAction(
      () => tabs().unsplit(),
      enabled: () => ref.read(tabsProvider).beside != null,
    ),
    AppCommand.otherPane: CommandAction(
      () => tabs().toBeside(),
      enabled: () => ref.read(tabsProvider).beside != null,
    ),
    AppCommand.previousTab: CommandAction(() => tabs().step(-1)),
    // Where no page has the keys, whose own menu has more in it.
    AppCommand.menu: CommandAction(
      () => WindowMenu(ref).open(context),
      enabled: notesThere,
    ),
    // The picker of what has the keys: the chats', in the chat.
    AppCommand.notebooks: CommandAction(
      () => ref.read(tabsProvider).current.pane == SidePane.chat
          ? unawaited(pickChat(context, ref))
          : showPicker(ref),
      enabled: notesThere,
    ),
    AppCommand.search: CommandAction(() => showFind(ref), enabled: notesThere),
    AppCommand.graph: beside(SidePane.graph),
    AppCommand.timeline: CommandAction(
      () => showRecent(ref),
      enabled: notesThere,
    ),
    AppCommand.newPage: CommandAction(
      () => unawaited(
        createChosenPage(context, ref, sectionId: tab().sectionId!),
      ),
      enabled: () => tab().sectionId != null,
    ),
    AppCommand.newSubpage: CommandAction(
      () => unawaited(
        createChosenPage(
          context,
          ref,
          sectionId: tab().sectionId!,
          parentId: tab().pageId,
        ),
      ),
      enabled: () => tab().sectionId != null && tab().pageId != null,
    ),
    AppCommand.newSection: CommandAction(
      () => unawaited(
        createNamedSection(context, ref, notebookId: tab().notebookId!),
      ),
      enabled: () => tab().notebookId != null,
    ),
    AppCommand.newNotebook: CommandAction(
      () => unawaited(createNamedNotebook(context, ref)),
    ),
    AppCommand.renamePage: CommandAction(
      () => ref.read(titleFocusProvider.notifier).request(tab().pageId!),
      enabled: () => tab().pageId != null,
    ),
    AppCommand.pageTags: CommandAction(
      () => unawaited(tagPage()),
      enabled: () => tab().pageId != null,
    ),
    AppCommand.deletePage: CommandAction(
      () => unawaited(deletePage()),
      enabled: () => tab().pageId != null,
    ),
    AppCommand.pagePreview: CommandAction(
      () => ref.read(minimapProvider.notifier).toggle(),
    ),
    AppCommand.agentChanges: CommandAction(
      () => ref.read(agentOverlayProvider.notifier).toggle(),
    ),
    AppCommand.spelling: CommandAction(() {
      final spelling = ref.read(spellingProvider);
      ref.read(spellingProvider.notifier).setEnabled(!spelling.enabled);
    }),
    AppCommand.settings: beside(SidePane.settings),
    AppCommand.chat: beside(SidePane.chat),
    AppCommand.newChat: CommandAction(
      () => ref.read(chatsProvider).begin(),
      enabled: notesThere,
    ),
    AppCommand.chatTab: CommandAction(
      () => tabs().turnPane(SidePane.chat),
      enabled: () => notesThere() && tabs().canTurn(SidePane.chat),
    ),
    AppCommand.keyboardShortcuts: settings(SettingsPage.keyboard),
    AppCommand.dictionaries: settings(SettingsPage.spelling),
    AppCommand.files: settings(SettingsPage.files),
    AppCommand.importNotes: settings(SettingsPage.files),
    AppCommand.savePdf: CommandAction(
      () => unawaited(savePdf()),
      enabled: () => tab().pageId != null,
    ),
    AppCommand.bin: CommandAction(() => showBin(ref), enabled: notesThere),
    AppCommand.backUpNow: CommandAction(
      () => unawaited(ref.read(backupsProvider.notifier).backUpNow()),
    ),
  };
}
