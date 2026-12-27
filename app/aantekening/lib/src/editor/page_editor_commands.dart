part of 'page_editor.dart';

/// The page's commands and the keys that run them.
extension _Commands on _PageEditorState {
  /// Whether a page is showing, for the page's commands to act on.
  bool get _pageShowing => _ready;

  /// Whether [pageId], open as something began that waits — on a dialog,
  /// the clipboard, a download — is open and read still, for what it
  /// brings to go on it rather than on whatever page is open by then.
  bool _stillOn(String? pageId) =>
      mounted && _ready && pageId != null && widget.pageId == pageId;

  /// Shows the page as pages, or as one canvas, whichever it is not.
  void _toggleLayout() {
    _stopEditing();
    _controller.setLayout(
      _controller.fold == null ? NoteLayout.pages : NoteLayout.canvas,
    );
  }

  /// Sets the page as new pages are set, or, if it is, as the pages made
  /// before are.
  void _switchTypeface() {
    _stopEditing();
    final set = _controller.document.canvas.typeface;
    _controller.setTypeface(
      set == PageTypefaces.current
          ? PageTypefaces.unsaid
          : PageTypefaces.current,
    );
  }

  /// Asks what the sheet to add after the one at [after] is printed with,
  /// and which way up it is turned — as that one is, unless another is
  /// chosen — then adds it, and shows it.
  Future<void> _addSheet({required int after}) async {
    final pageId = widget.pageId;
    final sheets = _controller.document.canvas.sheetsShown;
    if (sheets == null) return;
    final chosen = await chooseSheet(
      context,
      title: 'Add a sheet after sheet ${after + 1}',
      selected: sheets.templates[after],
      size: sheets.size,
      orientation: sheets.orientationOf(after),
      action: 'Add',
    );
    if (chosen == null || !_stillOn(pageId)) return;
    _controller.insertSheet(
      after + 1,
      chosen.template,
      orientation: chosen.orientation,
    );
    _controller.reveal(
      _controller.document.canvas.sheetsShown!.bandOf(after + 1),
    );
  }

  /// Whether the sheet in view can move [by] one, up or down.
  bool _canMoveSheet(int by) {
    final fold = _controller.fold;
    if (fold == null) return false;
    final to = _controller.currentSheet + by;
    return to >= 0 && to < fold.count;
  }

  /// Moves the sheet in view [by] one, up or down, and follows it.
  void _moveSheet(int by) {
    if (!_canMoveSheet(by)) return;
    final to = _controller.currentSheet + by;
    _controller
      ..moveSheet(to - by, to)
      ..reveal(_controller.document.canvas.sheetsShown!.bandOf(to));
  }

  /// Shows the sheets of the page in the layer.
  void _showSheets() => showSheets(
    ref,
    canvas: _controller,
    pageId: widget.pageId!,
    work: (
      add: (after) => _addSheet(after: after),
      delete: _deleteSheet,
      paper: _layers.paper,
    ),
  );

  /// Takes away [sheet], or the one in view, saying so, with a way to put it back:
  /// for as long as nothing else is done to the page, so that what is
  /// undone is the deleting, not what came after it, on this page or the
  /// next.
  void _deleteSheet([int? which]) {
    final sheet = which ?? _controller.currentSheet;
    final before = _controller.document;
    _controller.removeSheet(sheet);
    final deleted = _controller.document;
    if (identical(deleted, before)) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showUndoable('Sheet ${sheet + 1} is deleted', () {
          if (!_disposed && identical(_controller.document, deleted)) {
            _controller.undo();
          }
        });
  }

  /// Page-level shortcuts: those of editing what is on the page, and the
  /// page's commands bound to keys the window does not catch — plain
  /// letters, and those typing takes. A text box being edited has them
  /// first, so typing never switches tools.
  Map<ShortcutActivator, VoidCallback> _shortcuts(
    ShortcutBindings bindings,
  ) => <ShortcutActivator, VoidCallback>{
    const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
        _controller.undo,
    const SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true):
        _controller.redo,
    const SingleActivator(LogicalKeyboardKey.keyY, control: true):
        _controller.redo,
    const SingleActivator(LogicalKeyboardKey.delete): _deleteSelection,
    const SingleActivator(LogicalKeyboardKey.backspace): _deleteSelection,
    const SingleActivator(LogicalKeyboardKey.escape): () {
      _stopEditing();
      _controller.clearSelection();
      _pdfPick.value = null;
    },
    const SingleActivator(LogicalKeyboardKey.keyM): _formulaShortcut,
    const SingleActivator(LogicalKeyboardKey.keyM, control: true):
        _formulaShortcut,
    const SingleActivator(LogicalKeyboardKey.equal, alt: true):
        _formulaShortcut,
    const SingleActivator(LogicalKeyboardKey.keyC, control: true): () =>
        unawaited(_copySelection()),
    const SingleActivator(LogicalKeyboardKey.keyX, control: true): () =>
        unawaited(_copySelection(cut: true)),
    const SingleActivator(LogicalKeyboardKey.keyV, control: true): () =>
        unawaited(_paste()),
    const SingleActivator(
      LogicalKeyboardKey.keyV,
      control: true,
      shift: true,
    ): () =>
        unawaited(_paste(textOnly: true)),
    const SingleActivator(LogicalKeyboardKey.keyA, control: true):
        _selectEverything,
    for (final MapEntry(key: command, value: action) in _pageCommands.entries)
      for (final chord in bindings.of(command))
        if (!chord.worksAnywhere) chord.activator: action.run,
  };

  /// [bindings], doing nothing while the page before is still in view: they
  /// are for the one that is on its way.
  Map<ShortcutActivator, VoidCallback> _onceReady(
    Map<ShortcutActivator, VoidCallback> bindings,
  ) => <ShortcutActivator, VoidCallback>{
    for (final MapEntry(:key, :value) in bindings.entries)
      key: () {
        if (_ready) value();
      },
  };

  /// Moves the selection by [delta] page units, as m and the arrows do.
  void _nudge(Offset delta) {
    if (_editingId != null) return;
    _controller.translateSelection(delta);
  }

  void _deleteSelection() {
    // The box being edited is selected so its handles show, but a key that
    // reaches the page while it has lost focus must not delete it.
    if (_editingId != null) return;
    _controller.deleteSelection();
  }

  /// Selects everything on the page. Reached from a text box only where it
  /// had nothing left to select, whose caret goes as the page takes over.
  void _selectEverything() {
    _stopEditing();
    _controller
      ..setTool(CanvasTool.select)
      ..selectEverything();
  }

  /// Takes up [tool]: anything but the select tool ends typing.
  void _selectTool(CanvasTool tool) {
    if (tool != CanvasTool.select) _stopEditing();
    _controller.setTool(tool);
  }

  void _formulaShortcut() => _insertFormula();
}
