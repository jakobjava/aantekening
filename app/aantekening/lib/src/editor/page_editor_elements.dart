part of 'page_editor.dart';

/// What each element on the page is shown with, and the word a search
/// brings into view.
extension _Elements on _PageEditorState {
  /// The text box holding the first word [highlight] finds, reading down the
  /// page: the one brought into view.
  ///
  /// It is asked after every change to the page, while a letter is typed
  /// with the search's words marked, say: only the boxes changed since are
  /// looked through again.
  String? _firstMatchIn(SearchTerms? highlight) {
    if (highlight == null) return null;
    final document = _controller.document;
    if (identical(document, _matchedDocument) &&
        identical(highlight, _matchedTerms)) {
      return _firstMatch;
    }
    final known = identical(highlight, _matchedTerms)
        ? _boxMatches
        : const <String, (TextElement, bool)>{};
    _matchedDocument = document;
    _matchedTerms = highlight;
    final matches = <String, (TextElement, bool)>{};
    TextElement? first;
    for (final box in document.elements.whereType<TextElement>()) {
      final before = known[box.id];
      final found = before != null && identical(before.$1, box)
          ? before.$2
          : box.blocks.any(
              (block) => TextBoxEditor.matchesIn(block, highlight).isNotEmpty,
            );
      matches[box.id] = (box, found);
      if (found && (first == null || _readsBefore(box, first))) first = box;
    }
    _boxMatches = matches;
    return _firstMatch = first?.id;
  }

  /// Whether [a] comes before [b] reading down the page: higher on it, or
  /// as high and further left.
  static bool _readsBefore(TextElement a, TextElement b) {
    final byTop = a.bounds.top.compareTo(b.bounds.top);
    return byTop != 0 ? byTop < 0 : a.bounds.left < b.bounds.left;
  }

  /// Scrolls to [local], where a match lies in [element], in its own units.
  void _revealMatch(NoteElement element, Rect local) =>
      _controller.reveal(_onPage(element, local));

  /// Scrolls to the caret, [local] in the box [id] being typed in, in its
  /// own units, where it has gone out of view or under what floats over
  /// the page: typed past the foot of the view, say. Where it is in view,
  /// the page stays as it is.
  void _keepCaretInView(String id, Rect local) {
    final box = _controller.elementById(id);
    if (box == null || id != _editingId) return;
    final caret = _onPage(box, local);
    final view = _inView;
    final seen = Rect.fromLTRB(
      view.left,
      view.top + _underGlass.top / _controller.viewport.zoom,
      view.right,
      view.bottom,
    );
    if (seen.contains(Offset(caret.left, caret.top)) &&
        seen.contains(Offset(caret.right, caret.bottom))) {
      return;
    }
    _controller.reveal(caret);
  }

  /// [local], a rectangle in [element]'s own units, as it lies on the page.
  static Aabb _onPage(NoteElement element, Rect local) {
    final toPage = element.frame.localToPage;
    var bounds = Aabb.empty;
    for (final corner in <Offset>[
      local.topLeft,
      local.topRight,
      local.bottomLeft,
      local.bottomRight,
    ]) {
      final page = toPage.apply(corner.dx, corner.dy);
      bounds = bounds.union(Aabb(page.x, page.y, page.x, page.y));
    }
    return bounds;
  }

  Widget? _buildElement(
    NoteElement element,
    SearchTerms? highlight,
    String? firstMatch, {
    bool agents = false,
  }) {
    final id = element.id;
    final isEditing = id == _editingId;
    // A copy of what is picked, asked for once.
    final selection = _controller.selection;
    final selected = selection.contains(id);
    final built = (
      element: element,
      isEditing: isEditing,
      selected: selected,
      grouped: selected && selection.length > 1,
      caretOnly: _onlyCaret(id),
      startsInFormula: isEditing && _editingStartsInFormula,
      interactive: _controller.tool == CanvasTool.select,
      highlight: element is TextElement ? highlight : null,
      mark: _revealed?.elementId == id ? _revealed!.words : null,
      agentMarks: agents && element is TextElement
          ? AgentMarks.of(_controller.document.agentTextMarks[id])
          : null,
      proofreader: element is TextElement ? _proofreader : null,
      placesMatch: id == firstMatch,
    );
    // A picture moved or resized is shown by the widget it had: drawing a
    // TikZ picture again as it is dragged would keep it behind the pointer.
    final cached = _elementWidgets[id];
    if (cached != null &&
        (cached.$1 == built ||
            CanvasElementView.showsAlike(cached.$1.element, element))) {
      return cached.$2;
    }
    if (_elementWidgets.length > _controller.document.elements.length + 64) {
      _elementWidgets.removeWhere(
        (key, _) => _controller.elementById(key) == null,
      );
    }
    final widget = _elementWidget(built);
    _elementWidgets[id] = (built, widget);
    return widget;
  }

