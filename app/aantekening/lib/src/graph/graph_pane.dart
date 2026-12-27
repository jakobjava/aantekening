/// The graph beside the page: every notebook, section and page, and how they
/// nest, with a cursor that goes from one to the next and the page following it
/// (ADR 74).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../editor/trackpad.dart';
import '../layer/page_look.dart';
import '../look/controls.dart';
import '../look/here.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import '../modes/mode_keys.dart';
import '../providers.dart';
import '../shell/side_pane.dart';
import '../shell/tabs.dart';
import 'graph_painter.dart';
import 'graph_view.dart';
import 'note_graph.dart';

/// The graph, with the keys while [active]: notebooks, sections and pages as
/// dots, each joined to what it is in, laid out as a system of forces. It is
/// shown once it has settled, and moves only as something is dragged.
///
/// h, j, k and l go to the nearest that way, and the page beside shows the one
/// the cursor is on: Enter stays there and goes to it, Escape goes back to the
/// one there was. Scrolling zooms, dragging the ground moves the view, dragging
/// a dot pulls what hangs from it along, and a click puts the cursor on it.
class GraphPane extends ConsumerStatefulWidget {
  const GraphPane({required this.active, super.key});

  final bool active;

  @override
  ConsumerState<GraphPane> createState() => _GraphPaneState();
}

