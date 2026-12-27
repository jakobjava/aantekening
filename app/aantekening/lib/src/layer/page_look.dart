/// Looking at pages from the layer: the page the cursor is on there shows at
/// once, in place of the one open, and either stays or gives way to that one
/// again (ADR 70).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shell/library_actions.dart';
import '../shell/tabs.dart';
import 'layer.dart';

/// The page being looked at, by id, or null while none is. The pages passed
/// through are no steps to go back to, and none of them was opened lately:
/// only the one stayed at is.
class PageLook extends Notifier<String?> {
  /// How long the cursor rests on a page before it shows: a key held goes
  /// past many of them.
  static const Duration _rest = Duration(milliseconds: 70);

  /// The tab as it was before the first page looked at.
  NoteTab? _from;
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
      if (tab.pageId == pageId && !tab.library) return;
      // The chat alone has no page to put another in the place of.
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

  /// Puts back the page there was before any was looked at.
  void back() {
    _waiting?.cancel();
    final from = _from;
    if (from == null) return;
    _from = null;
    _put = from.pageId;
    if (ref.read(tabsProvider).notes.id == from.id) {
      _tabs.replacing(
        () => _tabs.updateCurrent(
          (tab) => tab.pageId == from.pageId && tab.library == from.library
              ? tab
              : from,
        ),
      );
    }
    state = null;
  }

  /// Stays at the page looked at: the one before it is a step back.
  void stay() {
    _waiting?.cancel();
    final from = _from;
    if (from == null) return;
    _from = null;
    final tab = ref.read(tabsProvider).notes;
    if (from.pageId case final page? when tab.id == from.id) {
      _tabs.cameFrom(page);
    }
    state = null;
  }
}

final pageLookProvider = NotifierProvider<PageLook, String?>(PageLook.new);
