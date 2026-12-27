/// Looking at pages from the layer, and from the graph: the page the cursor is
/// on there shows at once, in place of the one open, or its tab in place of the
/// one showing, and either stays or gives way to what there was again (ADR 70).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shell/library_actions.dart';
import '../shell/tabs.dart';
import 'layer.dart';

/// The page being looked at, by id — an empty one for a tab — or null while none
/// is. The pages passed through are no steps to go back to, and none of them was
/// opened lately: only the one stayed at is.
class PageLook extends Notifier<String?> {
  /// How long the cursor rests on a page before it shows: a key held goes
  /// past many of them.
  static const Duration _rest = Duration(milliseconds: 70);

  /// The tab as it was before the first page looked at.
  NoteTab? _from;

  /// The tab that showed, and the one beside it, before the first looked at,
  /// by id.
  ({int showing, int? beside})? _tabsFrom;
  Timer? _waiting;

  /// The page this put there last, to be told from one opened otherwise.
  String? get put => _put;
  String? _put;

  @override
  String? build() {
    ref
      ..onDispose(() => _waiting?.cancel())
      ..listen(layerProvider.select((layer) => layer.isOpen), (_, open) {
        if (!open) stay();
      });
    return null;
  }

  TabsController get _tabs => ref.read(tabsProvider.notifier);

  /// Shows the page [pageId] in a moment, or with [now] at once, unless the
  /// cursor has gone on by then.
  void at({
    required String notebookId,
    required String sectionId,
    required String pageId,
    bool now = false,
  }) {
    _waiting?.cancel();
    void show() {
      final tabs = ref.read(tabsProvider);
      final tab = tabs.notes;
      if (tab.pageId == pageId) return;
      // What stands alone has no page to put another in the place of.
      if (tabs.notesIndex == null && !now) return;
      _from ??= tab;
      _put = pageId;
      state = pageId;
      _tabs.replacing(
        () => ref
            .read(libraryActionsProvider)
            .openPage(
              notebookId: notebookId,
              sectionId: sectionId,
              pageId: pageId,
            ),
      );
    }

    now ? show() : _waiting = Timer(_rest, show);
  }

  /// Shows the tab [id] in a moment, or with [now] at once, unless the cursor
  /// has gone on by then.
  void atTab(int id, {bool now = false}) {
    _waiting?.cancel();
    void show() {
      final tabs = ref.read(tabsProvider);
      final from = _tabsFrom ??= (
        showing: tabs.current.id,
        beside: tabs.besideTab?.id,
      );
      state ??= '';
      _tabs.look(id, from: from.showing, beside: from.beside);
    }

    now ? show() : _waiting = Timer(_rest, show);
  }

  /// Opens the page [pageId] in the split beside the tab there was before any
  /// page was looked at, or [stacked] beneath it, and takes the layer away.
  void openBeside({
    required String notebookId,
    required String sectionId,
    required String pageId,
    required bool stacked,
  }) {
    back();
    _tabs.openBeside(
      notebookId: notebookId,
      sectionId: sectionId,
      pageId: pageId,
      stacked: stacked,
    );
    ref.read(layerProvider.notifier).close();
  }

  /// Opens the page [pageId] in a tab of its own, and takes the layer away.
  void openInNewTab(String pageId) {
    back();
    unawaited(ref.read(libraryActionsProvider).openIdInNewTab(pageId));
    ref.read(layerProvider.notifier).close();
  }

  /// Puts back what there was before any page was looked at.
  void back() {
    _waiting?.cancel();
    if (_tabsFrom case final tabs?) {
      _tabsFrom = null;
      _tabs.look(tabs.showing, from: tabs.showing, beside: tabs.beside);
      state = null;
    }
    final from = _from;
    if (from == null) return;
    _from = null;
    _put = from.pageId;
    if (ref.read(tabsProvider).notes.id == from.id) {
      _tabs.replacing(
        () => _tabs.updateCurrent(
          // What is searched for there stays as it is by now.
          (tab) => tab.pageId == from.pageId ? tab : from.searching(tab.search),
        ),
      );
    }
    state = null;
  }

  /// Stays at the page looked at, the one before it a step back, and gives it
  /// the keys — unless, without [keys], what it was looked at from keeps them.
  void stay({bool keys = true}) {
    if (!ref.mounted) return;
    _waiting?.cancel();
    if (_tabsFrom != null) {
      _tabsFrom = null;
      state = null;
    }
    final from = _from;
    if (from == null) return;
    _from = null;
    if (from.pageId case final page?) _tabs.cameFrom(from.id, page);
    if (keys) _tabs.toNotes();
    state = null;
  }
}

final pageLookProvider = NotifierProvider<PageLook, String?>(PageLook.new);
