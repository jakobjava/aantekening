part of 'library_pane.dart';

/// What the library does to what the cursor is on: opens it, here, beside
/// or in another app; makes, renames, deletes and moves it; and tags.
extension _Actions on _LibraryPaneState {
  // ------------------------------------------------------------------ tags

  void _showTag(String? tag) =>
      ref.read(timelineTagProvider.notifier).show(tag);

  /// Narrows the recent list to the tag [by] one along from the one
  /// chosen: every page comes before the first tag.
  void _stepTag(int by) {
    final tags = ref.read(tagsProvider).value ?? const <TagCount>[];
    final names = <String?>[null, for (final (:name, pages: _) in tags) name];
    final at = names.indexOf(ref.read(timelineTagProvider));
    _showTag(names[(at + by).clamp(0, names.length - 1)]);
  }

  /// Tags the page the cursor is on.
  void _tagPage() {
    final page = _page;
    if (page == null) return;
    unawaited(editPageTags(context, ref, pageId: page.id, title: page.title));
  }

  Future<void> _tagMenu(String tag) =>
      showCommandMenu(context, <List<MenuCommand>>[
        <MenuCommand>[
          MenuCommand('Show its pages', () => _showTag(tag)),
          MenuCommand('Rename the tag …', () => unawaited(_renameTag(tag))),
          MenuCommand(
            'Take the tag off every page …',
            () => unawaited(_removeTag(tag)),
          ),
        ],
      ]);

  Future<void> _renameTag(String tag) =>
      runReported(context, 'The tag could not be renamed', () async {
        final name = await promptForName(
          context,
          title: 'Rename #$tag',
          hint: tag,
          initial: tag,
          action: 'Rename',
        );
        if (name == null) return;
        await ref.read(libraryActionsProvider).renameTag(tag, name);
        if (TagRepository.normalize(name) case final renamed?) {
          _showTag(renamed);
        }
      });

