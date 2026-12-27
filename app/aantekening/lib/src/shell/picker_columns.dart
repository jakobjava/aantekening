part of 'picker.dart';

/// What the picker shows of the notebooks: its columns, or its tree, and their
/// rows.
extension _Columns on _PickerState {
  Widget _columns() => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final column in _Column.values) ...<Widget>[
        if (column.index > 0) const SizedBox(width: paneGap),
        Expanded(
          flex: switch (column) {
            _Column.notebooks => 4,
            _Column.sections => 4,
            _Column.pages => 5,
          },
          child: _takingFiles(
            column,
            LayerPane(
              title: column.label,
              aside: _asideOf(column),
              keys: column == _column,
              fills: true,
              child: _rowsOf(column).isEmpty
                  ? _nothing(column)
                  : _list(
                      <_Placed>[
                        for (final row in _rowsOf(column))
                          (column: column, row: row, level: row.place.depth),
                      ],
                      cursor: _cursorOf(column),
                      active: column == _column,
                    ),
            ),
          ),
        ),
      ],
    ],
  );

  /// The notebooks, in the one the cursor is on its sections, and in the
  /// section it is on that one's pages.
  Widget _tree() {
    final rows = _treeRows();
    return _takingFiles(
      _Column.pages,
      LayerPane(
        title: 'Notebooks',
        aside: _asideOf(_Column.notebooks),
        keys: true,
        fills: true,
        child: rows.isEmpty
            ? _nothing(_Column.notebooks)
            : _list(rows, cursor: _cursorOf(_column), active: true),
      ),
    );
  }

  List<_Placed> _treeRows() => <_Placed>[
    for (final notebook in _rowsOf(_Column.notebooks)) ...<_Placed>[
      (column: _Column.notebooks, row: notebook, level: 0),
      if (notebook.node.id == _cursorOf(_Column.notebooks))
        for (final section in _rowsOf(_Column.sections)) ...<_Placed>[
          (
            column: _Column.sections,
            row: section,
            level: 1 + section.place.depth,
          ),
          if (section.node.id == _cursorOf(_Column.sections))
            for (final page in _rowsOf(_Column.pages))
              (
                column: _Column.pages,
                row: page,
                level: 2 + section.place.depth + page.place.depth,
              ),
        ],
    ],
  ];

  /// How many there are in [column], and how they are ordered, where that is
  /// not by hand.
  String _asideOf(_Column column) {
    final order = ref.watch(listOrderProvider(_listOf(column)));
    final listing = _listing(column);
    final count = listing.from == null ? '' : '${listing.rows.length}';
    return order == ListOrder.arranged
        ? count
        : '${order.label.toLowerCase()}  $count';
  }

  /// That [column] has nothing in it, once it is known.
  Widget _nothing(_Column column) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    child: Text(
      _listing(column).from == null
          ? ''
          : switch (column) {
              _Column.notebooks => 'No notebooks yet: n makes one',
              _Column.sections => 'No sections yet: n makes one',
              _Column.pages => 'No pages yet: n makes one',
            },
      style: Lettering.aside,
    ),
  );

  /// [child], [column], adding files dropped on it from elsewhere on the
  /// computer to the section whose pages it lists.
  Widget _takingFiles(_Column column, Widget child) {
    final section = _cursorOf(_Column.sections);
    if (column != _Column.pages || section == null) return child;
    return DropTarget(
      onDragDone: (details) => unawaited(
        runReported(
          context,
          'The files could not be added',
          () => addFiles(ref, section, <String>[
            for (final file in details.files) file.path,
          ]),
        ),
      ),
      child: child,
    );
  }

  Widget _list(
    List<_Placed> rows, {
    required String? cursor,
    required bool active,
  }) {
    final at = rows.indexWhere((each) => each.row.node.id == cursor);
    return CursorList(
      cursor: at < 0 ? null : at,
      active: active,
      itemCount: rows.length,
      itemExtent: _PickerRow.height,
      keys: <String>[for (final each in rows) each.row.node.id],
      itemBuilder: (context, index) => _row(rows[index]),
    );
  }

  Widget _row(_Placed placed) {
    final (:column, :row, :level) = placed;
    final node = row.node;
    final open = ref.watch(
      tabsProvider.select((tabs) {
        final tab = tabs.notes;
        return node.id == tab.notebookId ||
            node.id == tab.sectionId ||
            node.id == tab.pageId;
      }),
    );
    void fold() => ref.read(collapsedRowsProvider.notifier).toggle(node.id);
    final shown = _PickerRow(
      node: node,
      place: row.place,
      level: level,
      cursor: node.id == _cursorOf(column),
      active: column == _column,
      open: open,
      said: switch (node) {
        final PageRef page => shortDay(
          DateTime.fromMillisecondsSinceEpoch(page.updatedAt),
          now: DateTime.now(),
        ),
        final FileRef file => fileKind(file),
        Section() => '${ref.watch(pageCountsProvider).value?[node.id] ?? 0}',
        _ => '',
      },
      onTap: () {
        // A click on a section shows what is in it, and one on the section
        // picked already folds that away again.
        if (node is Section) {
          final picked = _cursorOf(column) == node.id;
          if (switch (row.place.expanded) {
            null => false,
            final open => !open || picked,
          }) {
            fold();
          }
        }
        _update(() => _column = column);
        _put(column, node.id);
        _open(node);
      },
      onMenu: () {
        _update(() => _column = column);
        _put(column, node.id);
        _layer.onTop(() => unawaited(showLibraryMenu(context, ref, node)));
      },
      onFold: fold,
    );
    Widget arrangeable<T extends TreeNode>(T node) => ArrangeableRow<T>(
      item: node,
      enabled: true,
      accepts: (moved) => !_beneath(row, moved),
      onArrange: (moved, {required above}) =>
          arrangeReported(context, ref, moved, node, above: above),
      child: shown,
    );
    final arranged = switch (node) {
      final Notebook notebook => arrangeable(notebook),
      final Section section => arrangeable(section),
      final PageRef page => arrangeable(page),
      final FileRef file => arrangeable(file),
      _ => shown,
    };
    return _dropInto(column)?.call(row, arranged) ?? arranged;
  }

  /// What a page dragged over a row of [column] does: dropped on a section,
  /// it moves there; held over a notebook, its sections show, and over a
  /// folded section, what is beneath it unfolds. Pages are only arranged
  /// among pages.
  Widget Function(_Row row, Widget child)? _dropInto(
    _Column column,
  ) => switch (column) {
    _Column.notebooks => (row, child) => DropIntoRow<PageRef>(
      accepts: (_) => row.node.id != _cursorOf(_Column.notebooks),
      onLinger: () => _put(_Column.notebooks, row.node.id),
      child: child,
    ),
    _Column.sections => (row, child) => switch (row.node) {
      final Section section => DropIntoRow<FileRef>(
        accepts: (file) => file.sectionId != section.id,
        onDrop: (file) => unawaited(
          runReported(
            context,
            'The file could not be moved',
            () => ref.read(libraryActionsProvider).moveFileInto(file, section),
          ),
        ),
        child: DropIntoRow<PageRef>(
          accepts: (page) => page.sectionId != section.id,
          onDrop: (page) => moveIntoReported(context, ref, page, section),
          onLinger: row.place.expanded == false
              ? () =>
                    ref.read(collapsedRowsProvider.notifier).toggle(section.id)
              : null,
          child: child,
        ),
      ),
      _ => child,
    },
    _Column.pages => null,
  };
}

