part of 'page_editor.dart';

/// Plots on the page: put there from the plotter, drawn from their
/// formulas or as pictures, and opened in it again to be changed.
extension _Plots on _PageEditorState {
  /// How long between two presses on a plot makes them a double click.
  static const int _doubleClick = 450;

  /// Opens the plotter, which can put what it plots on this page.
  void _openPlotter() => unawaited(
    showPlotter(context, onInsert: _pageShowing ? _insertPlot : null),
  );

  /// Puts [plot] on the page, in the middle of the view: drawn from its
  /// formulas, or, [asPicture], a picture of it — [size] large, as it was
  /// shown, but no wider than the paper.
  Future<void> _insertPlot(
    PlotData plot, {
    required bool asPicture,
    required Size size,
  }) async {
    final pageId = widget.pageId;
    if (size.isEmpty) return;
    if (asPicture) {
      final store = _store;
      if (store == null) return;
      final image = await plotImage(plot, size);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (png == null || !mounted) return;
      final List<BlockEmbed> items;
      try {
        items = await MediaImport.importBytes(
          store,
          png.buffer.asUint8List(),
          name: 'plot.png',
        );
      } on Object catch (error) {
        _showMessage('Could not put the plot on the page: $error');
        return;
      }
      if (!_stillOn(pageId)) {
        _showNotPut();
        return;
      }
      // As large as it was shown, not as its pixels.
      await _placeMedia(<BlockEmbed>[
        for (final item in items)
          item.copyWith(width: size.width, height: size.height),
      ], printout: false);
      return;
    }
    if (!_stillOn(pageId)) {
      _showNotPut();
      return;
    }
    final paper = _controller.document.canvas.paperWidth;
    final width = paper == null ? size.width : math.min(size.width, paper);
    final height = width * size.height / size.width;
    final center = _controller.viewCenter;
    final now = DateTime.now().millisecondsSinceEpoch;
    final element = PlotElement(
      id: Ulid.generate(),
      frame: Frame(
        x: center.dx - width / 2,
        y: center.dy - height / 2,
        width: width,
        height: height,
      ),
      createdAt: now,
      updatedAt: now,
      plot: plot,
    );
    _controller
      ..setTool(CanvasTool.select)
      ..addElements(<NoteElement>[element])
      ..selectAll(<String>[element.id]);
  }

  /// Opens the plot [id] in the plotter, the page changed as it is, one
  /// undo step for it all.
  Future<void> _editPlot(String id) async {
    final element = _controller.elementById(id);
    if (element is! PlotElement) return;
    var recorded = false;
    await editPlot(
      context,
      plot: element.plot,
      onAddNew: (plot) {
        // What was changed of the plot opened is taken back — the one
        // undo step it made — and what is plotted goes beneath it.
        if (recorded) _controller.undo();
        recorded = false;
        final current = _controller.elementById(id);
        if (current is! PlotElement) return;
        final frame = current.frame;
        final now = DateTime.now().millisecondsSinceEpoch;
        final added = PlotElement(
          id: Ulid.generate(),
          frame: Frame(
            x: frame.x,
            y: frame.y + frame.height + 24,
            width: frame.width,
            height: frame.height,
          ),
          createdAt: now,
          updatedAt: now,
          plot: plot,
        );
        _controller
          ..addElements(<NoteElement>[added])
          ..selectAll(<String>[added.id]);
      },
      onChanged: (plot) {
        final current = _controller.elementById(id);
        if (current is! PlotElement) return;
        _controller.replaceElement(
          current.copyWith(
            plot: plot,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
          recordUndo: !recorded,
        );
        recorded = true;
      },
    );
  }

  /// A press on [hit]: the second on a plot in quick succession opens it.
  void _pressedForPlot(NoteElement? hit) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (hit is! PlotElement || _controller.tool != CanvasTool.select) {
      _plotPressed = null;
      return;
    }
    final last = _plotPressed;
    if (last != null && last.$1 == hit.id && now - last.$2 < _doubleClick) {
      _plotPressed = null;
      // Once the press is over, not in the middle of it — after a frame,
      // asked for here, since a press alone does not ask for one.
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          if (mounted) unawaited(_editPlot(hit.id));
        })
        ..scheduleFrame();
      return;
    }
    _plotPressed = (hit.id, now);
  }
}
