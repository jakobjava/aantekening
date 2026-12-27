/// The pages: the notebooks, their sections and the sections' pages — and
/// files, after them (ADR 60) — in the layer, the page the cursor is on shown
/// beside it at once: Enter stays there, Esc goes back to where one was.
/// Worked from the keys as a file manager's columns are, or with the pointer.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../commands/app_command.dart';
import '../commands/shortcuts.dart';
import '../files/bin_view.dart';
import '../files/section_files.dart';
import '../layer/key_tips.dart';
import '../layer/layer.dart';
import '../layer/layer_pane.dart';
import '../layer/page_look.dart';
import '../library/library_rows.dart' show shortDay;
import '../look/band.dart';
import '../look/cursor_list.dart';
import '../look/here.dart';
import '../look/marks.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import '../look/tree_row.dart';
import '../modes/mode_keys.dart';
import '../providers.dart';
import '../reported.dart';
import '../search/search_line.dart';
import 'arranging.dart';
import 'library_actions.dart';
import 'library_menu.dart';
import 'list_order.dart';
import 'new_page_dialog.dart';
import 'tabs.dart';
import 'tree_rows.dart';

part 'picker_actions.dart';
part 'picker_columns.dart';
part 'picker_keys.dart';
part 'picker_rows.dart';

/// Opens the pages in the layer, on the page open. Keys pressed as they open
/// are kept for them, so none is lost however fast they follow.
void showPicker(WidgetRef ref) {
  final layer = ref.read(layerProvider.notifier);
  final look = ref.read(pageLookProvider.notifier);
  layer.open(
    ViewPlace(
      'Pages',
      pressed: layer.openedBy('p'),
      builder: (place) => Picker(place: place),
      scrolls: false,
      onLeft: look.back,
    ),
  );
}

/// One of the picker's three columns.
enum _Column {
  notebooks('Notebooks'),
  sections('Sections'),
  pages('Pages');

  const _Column(this.label);

  final String label;
}

/// A row in a column: what it is, and where it stands in its tree.
typedef _Row = ({TreeNode node, TreePlace place});

/// A row as it is shown: the column it is of, and how deep it is set in.
typedef _Placed = ({_Column column, _Row row, int level});

/// A column's rows and what the cursor is on there, with what they were
/// worked out from: the list or tree of them, the rows folded, and the id
/// the cursor was put on.
typedef _Listing = ({
  Object? from,
  List<FileRef>? files,
  Set<String> collapsed,
  String? wanted,
  List<_Row> rows,
  TreeNode? node,
});

/// The pages as the layer shows them: in columns side by side, or in one tree
/// where there is no room for those.
class Picker extends ConsumerStatefulWidget {
  const Picker({required this.place, super.key});

  /// Its place in the layer, which hands it the keys.
  final ViewPlace place;

  @override
  ConsumerState<Picker> createState() => _PickerState();
}

class _PickerState extends ConsumerState<Picker> {
  /// Rebuilds the picker after [change], for the parts of it kept in other
  /// files of this library, which cannot call [setState] themselves.
  void _update(VoidCallback change) => setState(change);

  /// The column the keys move in.
  late _Column _column;

  /// Where the cursor is in each column, by id; the first row while it is
  /// on none there is.
  String? _notebook;
  String? _section;
  String? _page;

  /// Each column as it was last listed, kept until what it is listed from
  /// changes, so the keys and a build list each once.
  final Map<_Column, _Listing> _listed = <_Column, _Listing>{};

  bool _attached = false;

  /// The number typed before a key: `3j`.
  final KeyCount _count = KeyCount();

  /// The tallest its rows have been, which they stay.
  double _tallest = 0;

  @override
  void initState() {
    super.initState();
    final tab = ref.read(tabsProvider).notes;
    _notebook = tab.notebookId;
    _section = tab.sectionId;
    _page = tab.pageId;
    _column = _page != null
        ? _Column.pages
        : _section != null
        ? _Column.sections
        : _Column.notebooks;
  }

  // ------------------------------------------------------------------ build

  LayerController get _layer => ref.read(layerProvider.notifier);
  PageLook get _look => ref.read(pageLookProvider.notifier);

  @override
  Widget build(BuildContext context) {
    // A page opened from here some other way — one made just now — is what one
    // came for.
    ref.listen<String?>(selectedPageProvider, (previous, next) {
      if (next != null && next != previous && next != _look.put) {
        _layer.close();
      }
    });
    final notebooks = ref.watch(notebooksProvider);
    if (!_attached && (notebooks.hasValue || notebooks.hasError)) {
      _attached = true;
      // The keys pressed as it opened, once there is something for them.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.place.attach(_press);
      });
    }
    _say();
    // The rows have the colour of the notebook the keys are in.
    final notebook = _nodeAt(_Column.notebooks);
    return Here(
      colour: notebook is Notebook
          ? Here.seen(notebookColour(notebook))
          : context.tones.here,
      child: _laidOut(),
    );
  }

  Widget _laidOut() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final tree = constraints.maxWidth < _leastWide;
        // As tall as its longest column — and never less tall than it has
        // been, so the page beside it holds still as sections of fewer pages
        // are gone through.
        final rows = tree
            ? _treeRows().length
            : _Column.values.fold<int>(
                _shortest,
                (most, column) => math.max(most, _rowsOf(column).length),
              );
        _tallest = math.max(
          _tallest,
          LayerPane.chrome +
              rows * CursorList.scaled(context, _PickerRow.height),
        );
        return SizedBox(
          height: constraints.hasTightHeight
              ? null
              : math.min(_tallest, constraints.maxHeight),
          child: tree ? _tree() : _columns(),
        );
      },
    );
  }

  /// Tells the layer the way to where the cursor is, and the keys there are.
  void _say() {
    final notebook = _nodeAt(_Column.notebooks);
    final section = _nodeAt(_Column.sections);
    final path = <PathPart>[
      if (notebook is Notebook)
        (name: displayTitle(notebook), colour: notebookColour(notebook)),
      if (section != null) (name: displayTitle(section), colour: null),
    ];
    final tips = <String>[
      for (final action in _keys().actions)
        if (action.enabled)
          '${KeyCap.nameOf(action.written ?? action.key)}  ${action.label}',
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final place = widget.place;
      if (!listEquals(place.path.value, path)) place.path.value = path;
      if (!listEquals(place.tips.value, tips)) place.tips.value = tips;
    });
  }

  /// How wide the layer has to be for the columns to stand side by side.
  static const double _leastWide = 620;

  /// How many rows tall its columns are at least.
  static const int _shortest = 5;
}
