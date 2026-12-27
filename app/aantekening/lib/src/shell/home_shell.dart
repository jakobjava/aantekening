/// The application window.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/chat_pane.dart';
import '../commands/command_keys.dart';
import '../commands/editor_keys.dart';
import '../commands/key_chord.dart';
import '../commands/shortcuts.dart';
import '../desktop_window.dart';
import '../editor/page_editor.dart';
import '../files/notes_keeper.dart';
import '../layer/bar_choices.dart';
import '../layer/layer.dart';
import '../layer/layer_frame.dart';
import '../layer/page_look.dart';
import '../library/library_pane.dart';
import '../look/control_warmup.dart';
import '../look/controls.dart';
import '../look/floating_pane.dart';
import '../look/here.dart';
import '../look/palette.dart';
import '../look/tones.dart';
import '../preferences.dart';
import '../providers.dart';
import '../search/search_line.dart';
import 'recent_pages.dart';
import 'status_line.dart';
import 'tab_titles.dart';
import 'tabs.dart';
import 'window_commands.dart';

/// The page of the tab showing, filling the window under the bar along its
/// top — and nothing else, until it is summoned: the menu, the picker, the
/// search line.
///
/// There is one editor, which shows whichever tab is showing: what each tab
/// has open is kept by [tabsProvider].
///
/// Every shortcut with Ctrl, Alt or Meta is caught here, wherever the
/// keyboard is, and run as the command it is bound to; Alt and a digit
/// shows that tab.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  late final VoidCallback _unregister;

  @override
  void initState() {
    super.initState();
    unawaited(_forgetMissing());
    // And each time the notes open again: tried again after they could not
    // be, or opened from another folder.
    ref.listenManual<AsyncValue<AantekeningStore>>(
      storeProvider,
      (_, next) => unawaited(_opened(next.value)),
    );
    // What panes are made of is laid out once, unseen, as the window opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) warmControls(context);
    });
    // The desktop lists windows by what is open in them.
    ref.listenManual<String?>(windowTitleProvider, (_, title) {
      if (title != null) DesktopWindow.name(title);
    }, fireImmediately: true);
    _unregister = ref
        .read(commandHandlersProvider)
        .register(windowCommands(context, ref));
  }

  @override
  void dispose() {
    _unregister();
    super.dispose();
  }

  /// Shows the tab Alt and a digit number.
  bool _showTab(KeyChord chord) {
    final tab = EditorKey.showTab.chords.indexOf(chord);
    if (tab < 0) return false;
    ref.read(tabsProvider.notifier).showNumber(tab + 1);
    return true;
  }

  /// Once the workspace and the tabs kept from the last session have been
  /// read, lets no tab show what is no longer there.
  Future<void> _forgetMissing() async {
    final AantekeningStore store;
    try {
      store = await ref.read(storeProvider.future);
    } on Object {
      // The window says why the notes could not be opened.
      return;
    }
    await _opened(store);
  }

  /// The notes last opened, and seen to.
  AantekeningStore? _seen;

  Future<void> _opened(AantekeningStore? store) async {
    if (store == null || identical(store, _seen)) return;
    _seen = store;
    await ref.read(preferencesProvider.future);
    if (!mounted) return;
    await ref.read(tabsProvider.notifier).forgetMissing(store);
  }

  @override
  Widget build(BuildContext context) {
    // The pages opened lately are offered first: those stayed at, not those
    // passed through in the layer.
    void visit() {
      final pageId = ref.read(selectedPageProvider);
      if (pageId == null || ref.read(pageLookProvider) != null) return;
      ref.read(recentPagesProvider.notifier).visit(pageId);
    }

    ref
      ..listen<String?>(selectedPageProvider, (_, _) => visit())
      ..listen<String?>(pageLookProvider, (_, _) => visit());
    // A search line or the layer summoned as the notes opened is never shown
    // if they could not be: what was typed ahead for it lets the keys go
    // again.
    ref.listen<AsyncValue<AantekeningStore>>(storeProvider, (_, next) {
      if (next.hasError && !next.isLoading) {
        ref.read(searchLineProvider.notifier).close();
        ref.read(layerProvider.notifier).close();
      }
    });
    final store = ref.watch(storeProvider);

    return NotesKeeper(
      child: CommandKeys(
        onChord: _showTab,
        child: Scaffold(
          body: store.when(
            loading: () => const Loading(),
            error: (error, stack) => EmptyMessage(
              switch (error) {
                NotesInUse() => 'aantekening is open already',
                NotesFolderMissing() => 'The notes cannot be found',
                _ => 'The workspace could not be opened',
              },
              detail: '$error',
              actions: <Widget>[
                PillButton(
                  'Try again',
                  lit: true,
                  onPressed: () => ref.invalidate(storeProvider),
                ),
                if (error is NotesFolderMissing)
                  PillButton(
                    'Start new notes there',
                    onPressed: () => unawaited(startNewNotes(ref)),
                  ),
              ],
            ),
            // The bar along its side of the window; the pages, and what
            // floats over them, in the rest; and between them, once it is
            // asked for, the layer.
            data: (_) => LayerFrame(
              bar: const StatusLine(),
              child: Stack(
                children: <Widget>[
                  const Positioned.fill(child: _Panes()),
                  if (ref.watch(searchLineProvider))
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(_floatingMargin),
                        child: FloatingPane(
                          pane: Pane.search,
                          natural: SearchLine.natural,
                          // By the bar, growing down from it.
                          position: (area, size) =>
                              Offset((area.width - size.width) / 2, _searchGap),
                          minSize: const Size(280, SearchLine.height),
                          child: const SearchLine(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How far the search line opens from the bar.
const double _searchGap = 2;

/// The least either side of a split is shown at: narrower, or less tall,
/// only the one with the keys is shown.
const double _leastWide = 320;
const double _leastTall = 220;

/// How far what floats over the pages keeps from their edges.
const double _floatingMargin = 6;

/// The page of the tab showing — or, the window split, it and the page of
/// the tab beside it, side by side or one above the other, in the order of
/// their tabs. A click in the one without the keys gives it them, and the
/// line between them is dragged to share the window out otherwise.
class _Panes extends ConsumerStatefulWidget {
  const _Panes();

  @override
  ConsumerState<_Panes> createState() => _PanesState();
}

class _PanesState extends ConsumerState<_Panes> {
  /// The first pane's share while the line between them is dragged, saved
  /// once it is let go; and the share, and how far the pointer has moved,
  /// since it was taken hold of.
  double? _dragged;
  double _from = SplitShare.even;
  double _moved = 0;

  @override
  Widget build(BuildContext context) {
    // Only which tabs show, and how; what each shows is its pane's.
    final (active, beside, stacked) = ref.watch(
      tabsProvider.select((tabs) => (tabs.active, tabs.beside, tabs.stacked)),
    );
    // Nothing lies over the pages: the status line is beside them.
    if (beside == null) {
      return _Pane(slot: _Slot.first, index: active);
    }
    final first = math.min(active, beside);
    final second = math.max(active, beside);
    final saved = ref.watch(splitShareProvider);
    final share = _dragged ?? saved;
    final axis = stacked ? Axis.vertical : Axis.horizontal;
    return LayoutBuilder(
      builder: (context, constraints) {
        final whole = stacked ? constraints.maxHeight : constraints.maxWidth;
        // Too small a window for both: the one with the keys has it, the
        // other still beside it, a key away, and back as the window grows.
        if (whole < 2 * (stacked ? _leastTall : _leastWide)) {
          return _Pane(
            slot: active == first ? _Slot.first : _Slot.second,
            index: active,
          );
        }
        final room = math.max(whole - _SplitLine.thickness, 0.0);
        final firstExtent = (room * share).roundToDouble();
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Between the two the grey shows, over the shadow of both.
            DecoratedBox(
              decoration: BoxDecoration(
                color: context.tones.pane,
                borderRadius: Corners.pageBy(ref.watch(barSideProvider).inward),
              ),
              child: Flex(
                direction: axis,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(
                    width: stacked ? null : firstExtent,
                    height: stacked ? firstExtent : null,
                    child: _Pane(slot: _Slot.first, index: first, split: true),
                  ),
                  const SizedBox.square(dimension: _SplitLine.thickness),
                  Expanded(
                    child: _Pane(
                      slot: _Slot.second,
                      index: second,
                      split: true,
                    ),
                  ),
                ],
              ),
            ),
            _SplitLine(
              axis: axis,
              at: firstExtent,
              onDragStart: () {
                _from = share;
                _moved = 0;
              },
              onDrag: (moved) => setState(() {
                _moved += moved;
                _dragged = room == 0
                    ? share
                    : SplitShare.clamp(_from + _moved / room);
              }),
              onDragEnd: () {
                final dragged = _dragged;
                if (dragged == null) return;
                ref.read(splitShareProvider.notifier).set(dragged);
                setState(() => _dragged = null);
              },
              onReset: () =>
                  ref.read(splitShareProvider.notifier).set(SplitShare.even),
            ),
          ],
        );
      },
    );
  }
}

/// Where the line between two panes is taken hold of: a strip wider than
/// it is, over its middle, which shows it is taken in the accent.
class _SplitLine extends StatefulWidget {
  const _SplitLine({
    required this.axis,
    required this.at,
    required this.onDragStart,
    required this.onDrag,
    required this.onDragEnd,
    required this.onReset,
  });

  /// How far the panes are apart.
  static const double thickness = Sizes.sheetGap;

  /// How wide the strip it is taken hold of by is.
  static const double reach = 9;

  /// The way the panes lie along.
  final Axis axis;

  /// How far along the line lies.
  final double at;

  final VoidCallback onDragStart;

  /// Called with how far the pointer moved along [axis], as it drags the
  /// line.
  final ValueChanged<double> onDrag;
  final VoidCallback onDragEnd;

  /// Called on a double click: half each again.
  final VoidCallback onReset;

  @override
  State<_SplitLine> createState() => _SplitLineState();
}

class _SplitLineState extends State<_SplitLine> {
  bool _held = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final across = widget.axis == Axis.horizontal;
    final start = widget.at + _SplitLine.thickness / 2 - _SplitLine.reach / 2;
    void let() {
      setState(() => _held = false);
      widget.onDragEnd();
    }

    final strip = MouseRegion(
      cursor: across
          ? SystemMouseCursors.resizeLeftRight
          : SystemMouseCursors.resizeUpDown,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // From where it was pressed, so the line keeps under the pointer.
        dragStartBehavior: DragStartBehavior.down,
        onDoubleTap: widget.onReset,
        onPanStart: (_) {
          setState(() => _held = true);
          widget.onDragStart();
        },
        onPanUpdate: (details) =>
            widget.onDrag(across ? details.delta.dx : details.delta.dy),
        onPanEnd: (_) => let(),
        onPanCancel: let,
        child: Center(
          child: Container(
            width: across ? 2 : double.infinity,
            height: across ? double.infinity : 2,
            color: _held || _hovered ? context.tones.emphasis : null,
          ),
        ),
      ),
    );
    return across
        ? Positioned(
            left: start,
            top: 0,
            bottom: 0,
            width: _SplitLine.reach,
            child: strip,
          )
        : Positioned(
            top: start,
            left: 0,
            right: 0,
            height: _SplitLine.reach,
            child: strip,
          );
  }
}

/// Where a pane is: the first, or the only one, and the second. Its editor
/// stays with its place, so giving the keys to the other pane opens no
/// page again.
enum _Slot { first, second }

class _Pane extends ConsumerWidget {
  const _Pane({required this.slot, required this.index, this.split = false});

  final _Slot slot;

  /// Whether another shows beside it.
  final bool split;

  /// The tab it shows.
  final int index;

  /// A sheet that goes on past the window, its corners soft by the bar; or one
  /// of two, soft at each corner, the one with the keys with an edge in the
  /// colour of where one is.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keys = ref.watch(
      tabsProvider.select(
        (tabs) => tabs.beside != null && index == tabs.active,
      ),
    );
    final corners = split
        ? Corners.page
        : Corners.pageBy(ref.watch(barSideProvider).inward);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: corners),
      foregroundDecoration: split && keys
          ? BoxDecoration(
              borderRadius: corners,
              border: Border.all(color: context.here, width: 2),
            )
          : const BoxDecoration(),
      child: _shown(context, ref),
    );
  }

  Widget _shown(BuildContext context, WidgetRef ref) {
    // Only what the editor is given: a search, or another tab changing,
    // builds it no more.
    final (pageId, active, chat, library) = ref.watch(
      tabsProvider.select((tabs) {
        // Watched until the panes are built again for fewer tabs.
        if (index >= tabs.tabs.length) return (null, false, false, null);
        final tab = tabs.tabs[index];
        return (
          tab.pageId,
          index == tabs.active,
          tab.chat,
          tab.library ? tab.id : null,
        );
      }),
    );
    final onPointerDown = active
        ? null
        : (PointerDownEvent _) =>
              ref.read(tabsProvider.notifier).activate(index);
    // The chat's tab shows the chat where a page would be.
    if (chat) {
      return Listener(
        onPointerDown: onPointerDown,
        child: ChatPane(active: active),
      );
    }
    // A tab turned into the library shows it, until it is left (ADR 63).
    if (library != null) {
      return Listener(
        onPointerDown: onPointerDown,
        child: LibraryPane(
          key: ValueKey<int>(library),
          tabId: library,
          active: active,
        ),
      );
    }
    // The same page may be open in both panes, each looking at a part of
    // it: what is done to it in one is done in the other.
    final editor = PageEditor(
      key: ValueKey<_Slot>(slot),
      pageId: pageId,
      active: active,
    );
    // Built the same whichever has the keys, so giving them to the other
    // pane keeps both editors as they are, and neither is drawn again.
    return Listener(
      // A click in it gives it the keys, and goes on to what was clicked.
      onPointerDown: onPointerDown,
      child: editor,
    );
  }
}
