/// The panes what is in the layer stands in: a ground with a hairline round
/// it, its name along its top.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../look/band.dart';
import '../look/line_icon.dart';
import '../look/palette.dart';
import '../look/tones.dart';
import 'field_cursor.dart';

/// Between one pane and the next.
const double paneGap = 8;

/// A pane of the layer, named [title], with what is said about it at the end of
/// its head.
class LayerPane extends StatelessWidget {
  const LayerPane({
    required this.title,
    required this.child,
    this.aside,
    this.keys = false,
    this.fills = false,
    this.shrinks = false,
    this.sign,
    this.onHead,
    this.padding = const EdgeInsets.all(5),
    super.key,
  });

  /// Written along its top; empty, it has no head.
  final String title;
  final String? aside;
  final Widget child;

  /// What stands before its name: a notebook's colour, say.
  final Widget? sign;

  /// Goes to all there is of what is in it, by a press on its head.
  final VoidCallback? onHead;

  /// Whether the keys are in this one, of several side by side.
  final bool keys;

  /// Whether [child] fills what height there is, rather than being as tall as
  /// it is.
  final bool fills;

  /// Whether [child], a list, is no taller than there is room for, scrolling
  /// what is left of it.
  final bool shrinks;
  final EdgeInsets padding;

  /// How tall its head is, and for a finger.
  static const double head = 28;
  static const double touchHead = 42;

  /// How much taller it is than what is in it, and how much wider.
  static const double chrome = head + 2 * 5 + 2;
  static const double sides = 2 * 5;

  @override
  Widget build(BuildContext context) {
    final body = Padding(padding: padding, child: child);
    final touched = context.tones.touched;
    final said = touched
        ? Lettering.aside.copyWith(fontSize: Lettering.touchSmall)
        : Lettering.aside;
    return CustomPaint(
      painter: _PaneGround(edge: keys ? Palette.edge : Palette.line),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (title.isNotEmpty)
            _pressed(
              Container(
                height: touched ? touchHead : head,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Palette.line)),
                ),
                child: Row(
                  children: <Widget>[
                    if (sign case final sign?) ...<Widget>[
                      sign,
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: title.length < 8 ? 1 : 3,
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Lettering.label(color: Palette.text).copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: touched ? Lettering.touchSmall : null,
                          ),
                        ),
                      ),
                    ),
                    if (aside case final aside?) ...<Widget>[
                      const SizedBox(width: 12),
                      // A count is as wide as it is; words have what the name can
                      // do without.
                      if (aside.length < 6)
                        Text(aside, style: said)
                      else
                        Expanded(
                          flex: 2,
                          child: Text(
                            aside,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: said,
                          ),
                        ),
                    ],
                    if (onHead != null) ...const <Widget>[
                      SizedBox(width: 8),
                      LineIconView(
                        LineIcon.on,
                        colour: Palette.quiet,
                        size: 14,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (fills)
            Expanded(child: body)
          else if (shrinks)
            Flexible(child: body)
          else
            body,
        ],
      ),
    );
  }

  Widget _pressed(Widget head) => onHead == null
      ? head
      : Band(
          onTap: onHead,
          corners: BorderRadius.vertical(top: Corners.sheet.topLeft),
          child: head,
        );
}

/// The ground of a pane, lit a little from above: its upper edge catches the
/// light, and it lies a hair over what is behind it (ADR 71).
class _PaneGround extends CustomPainter {
  const _PaneGround({required this.edge});

  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Corners.sheet.toRRect(Offset.zero & size);
    final light = Offset.zero & Size(size.width, 60);
    Shader fall(Color from, Color to) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[from, to],
    ).createShader(light);
    Shadows.paint(canvas, whole, Shadows.card);
    canvas
      ..drawRRect(
        whole,
        Paint()
          ..shader = fall(
            Color.lerp(Palette.float, Palette.white, 0.05)!,
            Palette.float,
          ),
      )
      ..drawRRect(
        whole.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..shader = fall(Color.lerp(edge, Palette.white, 0.14)!, edge),
      );
  }

  @override
  bool shouldRepaint(_PaneGround old) => old.edge != edge;
}

