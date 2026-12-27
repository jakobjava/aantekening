/// Where the graph's nodes are, how it is looked at, and which of them the
/// cursor is on: what the graph's window goes by, whichever way it is asked to
/// go.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'force_layout.dart';
import 'note_graph.dart';

/// How the layout is looked at: how large, and where its middle is drawn from
/// the middle of the window.
typedef GraphSight = ({Offset pan, double zoom});

class GraphView extends ChangeNotifier {
  static const double least = 0.1;
  static const double most = 6;

  /// How near the edge of the window what the cursor is on may come.
  static const double _margin = 76;

  NoteGraph? _graph;
  ForceLayout? _layout;
  NoteGraph? get graph => _graph;
  ForceLayout? get layout => _layout;

  /// What each node is joined to, by index.
  List<Set<int>> _joined = const <Set<int>>[];

  Size size = Size.zero;

  GraphSight _sight = (pan: Offset.zero, zoom: 1);
  GraphSight get sight => _sight;
  set sight(GraphSight sight) {
    _sight = sight;
    notifyListeners();
  }

  /// What the cursor is on, by index, what it came from, and how far on its way
  /// from the one to the other it is drawn.
  int? _cursor;
  int? _from;
  double _along = 1;
  int? get cursor => _cursor;

  /// What the pointer is on.
  int? _hovered;
  int? get hovered => _hovered;
  set hovered(int? node) {
    if (node == _hovered) return;
    _hovered = node;
    notifyListeners();
  }

  /// Takes in [graph], saying whether it has to be laid out: not if only names
  /// have changed.
  bool show(NoteGraph graph) {
    final before = _layout;
    final at = _cursor == null ? null : _graph?.nodes[_cursor!].id;
    _graph = graph;
    if (before != null && before.graph.sameShape(graph)) {
      notifyListeners();
      return false;
    }
    _layout = ForceLayout(
      graph,
      previous: before?.positionsById ?? const <String, Offset>{},
    );
    _joined = <Set<int>>[for (final _ in graph.nodes) <int>{}];
    for (final (parent, child) in graph.links) {
      _joined[parent].add(child);
      _joined[child].add(parent);
    }
    _hovered = null;
    _from = null;
    _along = 1;
    _cursor = at == null ? null : graph.indexOf(at);
    return true;
  }

  /// Draws what has moved.
  void moved() => notifyListeners();

  Set<int> joinedTo(int node) => _joined[node];

  Offset toView(Offset at) =>
      size.center(Offset.zero) + _sight.pan + at * _sight.zoom;

  Offset toLayout(Offset view) =>
      (view - size.center(Offset.zero) - _sight.pan) / _sight.zoom;

  /// What is drawn at [view], if anything.
  int? nodeAt(Offset view) =>
      _layout?.nodeAt(toLayout(view), slop: 5 / _sight.zoom);

  /// How large [node] is drawn.
  double radiusOf(int node) =>
      math.max(2.5, ForceLayout.radiusOf(_graph!.nodes[node]) * _sight.zoom);

  // --------------------------------------------------------------- cursor

  /// Puts the cursor on [node], drawn where it was until [along] says it has
  /// gone there.
  void put(int? node) {
    if (node == _cursor) return;
    _from = _cursor;
    _cursor = node;
    _along = _from == null ? 1 : 0;
    notifyListeners();
  }

  set along(double along) {
    _along = along;
    notifyListeners();
  }

  /// Where the ring round what the cursor is on is drawn, and how large what it
  /// goes round is.
  ({Offset center, double radius})? get ring {
    final cursor = _cursor;
    final layout = _layout;
    if (cursor == null || layout == null) return null;
    final from = _from;
    if (from == null || _along >= 1) {
      return (
        center: toView(layout.positions[cursor]),
        radius: radiusOf(cursor),
      );
    }
    return (
      center: Offset.lerp(
        toView(layout.positions[from]),
        toView(layout.positions[cursor]),
        _along,
      )!,
      radius: radiusOf(from) + (radiusOf(cursor) - radiusOf(from)) * _along,
    );
  }