  /// Fits the frame of the TikZ picture [id], drawn [drawn] large unscaled,
  /// to its drawing once its source has changed, keeping its width and
  /// keeping it as far out of its drawing's proportions as it was:
  /// stretched, or not. Otherwise the frame stays as it was made or
  /// resized, and the picture fills it, as a stretched picture does.
  void _fitTikz(String id, Size drawn) {
    final before = _tikzDrawn[id];
    _tikzDrawn[id] = drawn;
    final changed = _tikzChanged.remove(id);
    final picture = _controller.elementById(id);
    if (picture is! TikzElement ||
        drawn.isEmpty ||
        changed == null ||
        before == null ||
        before.isEmpty) {
      return;
    }
    final frame = picture.frame;
    // Unless something else has resized it since: undone, say.
    if (changed != Size(frame.width, frame.height)) return;
    final height =
        frame.height *
        (drawn.height / drawn.width) /
        (before.height / before.width);
    if ((height - frame.height).abs() < 0.5) return;
    // What the drawing makes it, not an edit of its own.
    _controller.replaceElement(
      picture.withFrame(frame.copyWith(height: height)),
      recordUndo: false,
      markDirty: false,
    );
  }

  /// Notes that the source of [picture] is about to change, for its frame
  /// to be fitted to what it then draws.
  void _changingTikz(TikzElement picture) => _tikzChanged[picture.id] = Size(
    picture.frame.width,
    picture.frame.height,
  );

  Widget _elementWidget(_ElementBuild built) {
    final element = built.element;
    if (element is PdfElement) {
      // Its text read now, to be selected as soon as it is pressed on.
      _wordsOf(element);
      return _withPdfPick(element, CanvasElementView(element: element));
    }
    if (element is! TextElement) {
      return CanvasElementView(
        element: element,
        onDrawn: element is TikzElement
            ? (drawn) => _fitTikz(element.id, drawn)
            : null,
      );
    }
    final id = element.id;
    final box = TextBoxEditor(
      element: element,
      isEditing: built.isEditing,
      selected: built.selected,
      grouped: built.grouped,
      caretOnly: built.caretOnly,
      controller: _textController,
      interactive: built.interactive,
      startInFormula: built.startsInFormula,
      highlight: built.highlight,
      mark: built.mark,
      agentMarks: built.agentMarks?.paragraphs,
      proofreader: built.proofreader,
      onMatchPlaced: built.placesMatch
          ? (local) => _revealMatch(element, local)
          : null,
      onCaretPlaced: (local) => _keepCaretInView(id, local),
      onStartEditing: () => _startEditing(id),
      onChanged: (blocks, {required recordUndo}) =>
          _onTextChanged(id, blocks, recordUndo: recordUndo),
      onSizeChanged: (size) => _onTextSizeChanged(id, size),
      onExit: _stopEditing,
      onPasteElements: _pasteFromBox,
      onPasteCopied: (copied) => unawaited(_pasteCopiedFromBox(copied)),
      onEmbedToBackground: (block, local) =>
          _embedToBackground(id, block, local),
      onOpenFile: (file) => unawaited(_openFile(file)),
      onSaveFile: (file) => unawaited(_saveFile(file)),
      pageId: widget.pageId,
      onOpenLink: (uri) => unawaited(ref.read(noteLinksProvider).open(uri)),
    );
    // A picture of it while the page zooms, but for text in the inverse of
    // what is beneath it, which a picture of it alone would not show, and
    // the box being typed in: the field a formula's source is typed in
    // follows where the box draws it, and its caret blinks.
    return ZoomSnapshot(
      enabled: !built.isEditing && !_drawsInverse(element),
      child: box,
    );
  }

  static bool _drawsInverse(TextElement element) => element.blocks.any(
    (block) => block.runs.any((run) => run.marks.color == NoteColors.inverse),
  );
}
