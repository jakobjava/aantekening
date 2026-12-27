/// A list stepped through by the keys, which keeps the row the keys are on
/// in view, a band behind it that glides from row to row.
library;

import 'package:flutter/widgets.dart';

import 'band.dart';
import 'here.dart';
import 'motion.dart';
import 'moving_rows.dart';
import 'palette.dart';

/// A list of rows each [itemExtent] tall — taller with larger words, as
/// [scaled] makes it — one of them the [cursor]'s: as the
/// cursor moves — by the keys, or as the list changes under it — the list
/// scrolls just far enough to show its row whole, as it does when it first
/// shows.
class CursorList extends StatefulWidget {
  const CursorList({
    required this.itemCount,
    required this.itemExtent,
    required this.itemBuilder,
    required this.cursor,
    this.padding = EdgeInsets.zero,
    this.shrinkWrap = false,
    this.keys,
    this.moving = Motion.fold,
    this.active = true,
    super.key,
  });

  final int itemCount;
  final double itemExtent;
  final IndexedWidgetBuilder itemBuilder;

  /// The row the keys are on, or null for none.
  final int? cursor;

  final EdgeInsets padding;
  final bool shrinkWrap;

  /// What tells the rows apart, where some may open and shut: then they move
  /// to their places.
  final List<String>? keys;

  /// How long they take to.
  final Duration moving;

  /// Whether the keys are in this list, rather than in one beside it: the
  /// band is fainter where they are not.
  final bool active;

  /// [extent], the height of a row of words of their usual size, made as
  /// much taller as the words are made larger: rows hold what is in them
  /// at any size of words.
  static double scaled(BuildContext context, double extent) {
    const words = Lettering.body;
    final scale = MediaQuery.textScalerOf(context).scale(words) / words;
    return scale <= 1 ? extent : extent * scale;
  }

  @override
  State<CursorList> createState() => _CursorListState();
}

class _CursorListState extends State<CursorList>
    with SingleTickerProviderStateMixin {
  final ScrollController _scroll = ScrollController();

  /// The band on its way from the row it was behind.
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: Motion.glide,
    value: 1,
  );
  double _from = 0;

  /// Where the band is, in rows.
  double get _band {
    final to = (widget.cursor ?? 0).toDouble();
    return _from + (to - _from) * Motion.ease.transform(_glide.value);
  }

  @override
  void initState() {
    super.initState();
    _revealAfterLayout();
  }

  @override
  void didUpdateWidget(CursorList old) {
    super.didUpdateWidget(old);
    if (old.cursor != widget.cursor ||
        old.itemCount != widget.itemCount ||
        old.itemExtent != widget.itemExtent) {
      _revealAfterLayout();
    }
    if (old.cursor != widget.cursor) {
      // A key held down goes along row by row; what became of the list under
      // it, or a list the keys just came to, is no way it went.
      if (_glide.isAnimating ||
          old.cursor == null ||
          widget.cursor == null ||
          old.itemCount != widget.itemCount ||
          stillness(context)) {
        _glide.value = 1;
      } else {
        _from = old.cursor!.toDouble();
        _glide.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _glide.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Shows the cursor's row once the list is laid out, and knows how far
  /// it reaches.
  void _revealAfterLayout() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());

  void _reveal() {
    final cursor = widget.cursor;
    if (!mounted || cursor == null || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (!position.hasContentDimensions || !position.hasViewportDimension) {
      return;
    }
    // From the edge of the list for the first and last rows, so its padding
    // shows with them.
    final top = cursor == 0 ? 0.0 : widget.padding.top + cursor * _extent;
    final bottom = cursor == widget.itemCount - 1
        ? position.maxScrollExtent + position.viewportDimension
        : widget.padding.top + (cursor + 1) * _extent;
    final double to;
    if (top < position.pixels) {
      to = top;
    } else if (bottom > position.pixels + position.viewportDimension) {
      to = bottom - position.viewportDimension;
    } else {
      return;
    }
    _scroll.jumpTo(
      to.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  double get _extent => CursorList.scaled(context, widget.itemExtent);

  @override
  Widget build(BuildContext context) {
    final extent = _extent;
    _BandPainter band({required bool edge}) => _BandPainter(
      at: () => widget.cursor == null
          ? null
          : widget.padding.top +
                _band * extent -
                (_scroll.hasClients ? _scroll.offset : 0),
      extent: extent,
      sides: widget.padding,
      moved: Listenable.merge(<Listenable>[_glide, _scroll]),
      cursor: widget.cursor,
      here: widget.active ? context.here : null,
      edge: edge,
    );
    Widget list(RowMover? mover) => CustomPaint(
      painter: band(edge: false),
      foregroundPainter: band(edge: true),
      child: ListView.builder(
        controller: _scroll,
        shrinkWrap: widget.shrinkWrap,
        padding: widget.padding,
        itemCount: widget.itemCount,
        itemExtent: extent,
        itemBuilder: (context, index) {
          final row = OnCursorBand(
            there: widget.active && index == widget.cursor,
            child: widget.itemBuilder(context, index),
          );
          return mover == null ? row : mover(index, row);
        },
      ),
    );
    final keys = widget.keys;
    return ClipRect(
      child: keys == null
          ? list(null)
          : MovingRows(
              keys: keys,
              extent: extent,
              duration: widget.moving,
              builder: (_, mover) => list(mover),
            ),
    );
  }
}

/// The band behind the row the keys are on.
class _BandPainter extends CustomPainter {
  _BandPainter({
    required this.at,
    required this.extent,
    required this.sides,
    required this.moved,
    required this.cursor,
    required this.here,
    required this.edge,
  }) : super(repaint: moved);

  /// Where its top is just now, or null for no band.
  final double? Function() at;
  final double extent;
  final EdgeInsets sides;
  final Listenable moved;
  final int? cursor;

  /// The colour of where one is, or null while the keys are elsewhere: then
  /// the band only says where they were.
  final Color? here;

  /// Whether this draws its edge, over the rows, or what lies behind them.
  final bool edge;

  @override
  void paint(Canvas canvas, Size size) {
    final top = at();
    if (top == null) return;
    final band = Corners.row.toRRect(
      Rect.fromLTWH(sides.left, top, size.width - sides.horizontal, extent),
    );
    if (here case final here?) {
      (edge ? HereBand.paintEdge : HereBand.paintFill)(canvas, band, here);
    } else if (!edge) {
      canvas.drawRRect(band, Paint()..color = Palette.raised);
    }
  }

  @override
  bool shouldRepaint(_BandPainter old) =>
      old.cursor != cursor ||
      old.here != here ||
      old.extent != extent ||
      old.sides != sides;
}
