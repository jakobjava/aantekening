part of 'picker.dart';

/// What the picker shows of the notebooks: its views named along its top,
/// the columns and their rows, and the keys it answers to most along its
/// foot.
extension _Columns on _PickerState {
  Widget _columns() {
    final tones = context.tones;
    final tab = ref.watch(tabsProvider.select((tabs) => tabs.current));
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
              if (index > 0) VerticalDivider(width: 1, color: tones.glassRim),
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

/// The picker's views, named along its top, the one showing marked, and
/// the keys it answers to most.
class _Views extends StatelessWidget {
  const _Views({required this.view, required this.onShow});

  final PickerView view;
  final ValueChanged<PickerView> onShow;

  @override
  Widget build(BuildContext context) {
    // At least as tall as its words, however large they are.
    return LayoutBuilder(
      builder: (context, constraints) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: <Widget>[
            const SizedBox(width: 10),
            // As wide as they are; in a window too narrow for them, they
            // scroll.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: math.max(0, constraints.maxWidth - 38),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final each in PickerView.values)
                      ViewTab(
                        each.label,
                        showing: each == view,
                        onPressed: () => onShow(each),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: KeyHint(
                  'Tab  switch     ?  keys     Esc  close',
                  overflow: TextOverflow.fade,
                ),
              ),
            ),
            const SizedBox(width: 16),
          ],
        ),
      ),
    );
  }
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
  static const double chrome = 34;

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
    final tones = context.tones;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 12, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: SmallCaps(
                  label,
                  color: active ? tones.emphasis : tones.muted,
                ),
              ),
              if (order != ListOrder.arranged) KeyHint(order.label),
            ],
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    empty,
                    style: TextStyle(
                      fontSize: Lettering.small,
                      color: tones.faint,
                    ),
                  ),
                )
              : CursorList(
                  cursor: switch (rows.indexWhere(
                    (row) => row.node.id == cursor,
                  )) {
                    -1 => null,
                    final index => index,
                  },
                  padding: const EdgeInsets.fromLTRB(5, 0, 5, 6),
                  itemCount: rows.length,
                  itemExtent: _PickerRow.height,
                  itemBuilder: (context, index) {
                    final (:node, :place) = rows[index];
                    final row = _PickerRow(
                      node: node,
                      place: place,
                      // The files set off from the pages above them.
                      ruled:
                          node is FileRef &&
                          index > 0 &&
                          rows[index - 1].node is! FileRef,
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
    this.ruled = false,
  });

  final TreeNode node;
  final TreePlace place;

  /// Whether a rule is drawn along its top: the first of a section's files,
  /// beneath its pages.
  final bool ruled;

  /// Whether the cursor of its column is on it.
  final bool cursor;

  /// Whether the keys are in its column.
  final bool active;

  /// Whether the tab has it open.
  final bool open;
  final VoidCallback onTap;
  final VoidCallback onMenu;
  final VoidCallback onFold;

  static const double height = 30;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final lit = cursor && active;
    final expanded = place.expanded;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 1),
      decoration: ruled
          ? BoxDecoration(
              border: Border(top: BorderSide(color: tones.glassRim)),
            )
          : null,
      child: Material(
        color: lit
            ? tones.lift
            : cursor
            ? tones.veil
            : Colors.transparent,
        borderRadius: BorderRadius.zero,
        child: InkWell(
          borderRadius: BorderRadius.zero,
          hoverColor: tones.veil,
          onTap: onTap,
          onSecondaryTap: onMenu,
          onLongPress: onMenu,
          child: Row(
            children: <Widget>[
              // The cursor is the row raised and bright; what the tab has
              // open, a point before it.
              SizedBox(
                width: 12,
                child: open
                    ? const Center(
                        child: Text('·', style: TextStyle(color: Chalk.dim)),
                      )
                    : null,
              ),
              SizedBox(width: place.depth * 14.0),
              SizedBox(
                width: 18,
                child: expanded == null
                    ? null
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onFold,
                        child: Mark(
                          expanded
                              ? MarkShape.chevronDown
                              : MarkShape.chevronRight,
                          size: 9,
                          color: tones.muted,
                        ),
                      ),
              ),
              Expanded(
                child: Text(
                  displayTitle(node),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Lettering.body,
                    fontWeight: open ? FontWeight.w600 : FontWeight.w400,
                    color: lit ? tones.emphasis : tones.text,
                  ),
                ),
              ),
              if (node case final FileRef file)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(fileKind(file), style: Lettering.label()),
                )
              else if (node is! PageRef)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Mark(
                    MarkShape.chevronRight,
                    size: 8,
                    color: tones.faint,
                  ),
                ),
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

  /// The keys shown, and what they are called here, where shorter.
  final List<(String, String?)> most;

  /// The columns' keys shown.
  static const List<(String, String?)> columns = <(String, String?)>[
    ('j', 'k  up and down'),
    ('h', 'l  between columns'),
    (ModeKey.enter, null),
    ('n', null),
    ('r', null),
    ('d', null),
    (ModeKey.space, null),
    ('/', null),
  ];

  /// The timeline's keys shown.
  static const List<(String, String?)> timeline = <(String, String?)>[
    ('j', 'k  up and down'),
    ('h', 'l  between tags'),
    (ModeKey.enter, null),
    ('#', 'Tags'),
    ('o', null),
    (ModeKey.space, null),
  ];

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return KeyStrip(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 7),
      spacing: 14,
      runSpacing: 4,
      children: <Widget>[
        for (final (key, called) in most)
          if (layer.actionFor(key) case final action?)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KeyCap(key),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    called ?? action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Lettering.small,
                      color: tones.muted,
                    ),
                  ),
                ),
              ],
            ),
      ],
    );
  }
}
