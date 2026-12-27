part of 'picker.dart';

/// What the picker does to the notebooks, sections and pages in it —
/// making, renaming, deleting, moving them — and to itself.
extension _Actions on _PickerState {
  /// Makes something new in the column: a notebook, a section of the
  /// notebook, a page of the section — or with [beneath], a subsection or a
  /// subpage of the one the cursor is on.
  void _create({bool beneath = false}) {
    final notebook = _cursorOf(_Column.notebooks);
    final section = _cursorOf(_Column.sections);
    switch (_column) {
      case _Column.notebooks:
        unawaited(createNamedNotebook(context, ref));
      case _Column.sections:
        if (notebook == null) return;
        unawaited(
          createNamedSection(
            context,
            ref,
            notebookId: notebook,
            parentId: beneath ? section : null,
          ),
        );
      case _Column.pages:
        if (section == null) return;
        unawaited(
          createChosenPage(
            context,
            ref,
            sectionId: section,
            parentId: beneath ? _cursorOf(_Column.pages) : null,
          ),
        );
    }
  }

  Future<void> _rename() async {
    final node = _nodeAt(_column);
    if (node != null) await renameNamed(context, ref, node, asking: 'Rename');
  }

  void _delete() {
    final node = _nodeAt(_column);
    if (node != null) unawaited(deleteToBin(context, ref, node));
  }

  void _clip({required bool cut}) {
    final node = _nodeAt(_column);
    if (node == null || node is Notebook) return;
    final actions = ref.read(libraryActionsProvider);
    cut ? actions.cut(node) : actions.copy(node);
  }

  void _paste() {
    final node = _nodeAt(_column);
    if (node != null && ref.read(libraryActionsProvider).canPaste(node)) {
      pasteOnto(context, ref, node)();
    }
  }

  /// Moves the row the cursor is on [by] one, down or up, among its
  /// neighbours: past what lies beneath it.
  void _shift(int by) {
    final rows = _rowsOf(_column);
    final at = rows.indexWhere((row) => row.node.id == _cursorOf(_column));
    if (at < 0) return;
    final moved = rows[at].node;
    final to = rows
        .skip(by > 0 ? at + 1 : 0)
        .take(by > 0 ? rows.length : at)
        .where((row) => !_beneath(row, moved));
    final beside = by > 0 ? to.firstOrNull : to.lastOrNull;
    if (beside == null) return;
    arrangeReported(context, ref, moved, beside.node, above: by < 0);
  }

  /// What can be done to the row the cursor is on.
  void _menu() {
    final node = _nodeAt(_column);
    if (node != null) unawaited(showLibraryMenu(context, ref, node));
  }

  /// Opens the page the cursor is on in the split beside the tab showing,
  /// or [stacked] beneath it, with the keys of the split.
  void _openBeside({required bool stacked}) {
    final notebook = _cursorOf(_Column.notebooks);
    if (_nodeAt(_Column.pages) case final PageRef page when notebook != null) {
      _look.openBeside(
        notebookId: notebook,
        sectionId: page.sectionId,
        pageId: page.id,
        stacked: stacked,
      );
    }
  }

  /// Opens the page the cursor is on in a tab of its own.
  void _openInNewTab() {
    if (_nodeAt(_Column.pages) case final PageRef page) {
      _look.openInNewTab(page.id);
    }
  }

  /// The chats that read, made or changed what the cursor is on, or something in
  /// it, to go to one of them.
  Future<void> _chats() async {
    final node = _nodeAt(_column);
    if (node == null) return;
    final beneath = node is Section ? _rowsOf(_Column.pages) : const <Never>[];
    final kept = (await ref.read(storeProvider.future)).chats;
    final chats = node is Notebook
        ? await kept.listChats(notebookId: node.id)
        : await kept.chatsAbout(<String>[
            node.id,
            for (final row in beneath) row.node.id,
          ]);
    if (!mounted || !ref.read(layerProvider).places.contains(widget.place)) {
      return;
    }
    if (chats.isEmpty) return context.say('No chat has been about it');
    final keys = galleryKeys(chats.length);
    _layer.onTop(
      () => openKeyLayer(
        context,
        pressed: 'c',
        layer: () => KeyLayer.of('Its chats', <KeyAction>[
          for (final (index, key) in keys.indexed)
            KeyAction(
              key,
              chats[index].title,
              run: () {
                _layer.close();
                unawaited(openKeptChat(context, chats[index].id));
              },
            ),
        ]),
      ),
    );
  }
}
