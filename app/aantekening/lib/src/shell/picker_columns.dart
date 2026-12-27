part of 'picker.dart';

/// What the picker shows of the notebooks: its views named along its top,
/// the columns and their rows, and the keys it answers to most along its
/// foot.
extension _Columns on _PickerState {
  Widget _columns() {
    final tones = context.tones;
    final tab = ref.watch(tabsProvider.select((tabs) => tabs.notes));
    final open = <String?>{tab.notebookId, tab.sectionId, tab.pageId};
    return LayoutBuilder(
      builder: (context, constraints) {
        // Narrow, the column the keys are in shows, and the one after it —
        // or before it, from the last.
        final shown = constraints.maxWidth < 640
            ? _column == _Column.pages
                  ? const <_Column>[_Column.sections, _Column.pages]
                  : <_Column>[_column, _Column.values[_column.index + 1]]
            : _Column.values;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final (index, column) in shown.indexed) ...<Widget>[
              if (index > 0) VerticalDivider(width: 1, color: tones.line),
              Expanded(
                flex: switch (column) {
                  _Column.notebooks => 3,
                  _Column.sections => 4,
                  _Column.pages => 5,
                },
                child: _ColumnView(
                  // Its scroll its own, as the columns shown change.
                  key: ValueKey<_Column>(column),
                  label: column.label,
                  active: column == _column,
                  rows: _rowsOf(column),
                  cursor: _cursorOf(column),
                  open: open,
                  order: ref.watch(listOrderProvider(_listOf(column))),
                  empty: switch (column) {
                    _Column.notebooks => 'No notebooks yet — n makes one',
                    _Column.sections =>
                      _cursorOf(_Column.notebooks) == null
                          ? ''
                          : 'No sections yet — n makes one',
                    _Column.pages =>
                      _cursorOf(_Column.sections) == null
                          ? ''
                          : 'No pages yet — n makes one',
                  },
                  onTap: (node) {
                    // A click on a section shows what is in it, and one on
                    // the section picked already folds that away again.
                    if (node is Section) {
                      final row = _rowsOf(column)
                          .firstWhere((row) => row.node.id == node.id);
                      final picked = _cursorOf(column) == node.id;
                      if (switch (row.place.expanded) {
                        null => false,
                        final open => !open || picked,
                      }) {
                        ref
                            .read(collapsedRowsProvider.notifier)
                            .toggle(node.id);
                      }
                    }
                    _update(() => _column = column);
                    _put(column, node.id);
                    _open(node);
                  },
                  onMenu: (node) {
                    _put(column, node.id);
                    unawaited(showLibraryMenu(context, ref, node));
                  },
                  onFold: ref.read(collapsedRowsProvider.notifier).toggle,
                  into: _dropInto(column),
                  onFilesDropped:
                      column == _Column.pages &&
                          _cursorOf(_Column.sections) != null
                      ? (paths) => unawaited(
                          runReported(
                            context,
                            'The files could not be added',
                            () => addFiles(
                              ref,
                              _cursorOf(_Column.sections)!,
                              paths,
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            ],
          ],
        );
      },
    );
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

/// The picker's head: its name, and the keys it answers to most.
class _Head extends StatelessWidget {
  const _Head();

  @override
  Widget build(BuildContext context) => const PaneHeader(
    title: 'Notebooks and pages',
    keys: <String>['Tab  the library', '?  keys', 'Esc  close'],
  );
}

/// One column: its name, how it is ordered, and its rows — the cursor's
/// marked in the accent while the keys are in the column, and what the tab
/// has open marked along its edge.
class _ColumnView extends ConsumerWidget {
  const _ColumnView({
    required this.label,
    required this.active,
    required this.rows,
    required this.cursor,
    required this.open,
    required this.order,
    required this.empty,
    required this.onTap,
    required this.onMenu,
    required this.onFold,
    this.into,
    this.onFilesDropped,
    super.key,
  });

  final String label;
  final bool active;
  final List<_Row> rows;
  final String? cursor;
  final Set<String?> open;
  final ListOrder order;
  final String empty;
  final ValueChanged<TreeNode> onTap;
  final ValueChanged<TreeNode> onMenu;
  final ValueChanged<String> onFold;

  /// Wraps a row in what can be dropped into it, if anything can.
  final Widget Function(_Row row, Widget child)? into;

  /// Adds the files at the paths dropped on the column from elsewhere on
  /// the computer, if it takes them: the pages column, to its section.
  final ValueChanged<List<String>>? onFilesDropped;

  /// How tall a column is, but for its rows: its heading, and the space
  /// at its foot.
  static const double chrome = 8 + 36 + 6;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dropped = onFilesDropped;
    final column = _column(context, ref);
    if (dropped == null) return column;
    return DropTarget(
      onDragDone: (details) =>
          dropped(<String>[for (final file in details.files) file.path]),
      child: column,
    );
  }

  Widget _column(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          // Under the head's words, as the rows' are.
          padding: const EdgeInsets.fromLTRB(
            Sizes.panelPadding,
            8,
            Sizes.panelPadding,
            0,
          ),
          child: Heading(
            label,
            aside: order == ListOrder.arranged ? '' : order.label,
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Sizes.panelPadding,
                  ),
                  child: Text(empty, style: Lettering.aside),
                )
              : CursorList(
                  cursor: switch (rows.indexWhere(
                    (row) => row.node.id == cursor,
                  )) {
                    -1 => null,
                    final index => index,
                  },
                  padding: const EdgeInsets.fromLTRB(
                    Sizes.panelPadding - Sizes.band,
                    0,
                    Sizes.panelPadding - Sizes.band,
                    6,
                  ),
                  active: active,
                  itemCount: rows.length,
                  itemExtent: _PickerRow.height,
                  keys: <String>[for (final row in rows) row.node.id],
                  itemBuilder: (context, index) {
                    final (:node, :place) = rows[index];
                    final row = _PickerRow(
                      node: node,
                      place: place,
                      cursor: node.id == cursor,
                      active: active,
                      open: open.contains(node.id),
                      onTap: () => onTap(node),
                      onMenu: () => onMenu(node),
                      onFold: () => onFold(node.id),
                    );
                    Widget arrangeable<T extends TreeNode>(T node) =>
                        ArrangeableRow<T>(
                          item: node,
                          enabled: true,
                          accepts: (moved) => !_beneath(rows[index], moved),
                          onArrange: (moved, {required above}) =>
                              arrangeReported(
                                context,
                                ref,
                                moved,
                                node,
                                above: above,
                              ),
                          child: row,
                        );
                    final arranged = switch (node) {
                      final Notebook notebook => arrangeable(notebook),
                      final Section section => arrangeable(section),
                      final PageRef page => arrangeable(page),
                      final FileRef file => arrangeable(file),
                      _ => row,
                    };
                    return into?.call(rows[index], arranged) ?? arranged;
                  },
                ),
        ),
      ],
    );
  }
}