class _GraphPaneState extends ConsumerState<GraphPane>
    with SingleTickerProviderStateMixin {
  /// Zoom change per logical pixel scrolled, applied exponentially, and at one
  /// press of a key.
  static const double _scrollZoomRate = 0.002;
  static const double _step = 1.3;

  final double _trackpadPanScale = trackpadPanScale();
  final GraphView _view = GraphView();
  final GraphNames _names = GraphNames();

  /// The way of the cursor from one node to the next, the view going with it.
  late final AnimationController _going = AnimationController(
    vsync: this,
    duration: Motion.glide,
  )..addListener(_gone);
  GraphSight? _fromSight;
  GraphSight? _toSight;

  /// The node being dragged, if any.
  int? _held;

  /// Where the pointer went down, which a drag picks a node up from.
  Offset? _pressedAt;
  PointerDeviceKind? _gestureKind;
  double _lastScale = 1;

  // Asked for at once, as it is wanted once this has gone too.
  late final PageLook _look;
  TabsController get _tabs => ref.read(tabsProvider.notifier);

  @override
  void initState() {
    super.initState();
    _look = ref.read(pageLookProvider.notifier);
  }

  @override
  void didUpdateWidget(GraphPane old) {
    super.didUpdateWidget(old);
    // The keys went elsewhere by the pointer, say: the page looked at stays.
    if (old.active && !widget.active) _stay();
  }

  @override
  void dispose() {
    _stay();
    _settling?.cancel();
    _going.dispose();
    _view.dispose();
    _names.clear();
    super.dispose();
  }

  /// Stays at the page looked at from here, once the window is built.
  void _stay() {
    final look = _look;
    WidgetsBinding.instance.addPostFrameCallback((_) => look.stay(keys: false));
  }

  // --------------------------------------------------------------- layout

  /// Whether it has never been shown yet, and nothing is to be seen of it
  /// until it has settled.
  bool _first = true;

  void _show(NoteGraph graph) {
    _names.trim(graph.nodes.length);
    if (!_view.show(graph)) return;
    _held = null;
    _settle();
  }

  /// The layout being worked out, a little at a time between frames, until
  /// it has settled.
  Timer? _settling;

  /// How long it is worked on at a time: a few milliseconds, so the keys
  /// are answered meanwhile.
  static const Duration _slice = Duration(milliseconds: 6);

  /// Works the layout out until it has settled, and draws it then.
  void _settle() {
    _settling?.cancel();
    _settling = Timer(Duration.zero, () {
      final layout = _view.layout;
      if (!mounted || layout == null) return;
      final watch = Stopwatch()..start();
      while (!layout.isSettled && watch.elapsed < _slice) {
        layout.step();
      }
      if (!layout.isSettled) return _settle();
      setState(() => _settling = null);
      if (_first) {
        _first = false;
        if (_nodeOf(ref.read(selectedPageProvider)) case final node?) {
          _view.put(node);
        }
        // Shown for the first time, all of it is in view.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _view.sight = _view.around();
        });
      }
      _view.moved();
    });
  }

  int? _nodeOf(String? id) => id == null ? null : _view.graph?.indexOf(id);

  /// Puts the cursor on the page [id], which was opened otherwise.
  void _follow(String? id) {
    if (_nodeOf(id) case final node?) _go(node, show: false);
  }

  /// Goes back to the page there was before one was looked at from here.
  void _back() {
    _look.back();
    _follow(ref.read(selectedPageProvider));
  }

  // --------------------------------------------------------------- cursor

  /// Puts the cursor on [node], the view gliding as far as it takes to have it
  /// in sight — or to [sight] — and, with [show], the page beside following.
  void _go(int node, {GraphSight? sight, bool show = true, bool now = false}) {
    _view.put(node);
    _glide(_view.keeping(node, sight));
    if (!show) return;
    final at = _view.graph!.nodes[node];
    if (at.kind != GraphNodeKind.page) return;
    _look.at(
      notebookId: at.notebookId,
      sectionId: at.sectionId!,
      pageId: at.id,
      now: now,
    );
  }

  void _glide(GraphSight to) {
    _fromSight = _view.sight;
    _toSight = to;
    if (stillness(context) || _first) {
      _going.value = 1;
      _gone();
    } else {
      unawaited(_going.forward(from: 0));
    }
  }

  void _gone() {
    final along = Motion.ease.transform(_going.value);
    if ((_fromSight, _toSight) case (final from?, final to?)) {
      _view.sight = (
        pan: Offset.lerp(from.pan, to.pan, along)!,
        zoom: from.zoom + (to.zoom - from.zoom) * along,
      );
    }
    _view.along = along;
  }

  /// Leaves the view where the pointer has put it.
  void _still() {
    if (_going.isAnimating) _going.value = 1;
    _fromSight = _toSight = null;
  }

  void _move(AxisDirection way) {
    final at = _view.cursor;
    final to = at == null
        ? (_view.graph?.nodes.isEmpty ?? true ? null : 0)
        : _view.toward(at, way);
    if (to != null) _go(to);
  }

  void _zoom(double by) {
    final at = _view.cursor;
    final layout = _view.layout;
    if (layout == null) return;
    final about = at == null
        ? _view.size.center(Offset.zero)
        : _view.toView(layout.positions[at]);
    final to = _view.zoomed(by, about);
    _glide(at == null ? to : _view.keeping(at, to));
  }

  /// On a page, stays there and gives it the keys; on a notebook or a section,
  /// goes into it: all of it in view, the cursor on its first page.
  void _enter() {
    final at = _view.cursor;
    if (at == null) return;
    final node = _view.graph!.nodes[at];
    if (node.kind == GraphNodeKind.page) {
      _go(at, now: true);
      _look.stay();
      _tabs.toNotes();
      return;
    }
    final first = _view.firstPageIn(at);
    final into = _view.around(_view.within(at));
    first == null ? _glide(into) : _go(first, sight: into);
  }

  KeyLayer _keys() => KeyLayer.of('Graph', <KeyAction>[
    for (final (key, arrow, way) in const <(String, String, AxisDirection)>[
      ('h', ModeKey.left, AxisDirection.left),
      ('j', ModeKey.down, AxisDirection.down),
      ('k', ModeKey.up, AxisDirection.up),
      ('l', ModeKey.right, AxisDirection.right),
    ])
      KeyAction(
        key,
        'to the next that way',
        written: 'h j k l',
        run: () => _move(way),
        also: <String>[arrow],
        counted: true,
        listed: key == 'h',
      ),
    KeyAction(ModeKey.enter, 'stay there, or go into it', run: _enter),
    KeyAction(
      '+',
      'nearer, further',
      written: '+ -',
      run: () => _zoom(_step),
      also: const <String>['=', '.'],
      counted: true,
    ),
    KeyAction(
      '-',
      'further',
      run: () => _zoom(1 / _step),
      also: const <String>[','],
      counted: true,
      listed: false,
    ),
    KeyAction('0', 'all of it', run: () => _glide(_view.around())),
  ]);

  // ------------------------------------------------------------- pointer

  void _onScaleStart(ScaleStartDetails details) {
    _still();
    _gestureKind = details.kind;
    // One finger or the mouse on a node drags it; anything else moves or
    // zooms the view.
    final single =
        details.pointerCount == 1 && details.kind != PointerDeviceKind.trackpad;
    final node = single
        ? _view.nodeAt(_pressedAt ?? details.localFocalPoint)
        : null;
    _held = node;
    if (node != null) {
      _settling?.cancel();
      _pull(node, details.localFocalPoint);
    }
  }

  /// Moves [node] to [view], and what is joined to it after it.
  void _pull(int node, Offset view) {
    final layout = _view.layout;
    if (layout == null) return;
    layout.hold(node, _view.toLayout(view));
    for (var i = 0; i < 3; i++) {
      layout.step();
    }
    _view.moved();
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_held case final held?) return _pull(held, details.localFocalPoint);
    var sight = _view.sight;
    if (details.scale != 1) {
      sight = _view.zoomed(details.scale / _lastScale, details.localFocalPoint);
    }
    _lastScale = details.scale;
    // Linux reports touchpad movement several times over; see
    // trackpadPanScale.
    final scale = _gestureKind == PointerDeviceKind.trackpad
        ? _trackpadPanScale
        : 1.0;
    _view.sight = (
      pan: sight.pan + details.focalPointDelta * scale,
      zoom: sight.zoom,
    );
  }

  void _onScaleEnd(ScaleEndDetails details) {
    _lastScale = 1;
    if (_held != null) {
      _view.layout?.release();
      _held = null;
      _settle();
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _still();
      _view.sight = _view.zoomed(
        math.exp(-event.scrollDelta.dy * _scrollZoomRate),
        event.localPosition,
      );
    });
  }

  /// Points at [node], or at nothing: the pointer shows it can be clicked, and
  /// the graph lights it and what it is joined to.
  void _hover(int? node) {
    if (node == _view.hovered) return;
    setState(() => _view.hovered = node);
  }

  void _tap(Offset at) {
    final node = _view.nodeAt(at);
    if (node == null) return;
    _go(node, now: true);
    _look.stay(keys: false);
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    ref
      ..listen<AsyncValue<NoteGraph>>(noteGraphProvider, (_, next) {
        if (next.value case final graph?) _show(graph);
      })
      ..listen<String?>(selectedPageProvider, (_, page) {
        // Not the one looked at from here, which the cursor is on already.
        if (page != null && page != _look.put) _follow(page);
      });
    final loaded = ref.watch(noteGraphProvider);
    if (_view.graph == null && loaded.value != null) _show(loaded.value!);
    final graph = _view.graph;

    final Widget body;
    if (graph == null) {
      body = loaded.hasError
          ? EmptyMessage(
              'The graph could not be drawn',
              detail: '${loaded.error}',
            )
          : const Loading();
    } else if (_first) {
      body = const Loading(what: 'laying the graph out');
    } else if (graph.nodes.isEmpty) {
      body = const EmptyMessage('No notebooks yet');
    } else {
      body = _drawn(context);
    }
    return SidePaneFrame(
      pane: SidePane.graph,
      active: widget.active,
      about: graph == null ? null : _counted(graph),
      keys: _keys,
      onEscape: _back,
      onMenu: () => _look.stay(keys: false),
      trailing: <Widget>[
        SmallButton(
          'All of it',
          tooltip: 'All of the graph in view',
          onPressed: graph == null ? null : () => _glide(_view.around()),
        ),
        const SizedBox(width: 4),
      ],
      child: LayoutBuilder(
        builder: (context, constraints) {
          _view.size = constraints.biggest;
          return body;
        },
      ),
    );
  }

  static String _counted(NoteGraph graph) {
    int many(GraphNodeKind kind) =>
        graph.nodes.where((node) => node.kind == kind).length;
    String said(int count, String one) =>
        '$count ${count == 1 ? one : '${one}s'}';
    return '${said(many(GraphNodeKind.page), 'page')} in '
        '${said(many(GraphNodeKind.notebook), 'notebook')}';
  }

  Widget _drawn(BuildContext context) {
    final notebooks = ref.watch(notebooksProvider).value;
    return ClipRect(
      child: Listener(
        onPointerDown: (event) => _pressedAt = event.localPosition,
        onPointerSignal: _onPointerSignal,
        child: MouseRegion(
          onHover: (event) => _hover(_view.nodeAt(event.localPosition)),
          onExit: (_) => _hover(null),
          cursor: _view.hovered == null
              ? SystemMouseCursors.grab
              : SystemMouseCursors.click,
          child: GestureDetector(
            onScaleStart: _onScaleStart,
            onScaleUpdate: _onScaleUpdate,
            onScaleEnd: _onScaleEnd,
            onTapUp: (details) => _tap(details.localPosition),
            child: CustomPaint(
              size: Size.infinite,
              painter: GraphPainter(
                view: _view,
                names: _names,
                current: ref.watch(selectedPageProvider),
                colours: <String, Color>{
                  for (final notebook in notebooks ?? const <Never>[])
                    notebook.id: Here.seen(notebookColour(notebook)),
                },
                tones: context.tones,
                style: Lettering.label(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
