part of 'page_editor.dart';

/// Reading the page, saving it, and following changes made to it elsewhere.
extension _Storage on _PageEditorState {
  /// How long to wait after the last edit before writing to disk.
  ///
  /// Long enough that a burst of typing or a drawn stroke is one write, short
  /// enough that no meaningful work is at risk if the app stops.
  static const Duration _autosaveDelay = Duration(milliseconds: 700);

  /// Reads the open page into the canvas.
  Future<void> _load() async {
    final pageId = widget.pageId!;
    _update(() {
      _loading = true;
      _error = null;
    });
    final before = _head;
    _head = <ProviderSubscription<Object?>>[
      ref.listenManual(pageProvider(pageId), (_, _) {}),
      ref.listenManual(pageTagsProvider(pageId), (_, _) {}),
      ref.listenManual(pageColourProvider(pageId), (_, _) {}),
    ];
    for (final each in before) {
      each.close();
    }
    try {
      final AantekeningStore store =
          _store ?? await ref.read(storeProvider.future);
      _store = store;
      final stored = await store.pages.loadDocument(pageId);
      // Another page may have been opened while this one was read.
      if (!mounted || pageId != widget.pageId) return;
      // Open beside itself, the page is as the other pane has it, saved yet
      // or not.
      final twin = _twin;
      final page =
          twin?._sharedDocument ??
          _withoutEmptyTextBoxes(stored ?? PageDocument.empty(id: pageId));
      // Formulas are stored as LaTeX; older pages held some in Simple
      // syntax, which are translated once and saved that way — as is content
      // from before pages had a top-left corner, moved onto the page.
      final document = MathStorage.withLatexFormulas(page).withContentOnPage();
      // The window of a formula typed in on the page before goes with it.
      _textController.formulaField.value = null;
      _controller.loadDocument(document);
      _pdfPick.value = null;
      if (_views[pageId] case final view?) _controller.viewport = view;
      if (twin != null) _follow(twin);
      if (!identical(document, page)) unawaited(_persist(pageId, document));
      _update(() {
        _loading = false;
        _ready = true;
        _read++;
      });
      // A link followed to a place on this page shows it once the page is
      // laid out.
      WidgetsBinding.instance.addPostFrameCallback((_) => _meetRevealRequest());
    } on Object catch (error) {
      if (!mounted || pageId != widget.pageId) return;
      _update(() {
        _error = 'This page could not be opened: $error';
        _loading = false;
        _seen = null;
      });
    }
  }

  /// Brings the place a followed link points at into view, and picks it,
  /// once its page is showing.
  void _meetRevealRequest() {
    // Closed before the page was laid out, it has nothing to show.
    if (!mounted) return;
    final link = ref.read(revealRequestProvider);
    if (link == null || link.id != widget.pageId || !_ready) return;
    ref.read(revealRequestProvider.notifier).done();
    final id = link.elementId;
    final element = id == null ? null : _controller.elementById(id);
    if (element == null) return;
    final words = link.words;
    final block = link.block;
    _update(() {
      _revealed = words == null || block == null
          ? null
          : (
              elementId: element.id,
              words: (block: block, from: words.from, to: words.to),
            );
    });
    _controller
      ..reveal(element.bounds)
      ..select(element.id);
  }

  /// Drops text boxes with nothing in them, which an interrupted session or
  /// an undo can leave behind invisibly.
  static PageDocument _withoutEmptyTextBoxes(PageDocument document) =>
      document.withElementsRemoved(<String>{
        for (final element in document.elements)
          if (element is TextElement && TextBoxEditor.isEmpty(element.blocks))
            element.id,
      });

