/// The library (ADR 63): a tab turned into a look round the notes — the
/// notebook as a table of contents, with its sections' pages, files and
/// the chats that worked there, beside what happened in it recently — left
/// as soon as something is opened from it, as a directory buffer is.
library;

import 'dart:async';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../chat/chat.dart';
import '../command_menu.dart';
import '../commands/app_command.dart';
import '../commands/shortcuts.dart';
import '../files/bin_view.dart';
import '../files/section_files.dart';
import '../graph/graph_panel.dart';
import '../look/controls.dart';
import '../look/fields.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/panel.dart';
import '../look/panel_dialog.dart';
import '../modes/key_guide.dart';
import '../modes/mode_keys.dart';
import '../providers.dart';
import '../reported.dart';
import '../shell/library_actions.dart';
import '../shell/library_menu.dart';
import '../shell/list_order.dart';
import '../shell/new_page_dialog.dart';
import '../shell/tabs.dart';
import '../shell/tree_rows.dart';
import '../timeline/tags_dialog.dart';
import '../timeline/timeline.dart';
import '../timeline/timeline_view.dart';
import 'library_contents.dart';
import 'library_rows.dart';
import 'library_view.dart';

part 'library_pane_actions.dart';
part 'library_pane_keys.dart';

/// The sections unfolded in the library, remembered between sessions.
final unfoldedSectionsProvider = NotifierProvider<RememberedRows, Set<String>>(
  () => RememberedRows('library.unfolded'),
);

/// Unfolds [sectionId], and the sections it lies in, for it to be seen.
Future<void> unfoldTo(
  T Function<T>(ProviderListenable<T> provider) read,
  String notebookId,
  String sectionId,
) async {
  final unfolded = read(unfoldedSectionsProvider.notifier)
    ..add(<String>[sectionId]);
  final sections = await read(sectionTreeProvider(notebookId).future);
  unfolded.add(sections.ancestorsOf(sectionId));
}

/// What has the library's keys: the contents, the recent list, or the
/// graph, which then fills the pane.
enum LibraryFocus { contents, recent, graph }

/// What the library is to turn to as it opens, or open, now: the graph,
/// asked for by Ctrl+Shift+G; the recent list, by Ctrl+Shift+O.
class LibraryTurn extends Notifier<LibraryFocus?> {
  @override
  LibraryFocus? build() => null;

  void to(LibraryFocus focus) => state = focus;

  void done() => state = null;
}

final libraryTurnProvider = NotifierProvider<LibraryTurn, LibraryFocus?>(
  LibraryTurn.new,
);

/// The library in the tab [tabId], with the keys while [active].
class LibraryPane extends ConsumerStatefulWidget {
  const LibraryPane({required this.tabId, required this.active, super.key});

  final int tabId;
  final bool active;

  /// How wide the pane is at least for the contents and the recent list
  /// to stand side by side; narrower, one is shown, the other a key away.
  static const double sideBySide = 900;

  @override
  ConsumerState<LibraryPane> createState() => _LibraryPaneState();
}

class _LibraryPaneState extends ConsumerState<LibraryPane> {
  /// Rebuilds the pane after [change], for the parts of it kept in other
  /// files of this library, which cannot call [setState] themselves.
  void _update(VoidCallback change) => setState(change);

  final FocusNode _focus = FocusNode(debugLabel: 'library');
  final FocusNode _field = FocusNode(debugLabel: 'library filter');
  final TextEditingController _typed = TextEditingController();

  /// The number typed before a key: `3j`.
  final KeyCount _count = KeyCount();

  /// The notebook open, or null for all of them.
  String? _notebook;

  /// The key of the row the cursor is on in the contents, and the id of
  /// what it is on in the recent list.
  String? _cursor;
  String? _recentCursor;

  LibraryFocus _on = LibraryFocus.contents;
  LibraryKinds _kinds = LibraryKinds.all;

