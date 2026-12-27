/// Drawing the graph: each notebook in its own colour, what the cursor is on
/// ringed, and what that is joined to brighter than the rest.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../look/palette.dart';
import '../look/tones.dart';
import 'graph_view.dart';
import 'note_graph.dart';

/// The names of the graph's nodes, laid out once and drawn at every frame.
class GraphNames {
  final Map<(String, String, bool), TextPainter> _laid =
      <(String, String, bool), TextPainter>{};
  TextStyle? _style;

  /// The widest a name is written.
  static const double widest = 160;

  void clear() {
    for (final name in _laid.values) {
      name.dispose();
    }
    _laid.clear();
  }

  /// Lets go of names of nodes since renamed or gone, once there are many.
  void trim(int nodes) {
    if (_laid.length > 3 * nodes) clear();
  }

  /// [node]'s name in [style], stepped back if [faded].
  TextPainter of(
    GraphNode node, {
    required bool faded,
    required TextStyle style,
  }) {
    if (style != _style) {
      clear();
      _style = style;
    }
    return _laid[(node.id, node.label, faded)] ??= TextPainter(
      text: TextSpan(
        text: node.label,
        style: style.copyWith(
          color: faded ? Palette.dim : Palette.text,
          fontWeight: node.kind == GraphNodeKind.page
              ? FontWeight.w400
              : FontWeight.w700,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: widest);
  }
}

/// Draws the graph as [view] has it.
class GraphPainter extends CustomPainter {
  GraphPainter({
    required this.view,
    required this.names,
    required this.current,
    required this.colours,
    required this.tones,
    required this.style,
  }) : super(repaint: view);

  final GraphView view;
  final GraphNames names;

  /// The page open beside it, by id.
  final String? current;

  /// Each notebook's colour, by id.
  final Map<String, Color> colours;
  final Tones tones;
  final TextStyle style;

  /// Names are written of notebooks and sections from this zoom, and of pages
  /// from [_pagesNamed].
  static const double _placesNamed = 0.5;
  static const double _pagesNamed = 0.95;

  /// How far past a node's dot its name can reach: half the widest name, and
  /// the height of one in large type below it.
  static const double _reach = GraphNames.widest / 2 + 10;

  @override
  void paint(Canvas canvas, Size size) {
    final layout = view.layout;
    final graph = view.graph;
    if (layout == null || graph == null) return;
    final zoom = view.sight.zoom;
    final on = view.hovered ?? view.cursor;
    final lit = <int>{?on, if (on != null) ...view.joinedTo(on)};
    Offset at(int node) => view.toView(layout.positions[node]);
    Color colourOf(int node) =>
        colours[graph.nodes[node].notebookId] ?? Palette.blue;

    // Links, those of what the cursor is on brighter, over the rest.
    final link = Paint()
      ..strokeWidth = math.max(1.2, zoom * 1.4)
      ..strokeCap = StrokeCap.round
      ..color = Palette.edge;
    final litLink = Paint()
      ..strokeWidth = math.max(1.8, zoom * 2)
      ..strokeCap = StrokeCap.round
      ..color = Palette.quiet;
    bool isLit((int, int) each) => each.$1 == on || each.$2 == on;
    for (final each in graph.links) {
      if (!isLit(each)) canvas.drawLine(at(each.$1), at(each.$2), link);
    }
    for (final each in graph.links) {
      if (isLit(each)) canvas.drawLine(at(each.$1), at(each.$2), litLink);
    }

    // Notebooks solid and sections rings, pages small: told apart by their
    // shape, as they all have their notebook's colour.
    final named = <({int rank, int node, Offset center, double radius})>[];
    final seen = Offset.zero & size;
    for (var i = 0; i < graph.nodes.length; i++) {
      final node = graph.nodes[i];
      final center = at(i);
      final radius = view.radiusOf(i);
      // One out of view is neither drawn nor named: it is out of view with
      // its ring and the longest name it could have.
      if (!seen.inflate(radius + _reach).contains(center)) continue;
      final here = lit.contains(i);
      final own = colourOf(i);
      final colour = on == null || here
          ? own
          : Color.lerp(tones.base, own, 0.5)!;
      if (node.kind == GraphNodeKind.section) {
        final width = math.max(2.0, radius * 0.34);
        canvas
          ..drawCircle(center, radius, Paint()..color = tones.base)
          ..drawCircle(
            center,
            radius - width / 2,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = width
              ..color = colour,
          );
      } else {
        canvas.drawCircle(center, radius, Paint()..color = colour);
      }
      // The page open, the cursor elsewhere.
      if (node.id == current && i != view.cursor) {
        canvas.drawCircle(
          center,
          radius + 3.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Palette.quiet,
        );
      }
      if (!here &&
          node.id != current &&
          zoom <
              (node.kind == GraphNodeKind.page ? _pagesNamed : _placesNamed)) {
        continue;
      }
      named.add((
        rank: i == on
            ? 0
            : here || node.id == current
            ? 1
            : switch (node.kind) {
                GraphNodeKind.notebook => 2,
                GraphNodeKind.section => 3,
                GraphNodeKind.page => 4,
              },
        node: i,
        center: center,
        radius: radius,
      ));
    }

    if (view.ring case (:final center, :final radius)) {
      canvas.drawCircle(
        center,
        radius + 5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = Palette.text,
      );
    }

    // Names go over every node, the most telling first: what the cursor is on
    // and what that is joined to, then notebooks, sections and pages. One that
    // would cover a name already there is left out until zooming in makes room
    // for it, and each stands on the ground, clear of the links.
    named.sort(
      (a, b) => a.rank != b.rank ? a.rank - b.rank : a.node.compareTo(b.node),
    );
    final taken = _Taken();
    final ground = Paint()..color = tones.base.withValues(alpha: 0.82);
    for (final name in named) {
      final words = names.of(
        graph.nodes[name.node],
        faded: on != null && !lit.contains(name.node),
        style: style,
      );
      final under = name.radius + (name.node == view.cursor ? 9 : 4);
      final from = name.center + Offset(-words.width / 2, under);
      final box = (from & words.size).inflate(2);
      if (!seen.overlaps(box) || taken.overlaps(box)) continue;
      taken.add(box);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(box.left - 2, box.top + 2, box.right + 2, box.bottom),
          const Radius.circular(4),
        ),
        ground,
      );
      words.paint(canvas, from);
    }
  }

  @override
  bool shouldRepaint(GraphPainter old) =>
      old.view != view ||
      old.current != current ||
      old.colours != colours ||
      old.tones != tones ||
      old.style != style;
}

/// The boxes names are written in, kept by the squares of the view they cover
/// so a new one is held against only those near it.
class _Taken {
  static const double _square = 64;

  final Map<(int, int), List<Rect>> _bySquare = <(int, int), List<Rect>>{};

  Iterable<(int, int)> _squaresOf(Rect box) sync* {
    for (
      var column = (box.left / _square).floor();
      column <= (box.right / _square).floor();
      column++
    ) {
      for (
        var row = (box.top / _square).floor();
        row <= (box.bottom / _square).floor();
        row++
      ) {
        yield (column, row);
      }
    }
  }

  bool overlaps(Rect box) =>
      _squaresOf(box)
          .any((square) => _bySquare[square]?.any(box.overlaps) ?? false);

  void add(Rect box) {
    for (final square in _squaresOf(box)) {
      (_bySquare[square] ??= <Rect>[]).add(box);
    }
  }
}