  /// Called on every change to the page and the view — every frame of
  /// scrolling among them — so it rebuilds nothing itself: the canvas and
  /// the status line each listen for what they show.
  void _onCanvasChanged() {
    _shareWithTwin();
    _syncMode();
    if (_revealed case final revealed?
        when !_controller.selection.contains(revealed.elementId)) {
      _update(() => _revealed = null);
    }
    if (_ringedTo case final ringed?
        when !_controller.selection.contains(ringed)) {
      _ringedTo = null;
      _ring.value = null;
    }
    final tool = _controller.tool;
    if (tool.draws) _lastInkTool = tool;
    // The pen as it is now is the pen the next page is drawn on with.
    if (!_takingPens) {
      ref
          .read(inkPensProvider.notifier)
          .keep(_controller.penSettings, _controller.highlighterSettings);
    }
    _syncBoxFormatting();

    final editingId = _editingId;
    final editing = editingId == null
        ? null
        : _controller.elementById(editingId);
    if (editingId != null && editing == null) {
      final caret = _caretBefore;
      if (caret != null && caret.id == editingId) {
        // Undo took back the first words written at the caret: it is a
        // caret again.
        _placed.add(editingId);
        _controller.addElement(caret, recordUndo: false, markDirty: false);
        return;
      }
      // The box was removed from under the caret — by undo, say.
      _editingId = null;
      _placed.remove(editingId);
      _syncBoxFormatting();
      if (mounted) _update(() {});
    } else if (editingId != null &&
        _placed.contains(editingId) &&
        !_holdsNothing(editingId)) {
      // Redo wrote the words back: a box again.
      _placed.remove(editingId);
      _controller.select(editingId);
      return;
    }
    final selection = _controller.selection;
    // Anything else picked on the page — by a drag across the paper, say —
    // ends typing in the box, and stays picked.
    if (editingId != null &&
        selection.isNotEmpty &&
        !(selection.length == 1 && selection.contains(editingId))) {
      _stopEditing(keepSelection: true);
    }

    // Until the page has been read, the canvas still holds the one before.
    // The save waits for a pause in the editing, not in the scrolling.
    final pageId = widget.pageId;
    final document = _controller.document;
    if (pageId == null ||
        !_ready ||
        !_controller.isDirty ||
        identical(document, _autosaveFor)) {
      return;
    }
    _autosaveFor = document;
    _autosave?.cancel();
    _autosave = Timer(_autosaveDelay, () {
      unawaited(_persist(pageId, _controller.document));
    });
  }

  Future<void> _openFile(BlockEmbed file) async {
    final store = _store;
    if (store == null) return;
    final opened = await openAttachedFile(store, file);
    if (!mounted) return;
    final message = switch (opened) {
      OpenedFile.opened => null,
      OpenedFile.runsCode =>
        'This file is a program, or would run one, so it is not opened '
            'from a note. Save a copy to open it yourself if you trust it.',
      OpenedFile.failed => 'The file could not be opened.',
    };
    if (message != null) {
      ScaffoldMessenger.maybeOf(context)?.showMessage(message);
    }
  }

  /// Saves a copy of the attached [file] where the person chooses, saying
  /// so if it could not be.
  Future<void> _saveFile(BlockEmbed file) async {
    final store = _store;
    if (store == null) return;
    try {
      await saveAttachedFile(store, file);
    } on Object catch (error) {
      if (mounted) _showMessage('The file could not be saved: $error');
    }
  }

  /// Saves the open page now, if it has changes, finishing when it has and
  /// every save under way before it has — of a page left, or of the editor
  /// closed: as the app does before it stops. Throws if what is on them
  /// could neither be saved nor rescued.
  Future<void> _saveOpenPage() async {
    final earlier = List.of(_underWay);
    final pageId = _disposed ? null : widget.pageId;
    if (pageId != null && _ready && _controller.isDirty) {
      _autosave?.cancel();
      if (!await _persist(pageId, _controller.document)) {
        throw StateError('“${_controller.document.id}” could not be saved');
      }
    }
    if ((await Future.wait(earlier)).contains(false)) {
      throw StateError('a page left could not be saved');
    }
  }