  /// The pages whose chats show beneath them.
  final Set<String> _pagesWithChats = <String>{};

  /// The rows and lines as last built, for the keys to go by.
  List<LibraryRow> _rows = const <LibraryRow>[];
  List<RecentLine> _lines = const <RecentLine>[];

  /// How many pages the recent list has, whatever tag it shows.
  int _pageCount = 0;

  /// Whether the contents and the recent list stand side by side.
  bool _wide = true;

  NoteTab? get _tab {
    for (final tab in ref.read(tabsProvider).tabs) {
      if (tab.id == widget.tabId) return tab;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final tab = _tab;
    _notebook = tab?.notebookId;
    _cursor = tab?.pageId ?? tab?.sectionId ?? tab?.notebookId;
    _recentCursor = tab?.pageId;
    if (ref.read(libraryTurnProvider) case final turn?) _on = turn;
    // Changed once it is built, as nothing may be while it is.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Open where its page is: that page's section unfolded.
      if (tab?.sectionId case final section?) {
        if (tab?.notebookId case final notebook?) {
          unawaited(unfoldTo(ref.read, notebook, section));
        }
      }
      ref.read(libraryTurnProvider.notifier).done();
      if (widget.active) _focus.requestFocus();
    });
  }

  @override
  void didUpdateWidget(LibraryPane old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    _field.dispose();
    _typed.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ build

  LibraryFilter _filter() {
    final query = _typed.text;
    final matches = query.trim().isEmpty
        ? const <String>{}
        : ref
                  .watch(
                    libraryMatchesProvider((
                      query: query,
                      notebookId: _notebook,
                    )),
                  )
                  .value ??
              const <String>{};
    return (kinds: _kinds, query: query, matches: matches);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<LibraryFocus?>(libraryTurnProvider, (_, turn) {
      if (turn == null || !widget.active) return;
      setState(() => _on = turn);
      ref.read(libraryTurnProvider.notifier).done();
    });
    final now = DateTime.now();
    final filter = _filter();
    final notebook = _notebook;
    final tag = ref.watch(timelineTagProvider);
    String counts = '';
    if (notebook == null) {
      final shelf = ref.watch(shelfContentsProvider).value;
      _rows = shelf == null
          ? const <LibraryRow>[]
          : shelfRows(shelf, filter: filter, now: now);
    } else {
      final contents = ref.watch(notebookContentsProvider(notebook));
      if (contents case AsyncData(value: null)) {
        // Gone while shown: back to all of them.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _notebook = null);
        });
      }
      final shown = contents.value;
      _rows = shown == null
          ? const <LibraryRow>[]
          : notebookRows(
              shown,
              unfolded: ref.watch(unfoldedSectionsProvider),
              pagesWithChats: _pagesWithChats,
              filter: filter,
              now: now,
            );
      counts = shown?.counts.words ?? '';
    }
    _pageCount = ref.watch(timelineProvider).value?.length ?? 0;
    // The history is of every notebook, whichever is open.
    final history = ref.watch(activityProvider).value ?? const <Activity>[];
    _lines = recentLines(<Activity>[
      for (final line in history)
        if (_shows(line, filter, tag)) line,
    ], now: now);

    final cursor = _indexOf(_cursor);
    return Panel(
      rule: false,
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            _wide = constraints.maxWidth >= LibraryPane.sideBySide;
            // The margins of a page that fills the screen, less where there
            // is less room.
            final side = _wide ? 36.0 : 16.0;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _TopLine(
                  margin: side,
                  wide: constraints.maxWidth >= 520,
                  typed: _typed,
                  field: _field,
                  kinds: _kinds,
                  onKinds: (kinds) => setState(() => _kinds = kinds),
                  onChanged: () => setState(() {}),
                  onDone: _focus.requestFocus,
                ),
                Expanded(
                  child: _on == LibraryFocus.graph
                      ? const GraphPanel()
                      : Padding(
                          padding: EdgeInsets.fromLTRB(
                            side - Sizes.band,
                            14,
                            side - Sizes.band,
                            0,
                          ),
                          child: _wide
                              ? Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    Expanded(
                                      flex: 54,
                                      child: _contents(cursor, counts),
                                    ),
                                    const SizedBox(width: 36 - Sizes.band),
                                    Expanded(flex: 46, child: _recent(tag)),
                                  ],
                                )
                              : _on == LibraryFocus.recent
                              ? _recent(tag)
                              : _contents(cursor, counts),
                        ),
                ),
                // Narrow, the keys are said, and not what they act on.
                _FootLine(
                  margin: side,
                  about: constraints.maxWidth >= 700 ? _about() : '',
                  keys: _footKeys(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _contents(int? cursor, String counts) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _Head(_notebook == null ? 'Notebooks' : 'Contents', aside: counts),
      // The other notebooks, a click — or [ and ] — away.
      if (_notebook != null &&
          (ref.watch(notebooksProvider).value?.length ?? 0) > 1)
        NotebookStrip(
          notebooks: ref.watch(notebooksProvider).value!,
          open: _notebook,
          onOpen: _into,
        ),
      Expanded(
        child: LibraryContentsList(
          rows: _rows,
          cursor: _on == LibraryFocus.contents ? cursor : null,
          onTap: (index) {
            setState(() {
              _on = LibraryFocus.contents;
              _cursor = _rows[index].key;
            });
            _focus.requestFocus();
            _enter();
          },
          onMenu: (index) {
            setState(() {
              _on = LibraryFocus.contents;
              _cursor = _rows[index].key;
            });
            _focus.requestFocus();
            _menu();
          },
        ),
      ),
    ],
  );

  Widget _recent(String? tag) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      const _Head('Recent', aside: 'in all notebooks'),
      TagBar(
        tags: ref.watch(tagsProvider).value ?? const <TagCount>[],
        tag: tag,
        total: _pageCount,
        onTag: _showTag,
        onTagMenu: (tag) => unawaited(_tagMenu(tag)),
      ),
      Expanded(
        child: RecentList(
          lines: _lines,
          cursor: _on == LibraryFocus.recent ? _recentIndex() : null,
          onTap: (index) {
            setState(() {
              _on = LibraryFocus.recent;
              _recentCursor = _lines[index].entry?.key;
            });
            _focus.requestFocus();
            _enter();
          },
          onMenu: (index) {
            setState(() {
              _on = LibraryFocus.recent;
              _recentCursor = _lines[index].entry?.key;
            });
            _focus.requestFocus();
            _menu();
          },
        ),
      ),
    ],
  );

  /// Whether [entry] is shown in the history as [filter] and the tag
  /// chosen narrow it.
  bool _shows(Activity entry, LibraryFilter filter, String? tag) {
    if (tag != null && !entry.has(tag)) return false;
    final kinds = filter.kinds;
    final kind = entry.page != null
        ? kinds.showsPages
        : entry.file != null
        ? kinds.showsFiles
        : entry.chat != null
        ? kinds.showsChats
        : kinds == LibraryKinds.all;
    if (!kind) return false;
    final query = filter.query.trim().toLowerCase();
    return query.isEmpty ||
        filter.matches.contains(entry.id) ||
        entry.title.toLowerCase().contains(query);
  }

  // ----------------------------------------------------------------- cursor

  /// The index of the row [key] names, or of the first the cursor stops on.
  int? _indexOf(String? key) {
    if (_rows.isEmpty) return null;
    final at = _rows.indexWhere((row) => row.key == key);
    if (at >= 0 && _rows[at].selectable) return at;
    // A chat beneath a page or section is kept by what it is beneath too.
    if (key != null) {
      final beneath = _rows.indexWhere(
        (row) => row.chat != null && row.key.endsWith('/$key'),
      );
      if (beneath >= 0) return beneath;
    }
    final first = _rows.indexWhere((row) => row.selectable);
    return first < 0 ? null : first;
  }

  int? _recentIndex() {
    if (_lines.isEmpty) return null;
    // Kept by its line; on opening, the first line of the page open.
    var at = _lines.indexWhere((line) => line.entry?.key == _recentCursor);
    if (at < 0) {
      at = _lines.indexWhere((line) => line.entry?.id == _recentCursor);
    }
    if (at >= 0) return at;
    final first = _lines.indexWhere((line) => line.entry != null);
    return first < 0 ? null : first;
  }

  LibraryRow? get _row {
    final at = _indexOf(_cursor);
    return at == null ? null : _rows[at];
  }

  Activity? get _entry {
    final at = _recentIndex();
    return at == null ? null : _lines[at].entry;
  }

  void _move(int by) => setState(() {
    if (_on == LibraryFocus.recent) {
      var at = _recentIndex();
      if (at == null) return;
      do {
        at = at! + by;
      } while (at >= 0 && at < _lines.length && _lines[at].entry == null);
      if (at >= 0 && at < _lines.length) _recentCursor = _lines[at].entry!.key;
      return;
    }
    var at = _indexOf(_cursor);
    if (at == null) return;
    do {
      at = at! + by;
    } while (at >= 0 && at < _rows.length && !_rows[at].selectable);
    if (at >= 0 && at < _rows.length) _cursor = _rows[at].key;
  });

  void _toEnd({required bool last}) => setState(() {
    if (_on == LibraryFocus.recent) {
      final lines = _lines.where((line) => line.entry != null);
      final line = last ? lines.lastOrNull : lines.firstOrNull;
      _recentCursor = line?.entry?.key ?? _recentCursor;
      return;
    }
    final rows = _rows.where((row) => row.selectable);
    _cursor = (last ? rows.lastOrNull : rows.firstOrNull)?.key ?? _cursor;
  });

  /// Unfolds what the cursor is on, or goes into the notebook.
  void _unfold() {
    final row = _row;
    if (row == null) return;
    switch (row.kind) {
      case LibraryRowKind.notebook when _notebook == null:
        _into(row.key);
      case LibraryRowKind.section when row.unfolded == false:
        ref.read(unfoldedSectionsProvider.notifier).toggle(row.key);
      case LibraryRowKind.page when row.unfolded == false:
        setState(() => _pagesWithChats.add(row.key));
      default:
        break;
    }
  }

  /// Folds what the cursor is on, or goes to the row it is beneath.
  void _fold() {
    final row = _row;
    if (row == null) return;
    if (row.kind == LibraryRowKind.section && row.unfolded == true) {
      ref.read(unfoldedSectionsProvider.notifier).toggle(row.key);
      return;
    }
    if (row.kind == LibraryRowKind.page && row.unfolded == true) {
      setState(() => _pagesWithChats.remove(row.key));
      return;
    }
    // A chat shown beneath a page goes back to the page.
    final slash = row.key.indexOf('/');
    if (row.kind == LibraryRowKind.chat && slash > 0) {
      final above = row.key.substring(0, slash);
      if (_pagesWithChats.contains(above)) {
        setState(() => _cursor = above);
        return;
      }
    }
    final above = switch (row.node) {
      Section(:final parentId) => parentId,
      _ => row.sectionId,
    };
    if (above != null) setState(() => _cursor = above);
  }

  void _into(String notebookId) => setState(() {
    _notebook = notebookId;
    _cursor = notebookId;
  });

  /// Opens the notebook [by] one along from the one open, going round
  /// from either end; from all of them, the first or the last.
  void _stepNotebook(int by) {
    final notebooks = ref.read(notebooksProvider).value ?? const <Notebook>[];
    if (notebooks.isEmpty) return;
    final at = notebooks.indexWhere((notebook) => notebook.id == _notebook);
    final next = at < 0
        ? (by > 0 ? 0 : notebooks.length - 1)
        : (at + by) % notebooks.length;
    _into(notebooks[next].id);
  }

  /// Goes up to all the notebooks, the cursor on the one that was open.
  void _up() {
    final notebook = _notebook;
    if (notebook == null) return;
    setState(() {
      _cursor = notebook;
      _notebook = null;
      _recentCursor = null;
    });
  }

  void _nextFocus() => setState(() {
    _on = switch (_on) {
      LibraryFocus.contents => LibraryFocus.recent,
      LibraryFocus.recent => LibraryFocus.graph,
      LibraryFocus.graph => LibraryFocus.contents,
    };
  });

  /// Whether it shows less than everything: only what has the words typed,
  /// or only one kind of thing.
  bool get _narrowed => _typed.text.isNotEmpty || _kinds != LibraryKinds.all;

  void _widen() => setState(() {
    _typed.clear();
    _kinds = LibraryKinds.all;
  });

  void _previousFocus() => setState(() {
    _on = switch (_on) {
      LibraryFocus.contents => LibraryFocus.graph,
      LibraryFocus.graph => LibraryFocus.recent,
      LibraryFocus.recent => LibraryFocus.contents,
    };
  });
}