  Future<void> _removeTag(String tag) => runReported(
    context,
    'The tag could not be taken off',
    () async {
      final pages = (ref.read(tagsProvider).value ?? const <TagCount>[])
          .where((each) => each.name == tag)
          .firstOrNull
          ?.pages;
      final have = switch (pages) {
        1 => 'One page has it. ',
        final count? => '$count pages have it. ',
        null => '',
      };
      final sure = await showAppDialog<bool>(
        context: context,
        builder: (context) => PanelDialog(
          title: Text('Take #$tag off every page?'),
          content: Text('${have}The pages stay as they are, without the tag.'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Take it off'),
            ),
          ],
        ),
      );
      if (sure != true) return;
      await ref.read(libraryActionsProvider).removeTag(tag);
      _showTag(null);
    },
  );

  // ------------------------------------------------------------------ open

  TabsController get _tabs => ref.read(tabsProvider.notifier);

  /// Leaves the library: the tab shows its page again.
  void _leave() => _tabs.leaveLibrary(widget.tabId);

  /// What the cursor is on: a page, file or chat opened in this tab; a
  /// section unfolded or folded; a notebook gone into.
  void _enter() {
    if (_on == LibraryFocus.recent) {
      final entry = _entry;
      if (entry == null) return;
      // What it happened to: what an agent changed opens, not its chat;
      // what went into the bin is found there.
      if (entry.page case final page?) {
        unawaited(_openPage(page));
      } else if (entry.file case final file?) {
        unawaited(openSectionFile(context, ref, file));
      } else if (entry.chat case final chat?) {
        unawaited(_openChat(chat));
      } else if (entry.kind == ActivityKind.binned) {
        unawaited(showBin(context));
      }
      return;
    }
    final row = _row;
    if (row == null) return;
    switch (row.kind) {
      case LibraryRowKind.notebook:
        _notebook == null ? _into(row.key) : _up();
      case LibraryRowKind.section:
        if (row.unfolded != null) {
          ref.read(unfoldedSectionsProvider.notifier).toggle(row.key);
        }
      case LibraryRowKind.page:
        unawaited(_openPage(row.node! as PageRef));
      case LibraryRowKind.file:
        unawaited(openSectionFile(context, ref, row.node! as FileRef));
      case LibraryRowKind.chat:
        unawaited(_openChat(row.chat!));
      case LibraryRowKind.heading:
        break;
    }
  }

  /// The page the cursor is on, in either list.
  PageRef? get _page => _on == LibraryFocus.recent
      ? _entry?.page
      : switch (_row?.node) {
          final PageRef page => page,
          _ => null,
        };

  Future<String?> _notebookOf(PageRef page) async {
    if (_notebook case final notebook?) return notebook;
    final section = await ref.read(sectionProvider(page.sectionId).future);
    return section?.notebookId;
  }

  Future<void> _openPage(PageRef page) async {
    final notebook = await _notebookOf(page);
    if (notebook == null || !mounted) return;
    ref
        .read(libraryActionsProvider)
        .openPage(
          notebookId: notebook,
          sectionId: page.sectionId,
          pageId: page.id,
        );
    // The page it was on already: still the library's until it is left.
    _leave();
  }

  /// Opens the page the cursor is on in a split beside this tab, or
  /// [stacked] beneath it; the library stays.
  Future<void> _openBeside({required bool stacked}) async {
    final page = _page;
    if (page == null) return;
    final notebook = await _notebookOf(page);
    if (notebook == null || !mounted) return;
    _tabs.openBeside(
      notebookId: notebook,
      sectionId: page.sectionId,
      pageId: page.id,
      stacked: stacked,
    );
  }

  /// Shows [chat] in the chat, beside the page the tab shows again —
  /// asking first if the agent is at work in another.
  Future<void> _openChat(ChatRef chat) async {
    if (!await _mayLeaveChat(chat)) return;
    await ref.read(chatProvider.notifier).openChat(chat.id);
    if (!mounted) return;
    _leave();
    _tabs.showChat();
  }

  /// Goes on with [chat] in its agent's own app (ADR 60).
  Future<void> _handOver(ChatRef chat) async {
    if (!await _mayLeaveChat(chat)) return;
    final controller = ref.read(chatProvider.notifier);
    await controller.openChat(chat.id);
    final problem = await controller.handOver();
    if (problem != null && mounted) context.say(problem);
  }

  /// Whether the chat shown may give way to [chat]: not without asking
  /// while its agent is still at work.
  Future<bool> _mayLeaveChat(ChatRef chat) async {
    final state = ref.read(chatProvider);
    if (state.id == chat.id || state.phase != ChatPhase.working) return true;
    final go = await showAppDialog<bool>(
      context: context,
      builder: (context) => PanelDialog(
        title: Text('${state.agent.label} is still at work'),
        content: const Text(
          'Opening another chat stops it, and what it has not finished is '
          'lost. Its chat is kept.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Stop it and open'),
          ),
        ],
      ),
    );
    return go == true && mounted;
  }

  // ---------------------------------------------------------------- change

  /// The notebook, section, page or file the cursor is on.
  TreeNode? get _node =>
      _on == LibraryFocus.recent ? (_entry?.page ?? _entry?.file) : _row?.node;

  /// Makes something new, as the picker's column does, of the kind the
  /// cursor is on: a notebook among all of them; a section beside the one
  /// the cursor is on, or in the notebook, on its row; a page in the
  /// section of the page, file or chat the cursor is on. [beneath], a
  /// subsection or a subpage of the section or page the cursor is on.
  void _create({bool beneath = false}) {
    final notebook = _notebook;
    final node = _row?.node;
    switch (node) {
      case Notebook() when notebook == null && !beneath:
      case null when notebook == null && !beneath:
        unawaited(createNamedNotebook(context, ref));
      case Notebook() when notebook != null:
        unawaited(createNamedSection(context, ref, notebookId: notebook));
      case final Section section:
        unawaited(
          createNamedSection(
            context,
            ref,
            notebookId: section.notebookId,
            parentId: beneath ? section.id : section.parentId,
          ),
        );
      case final PageRef page:
        unawaited(
          createChosenPage(
            context,
            ref,
            sectionId: page.sectionId,
            parentId: beneath ? page.id : page.parentId,
          ),
        );
      default:
        final sectionId = _row?.sectionId;
        if (sectionId != null && !beneath) {
          unawaited(createChosenPage(context, ref, sectionId: sectionId));
        }
    }
  }

  /// What [_create] makes from where the cursor is, [beneath] or not, as
  /// its key is named; null where it makes nothing.
  String? _newOf({required bool beneath}) {
    final node = _row?.node;
    if (_notebook == null) return beneath ? null : 'New notebook';
    return switch (node) {
      Notebook() => beneath ? null : 'New section',
      Section() => beneath ? 'New subsection' : 'New section',
      PageRef() => beneath ? 'New subpage' : 'New page',
      _ when _row?.sectionId != null && !beneath => 'New page',
      _ => null,
    };
  }

  /// Moves what the cursor is on [by] one, down or up, among its own:
  /// the notebooks, the sections or the pages beside it, or its section's
  /// files.
  void _shift(int by) {
    final row = _row;
    final moved = row?.node;
    if (row == null || moved == null) return;
    bool among(LibraryRow other) =>
        other.kind == row.kind &&
        switch ((moved, other.node)) {
          (final Section a, final Section b) => a.parentId == b.parentId,
          (final PageRef a, final PageRef b) =>
            a.sectionId == b.sectionId && a.parentId == b.parentId,
          (final FileRef a, final FileRef b) => a.sectionId == b.sectionId,
          (Notebook(), Notebook()) => _notebook == null,
          _ => false,
        };
    final own = _rows.where(among).toList();
    final at = own.indexWhere((each) => each.key == row.key);
    final to = at + by;
    if (at < 0 || to < 0 || to >= own.length) return;
    arrangeReported(context, ref, moved, own[to].node!, above: by < 0);
  }

  /// The list the cursor is in, to order: the notebooks, the sections, the
  /// pages, or the files.
  OrderedList? get _ordered => switch (_row?.node) {
    Notebook() when _notebook == null => OrderedList.notebooks,
    Section() => OrderedList.sections,
    PageRef() => OrderedList.pages,
    FileRef() => OrderedList.files,
    _ => null,
  };

  /// How the list the cursor is in is ordered, to choose from.
  KeyLayer _orders() {
    final list = _ordered ?? OrderedList.pages;
    final order = ref.read(listOrderProvider(list));
    final keys = galleryKeys(ListOrder.values.length);
    return KeyLayer.of('Order of the ${list.name}', <KeyAction>[
      for (final (index, choice) in ListOrder.values.indexed)
        KeyAction(
          keys[index],
          choice.label,
          run: () => ref.read(listOrderProvider(list).notifier).choose(choice),
          checked: choice == order,
        ),
    ]);
  }

  void _rename() {
    if (_node case final node?) {
      unawaited(renameNamed(context, ref, node, asking: 'Rename'));
    }
  }

  void _delete() {
    if (_node case final node?) unawaited(deleteToBin(context, ref, node));
  }

  void _clip({required bool cut}) {
    final node = _node;
    if (node == null || node is Notebook) return;
    final actions = ref.read(libraryActionsProvider);
    cut ? actions.cut(node) : actions.copy(node);
  }

  void _paste() {
    final node = _node;
    if (node != null && ref.read(libraryActionsProvider).canPaste(node)) {
      pasteOnto(context, ref, node)();
    }
  }

  void _menu() {
    switch (_node) {
      case final FileRef file:
        unawaited(showFileMenu(context, ref, file));
      case final TreeNode node:
        unawaited(showLibraryMenu(context, ref, node));
      case null:
        break;
    }
  }
}