  /// The node one would go to from [node] going [way]: the nearest that lies
  /// that way, one it is joined to before one it is not.
  int? toward(int node, AxisDirection way) {
    final layout = _layout;
    if (layout == null) return null;
    final at = layout.positions[node];
    final joined = _joined[node];
    // Those well to that side; only with none there, those barely.
    for (final spread in const <double>[1.2, 6]) {
      int? best;
      var least = double.infinity;
      for (var i = 0; i < layout.positions.length; i++) {
        if (i == node) continue;
        final by = layout.positions[i] - at;
        final (along, across) = switch (way) {
          AxisDirection.right => (by.dx, by.dy),
          AxisDirection.left => (-by.dx, by.dy),
          AxisDirection.down => (by.dy, by.dx),
          AxisDirection.up => (-by.dy, by.dx),
        };
        if (along <= 0 || across.abs() > spread * along) continue;
        final far = (along + 2 * across.abs()) * (joined.contains(i) ? 0.6 : 1);
        if (far < least) {
          least = far;
          best = i;
        }
      }
      if (best != null) return best;
    }
    return null;
  }

  /// [node] and all that lies in it, however deep.
  Set<int> within(int node) {
    final found = <int>{node};
    // What something is in comes before it among the links' parents only by
    // chance, so go on until nothing is added.
    for (var grown = true; grown;) {
      grown = false;
      for (final (parent, child) in _graph!.links) {
        if (found.contains(parent) && found.add(child)) grown = true;
      }
    }
    return found;
  }

  /// The first page in [node], or the page itself.
  int? firstPageIn(int node) {
    final graph = _graph!;
    if (graph.nodes[node].kind == GraphNodeKind.page) return node;
    final within = this.within(node);
    for (var i = 0; i < graph.nodes.length; i++) {
      if (within.contains(i) && graph.nodes[i].kind == GraphNodeKind.page) {
        return i;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------- sight

  /// How it is looked at with all of [nodes] in view — of all there are,
  /// without — and as large as fits.
  GraphSight around([Set<int>? nodes]) {
    final layout = _layout;
    if (layout == null || layout.positions.isEmpty || size.isEmpty) {
      return _sight;
    }
    Rect? bounds;
    for (var i = 0; i < layout.positions.length; i++) {
      if (nodes != null && !nodes.contains(i)) continue;
      final one = Rect.fromCircle(center: layout.positions[i], radius: 12);
      bounds = bounds?.expandToInclude(one) ?? one;
    }
    if (bounds == null) return _sight;
    // Room for the names: half of one beside what is outermost, and one beneath
    // the lowest.
    final zoom = math
        .min(
          (size.width - math.min(144, size.width / 4)) / bounds.width,
          (size.height - 88) / bounds.height,
        )
        .clamp(least, 2.0);
    return (pan: -bounds.center * zoom - const Offset(0, 8), zoom: zoom);
  }

  /// How it is looked at [by] as large, [view] of the window staying where it
  /// is.
  GraphSight zoomed(double by, Offset view) {
    final fixed = toLayout(view);
    final zoom = (_sight.zoom * by).clamp(least, most);
    return (pan: view - size.center(Offset.zero) - fixed * zoom, zoom: zoom);
  }

  /// [sight] moved no further than it takes for [node] to be well in view.
  GraphSight keeping(int node, [GraphSight? sight]) {
    final from = sight ?? _sight;
    final layout = _layout;
    if (layout == null || size.isEmpty) return from;
    final at =
        size.center(Offset.zero) +
        from.pan +
        layout.positions[node] * from.zoom;
    double into(double at, double whole) {
      final margin = math.min(_margin, whole / 3);
      return at.clamp(margin, whole - margin) - at;
    }

    return (
      pan: from.pan + Offset(into(at.dx, size.width), into(at.dy, size.height)),
      zoom: from.zoom,
    );
  }
}