/// A heading over the list beneath it, its words over the list's.
class _Head extends StatelessWidget {
  const _Head(this.title, {required this.aside});

  final String title;
  final String aside;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Sizes.band),
    child: Heading(title, aside: aside),
  );
}

/// The line along the top: the words the library is narrowed by, and the
/// kinds of thing it shows.
class _TopLine extends StatelessWidget {
  const _TopLine({
    required this.margin,
    required this.wide,
    required this.typed,
    required this.field,
    required this.kinds,
    required this.onKinds,
    required this.onChanged,
    required this.onDone,
  });

  /// How far it is from the pane's sides.
  final double margin;

  /// Whether the pane is wide enough for the kinds to be named in it.
  final bool wide;
  final TextEditingController typed;
  final FocusNode field;
  final LibraryKinds kinds;
  final ValueChanged<LibraryKinds> onKinds;
  final VoidCallback onChanged;

  /// The field left, by Enter or Esc: what was typed stays, until Esc
  /// again.
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(margin, margin >= 36 ? 20 : 10, margin, 0),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape): onDone,
          },
          child: TypeLine(
            label: 'Search the library',
            controller: typed,
            focusNode: field,
            onChanged: (_) => onChanged(),
            onSubmitted: (_) => onDone(),
            // Too narrow a pane for them, they are a key away: f.
            trailing: wide
                ? TabRow<LibraryKinds>(
                    choices: LibraryKinds.values,
                    selected: kinds,
                    labelOf: (kinds) => kinds.label,
                    onSelected: onKinds,
                  )
                : null,
          ),
        ),
      ],
    ),
  );
}

/// The line along the foot: what the cursor is on, and its keys.
class _FootLine extends StatelessWidget {
  const _FootLine({
    required this.margin,
    required this.about,
    required this.keys,
  });

  final double margin;

  final String about;
  final List<(String, String)> keys;

  @override
  Widget build(BuildContext context) => Container(
    height: 36,
    padding: EdgeInsets.symmetric(horizontal: margin),
    alignment: Alignment.centerLeft,
    child: Text.rich(
      TextSpan(
        children: <InlineSpan>[
          if (about.isNotEmpty)
            TextSpan(
              children: <InlineSpan>[
                const TextSpan(text: 'on '),
                TextSpan(
                  text: about,
                  style: const TextStyle(color: Palette.quiet),
                ),
                const TextSpan(text: ':    '),
              ],
            ),
          for (final (key, label) in keys)
            TextSpan(
              children: <InlineSpan>[
                TextSpan(
                  text: key,
                  style: const TextStyle(color: Palette.text),
                ),
                TextSpan(text: '  $label      '),
              ],
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Lettering.aside,
    ),
  );
}