/// A row of the picker: its name, set in from the left as deep as it lies
/// in its tree, with a chevron to fold what is beneath it.
class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.node,
    required this.place,
    required this.cursor,
    required this.active,
    required this.open,
    required this.onTap,
    required this.onMenu,
    required this.onFold,
  });

  final TreeNode node;
  final TreePlace place;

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
        hoverColor: OnCursorBand.of(context) ? tones.lift : tones.veil,
        onTap: onTap,
        onSecondaryTap: onMenu,
        onLongPress: onMenu,
        child: TreeRow(
          thing: Thing.of(node),
          colour: switch (node) {
            final Notebook notebook => notebookColour(notebook),
            _ => null,
          },
          level: place.depth,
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
              if (node case final FileRef file) ...<Widget>[
                const SizedBox(width: Sizes.band),
                Text(fileKind(file), style: Lettering.label()),
              ] else if (node is! PageRef) ...<Widget>[
                const SizedBox(width: Sizes.band),
                Mark(MarkShape.chevronRight, size: 8, color: tones.faint),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The keys the picker answers to most, along its foot.
class _Footer extends StatelessWidget {
  const _Footer({required this.layer, required this.most});

  final KeyLayer layer;

  /// The keys shown, and how they are written here with what they do, where
  /// that is not the key's own name and the action's.
  final List<(String, String?)> most;

  /// The columns' keys shown.
  static const List<(String, String?)> columns = <(String, String?)>[
    ('j', 'j k  up and down'),
    ('h', 'h l  between columns'),
    (ModeKey.enter, null),
    ('n', null),
    ('r', null),
    ('d', null),
    (ModeKey.space, null),
    ('/', null),
  ];

  @override
  Widget build(BuildContext context) {
    return KeyStrip(
      children: <Widget>[
        for (final (key, written) in most)
          if (layer.actionFor(key) case final action?)
            KeyHint(
              written ??
                  '${KeyCap.nameOf(action.written ?? key)}  ${action.label}',
            ),
      ],
    );
  }
}