/// A row of the picker: its name, set in from the left as deep as it lies
/// in its tree, with a chevron to fold what is beneath it.
class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.node,
    required this.place,
    required this.level,
    required this.said,
    required this.cursor,
    required this.active,
    required this.open,
    required this.onTap,
    required this.onMenu,
    required this.onFold,
  });

  final TreeNode node;
  final TreePlace place;

  /// How deep it is set in, and what is said at its end.
  final int level;
  final String said;

  /// Whether the cursor of its column is on it.
  final bool cursor;

  /// Whether the keys are in its column.
  final bool active;

  /// Whether the tab has it open.
  final bool open;

  final VoidCallback onTap;
  final VoidCallback onMenu;
  final VoidCallback onFold;

  static const double height = Sizes.row;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final unfolded = place.expanded;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: Corners.row,
        hoverColor: OnCursorBand.of(context) ? context.hereBand : tones.veil,
        onTap: onTap,
        onSecondaryTap: onMenu,
        onLongPress: onMenu,
        child: TreeRow(
          thing: Thing.of(node),
          colour: switch (node) {
            final Notebook notebook => notebookColour(notebook),
            _ => null,
          },
          level: level,
          // A page keeps its icon, its chevron after its name.
          unfolded: node is PageRef ? null : unfolded,
          onFold: onFold,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        displayTitle(node),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // The cursor is the row on a band, in the column the keys
                        // are in, and bold in the others, as is what the tab has
                        // open.
                        style: TextStyle(
                          fontSize: Lettering.body,
                          fontWeight: open || (cursor && !active)
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: tones.text,
                        ),
                      ),
                    ),
                    if (node is PageRef)
                      if (unfolded case final open?)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onFold,
                          child: SizedBox(
                            width: 26,
                            height: double.infinity,
                            child: FoldMark(open: open, size: 10),
                          ),
                        ),
                  ],
                ),
              ),
              if (said.isNotEmpty) ...<Widget>[
                const SizedBox(width: Sizes.band),
                Text(said, style: context.aside),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