/// [LayerPane] about spots a cursor goes between, the band behind them drawn
/// on it.
class SpotPane extends StatelessWidget {
  const SpotPane({
    required this.title,
    required this.child,
    this.aside,
    super.key,
  });

  final String title;
  final String? aside;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayerPane(
    title: title,
    aside: aside,
    child: BandGround(child: child),
  );
}

/// Lays panes in as few rows as they fit in, each as wide as its share of its
/// row, all of a row as tall as the tallest.
class PaneRows extends StatelessWidget {
  const PaneRows({required this.panes, super.key});

  /// Each pane, its share of the width, and the least it can be.
  final List<({Widget pane, double share, double least})> panes;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final rows = _rows(<double>[
        for (final each in panes) each.least,
      ], constraints.maxWidth);
      var at = 0;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (index, count) in rows.indexed) ...<Widget>[
            if (index > 0) const SizedBox(height: paneGap),
            LevelRow(
              gap: paneGap,
              shares: <double>[
                for (final each in panes.sublist(at, at + count)) each.share,
              ],
              children: <Widget>[
                for (final each in panes.sublist(at, at += count)) each.pane,
              ],
            ),
          ],
        ],
      );
    },
  );

  /// How many of [least], in order, go in each row [width] wide: in as few
  /// rows as will do, as even as they can be.
  static List<int> _rows(List<double> least, double width) {
    double wide(int from, int to) =>
        least.sublist(from, to).fold(0.0, (sum, each) => sum + each) +
        paneGap * (to - from - 1);
    for (var rows = 1; rows < least.length; rows++) {
      List<int>? best;
      var narrowest = double.infinity;
      void split(int from, List<int> counts, double widest) {
        final left = rows - counts.length;
        if (left == 0) {
          if (from == least.length && widest < narrowest) {
            narrowest = widest;
            best = counts;
          }
          return;
        }
        for (var to = from + 1; to <= least.length - left + 1; to++) {
          final row = wide(from, to);
          if (row > width) break;
          split(to, <int>[...counts, to - from], row > widest ? row : widest);
        }
      }

      split(0, const <int>[], 0);
      if (best case final found?) return found;
    }
    return List<int>.filled(least.length, 1);
  }
}

/// [children] side by side, [gap] apart, each as wide as its share of the row
/// and all as tall as the tallest: laid out once to see how tall that is, and
/// once more to be it.
class LevelRow extends MultiChildRenderObjectWidget {
  const LevelRow({
    required this.shares,
    required this.gap,
    required super.children,
    super.key,
  });

  final List<double> shares;
  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLevelRow(shares, gap);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderLevelRow).setTo(shares, gap);
}

class _LevelData extends ContainerBoxParentData<RenderBox> {}

class _RenderLevelRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _LevelData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _LevelData> {
  _RenderLevelRow(this._shares, this._gap);

  List<double> _shares;
  double _gap;

  void setTo(List<double> shares, double gap) {
    if (listEquals(shares, _shares) && gap == _gap) return;
    _shares = shares;
    _gap = gap;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _LevelData) child.parentData = _LevelData();
  }

  @override
  void performLayout() {
    final whole = constraints.maxWidth;
    final room = math.max(0.0, whole - _gap * (childCount - 1));
    final shares = _shares.fold(0.0, (sum, share) => sum + share);
    var tallest = 0.0;
    var i = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(
        BoxConstraints.tightFor(width: room * _shares[i++] / shares),
        parentUsesSize: true,
      );
      tallest = math.max(tallest, child.size.height);
    }
    var x = 0.0;
    i = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final width = room * _shares[i++] / shares;
      // At least as tall, and no more fixed than that: held to one height, it
      // would keep it once more came to be in it.
      child.layout(
        BoxConstraints(minWidth: width, maxWidth: width, minHeight: tallest),
        parentUsesSize: true,
      );
      (child.parentData! as _LevelData).offset = Offset(x, 0);
      x += width + _gap;
    }
    size = constraints.constrain(Size(whole, tallest));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