  /// Takes in a change another computer made to the open page: shows it in
  /// place, where it is being looked at, if nothing has been changed here;
  /// otherwise — or if something is changed while it is read — keeps it as
  /// a page of its own before this one's changes are saved over it, and
  /// says so.
  Future<void> _onChangedElsewhere(FolderChanges? changes) async {
    final pageId = widget.pageId;
    if (changes == null || pageId == null || !changes.pages.contains(pageId)) {
      return;
    }
    // Open beside itself with changes not yet saved there, the page is
    // kept from being changed under them there.
    if (_twin?._controller.isDirty ?? false) return;
    final store = _store;
    if (!_ready || store == null) {
      // Still being read: read again, to be sure it is their version.
      await _load();
      return;
    }
    if (!_controller.isDirty) {
      final before = _controller.document;
      final PageDocument? stored;
      try {
        stored = await store.pages.loadDocument(pageId);
      } on Object {
        return;
      }
      if (!mounted || pageId != widget.pageId || stored == null) return;
      if (identical(_controller.document, before) && !_controller.isDirty) {
        final view = _controller.viewport;
        _controller
          ..loadDocument(
            MathStorage.withLatexFormulas(_withoutEmptyTextBoxes(stored))
                .withContentOnPage(),
          )
          ..viewport = view;
        _tellOfAgentChanges(before, stored);
        return;
      }
      // Changed here while their version was read.
    }
    final kept = await store.pages.keepVersion(
      pageId,
      note: 'changed elsewhere',
    );
    _libraryRevision.bump();
    if (!mounted || kept == null) return;
    ScaffoldMessenger.maybeOf(context)?.showMessage(
      'This page was changed on another computer while you were '
      'editing it. Their version is kept as “${kept.title}”.',
    );
  }

  /// Says what an agent changed, if [after] holds a change [before] did
  /// not: who, and why, with the list of changes to undo it from.
  void _tellOfAgentChanges(PageDocument before, PageDocument after) {
    final known = <String>{for (final change in before.agentChanges) change.id};
    final fresh = <AgentChange>[
      for (final change in after.agentChanges)
        if (!known.contains(change.id)) change,
    ];
    if (fresh.isEmpty || !mounted) return;
    final last = fresh.last;
    final why = last.why.isEmpty ? '' : ': ${last.why}';
    ScaffoldMessenger.maybeOf(context)?.showMessage(
      fresh.length == 1
          ? '${last.by} changed this page$why.'
          : '${last.by} and others changed this page.',
      action: (
        label: 'Show',
        run: () => unawaited(showAgentChanges(context, _controller)),
      ),
    );
  }

  /// Saves the open page now, as Ctrl+S does.
  void _saveNow() {
    final pageId = widget.pageId;
    if (pageId == null || !_ready) return;
    _autosave?.cancel();
    unawaited(_persist(pageId, _controller.document));
  }

  /// Writes [document] to disk, saying whether what it holds is safe: saved,
  /// or — if it could not be — rescued, to be put back into the notes the
  /// next time they are opened. Under way, it is among [_underWay].
  ///
  /// Also called from [dispose] for the final save, so it touches neither
  /// `ref` nor the widget once the widget is gone.
  Future<bool> _persist(String pageId, PageDocument document) {
    final save = _write(pageId, document);
    _underWay.add(save);
    return save.whenComplete(() => _underWay.remove(save));
  }

  /// Writes [document] to disk, as [_persist] says.
  Future<bool> _write(String pageId, PageDocument document) async {
    final store = _store;
    // Nothing can have been edited on a page that never loaded.
    if (store == null) return true;
    if (!_disposed) _saving.value = true;
    // A caret placed is not saved: it is nothing yet.
    final saved = _placed.isEmpty
        ? document
        : document.withElementsRemoved(_placed);
    try {
      await store.pages.saveDocument(pageId, saved);
      // What was rescued of it before is in what was saved now.
      if (_rescued.remove(pageId)) store.rescue.release(pageId);
      if (!_disposed && pageId == widget.pageId) {
        _controller.markSaved(document);
        // A save that failed before has now been made good.
        if (_error != null) _update(() => _error = null);
      }
      // The page list shows previews derived from the body, so it has to be
      // refreshed once the save lands.
      _contentsRevision.bump();
      return true;
    } on Object catch (error) {
      var rescued = false;
      try {
        await store.rescuePage(saved);
        _rescued.add(pageId);
        rescued = true;
      } on Object {
        // Said below: nothing more can be done here.
      }
      if (!_disposed) {
        _update(
          () => _error = rescued
              ? 'This page could not be saved: $error. What is on it is '
                    'kept safe, and is put back when aantekening next opens.'
              : 'This page could not be saved: $error',
        );
      }
      return rescued;
    } finally {
      if (!_disposed) _saving.value = false;
    }
  }
}
