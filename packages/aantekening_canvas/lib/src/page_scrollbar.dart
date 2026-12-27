/// Scrollbars along the page.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'canvas_controller.dart';
import 'canvas_scroll.dart';

/// A scrollbar floating along one side of the page, over it: a slim
/// rounded thumb and no track, which grows fuller under the hand. It is there
/// while the page moves along it, or the pointer is over where it is, and goes
/// a moment later: a page that lies still has nothing over it.
///
/// Its thumb shows how much of the page is in view, and where; dragging the
/// thumb scrolls the page, a press either side of it moves the page on by
/// most of a view, and the wheel over it scrolls as it does over the page.
class PageScrollbar extends StatefulWidget {
  const PageScrollbar({
    required this.controller,
    required this.axis,
    super.key,
  });

  final CanvasController controller;
  final Axis axis;

  /// How thick the bar is: what takes hold of the pointer, not what is
  /// drawn, which is thinner.
  static const double thickness = 12;

  /// How much of a view a press beside the thumb moves the page on by.
  static const double pageStep = 0.9;

  /// How long it stays once the page has come to rest.
  static const Duration stays = Duration(milliseconds: 700);

  @override
  State<PageScrollbar> createState() => _PageScrollbarState();
}

class _PageScrollbarState extends State<PageScrollbar>
    with SingleTickerProviderStateMixin {
  bool _hovering = false;

  /// How much of it is seen: there at once, and faded as it goes.
  late final AnimationController _seen = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  Timer? _going;

  /// The page this last saw, and where it was along the bar: opening a page,
  /// and going to where it was left, is not scrolling it.
  String? _page;
  ({double start, double zoom})? _at;
  bool _opening = false;

  CanvasController get _canvas => widget.controller;

  @override
  void initState() {
    super.initState();
    _canvas.view.addListener(_moved);
    _look();
  }

  @override
  void didUpdateWidget(PageScrollbar old) {
    super.didUpdateWidget(old);
    if (identical(old.controller, widget.controller)) return;
    old.controller.view.removeListener(_moved);
    _canvas.view.addListener(_moved);
    _look();
  }

  @override
  void dispose() {
    _canvas.view.removeListener(_moved);
    _going?.cancel();
    _seen.dispose();
    super.dispose();
  }

  /// Takes in where the page is, and whether that has changed since.
  bool _look() {
    final view = _canvas.viewport;
    final at = (start: _along(view.origin), zoom: view.zoom);
    final moved = at != _at;
    _at = at;
    final page = _canvas.document.id;
    if (page != _page) {
      _page = page;
      _opening = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _opening = false);
    }
    return moved && !_opening;
  }

  void _moved() {
    if (_look()) _show();
  }

  void _show() {
    _seen.value = 1;
    _going?.cancel();
    if (_hovering || _drag != null) return;
    _going = Timer(PageScrollbar.stays, () {
      if (MediaQuery.disableAnimationsOf(context)) {
        _seen.value = 0;
      } else {
        _seen.reverse();
      }
    });
  }

  /// The drag of the thumb under way: where the pointer and the view began,
  /// and how far the page scrolled then, which holds for the whole drag so
  /// the thumb stays under the pointer as the page's extent changes.
  ({double pointer, double start, double extent})? _drag;

  Axis get _axis => widget.axis;

  double _along(Offset offset) =>
      _axis == Axis.vertical ? offset.dy : offset.dx;

  double _length(Size size) =>
      _axis == Axis.vertical ? size.height : size.width;

  void _onPointerDown(PointerDownEvent event) {
    final box = context.findRenderObject()! as RenderBox;
    final span = ScrollSpan.of(widget.controller, _axis);
    final track = _length(box.size);
    final at = _along(event.localPosition);
    final thumb = _ScrollbarPainter.thumbOf(span, track);
    if (at >= thumb.start && at <= thumb.end) {
      setState(
        () => _drag = (pointer: at, start: span.start, extent: span.extent),
      );
      return;
    }
    final step = span.length * PageScrollbar.pageStep;
    widget.controller.scrollTo(
      _axis,
      at < thumb.start ? span.start - step : span.start + step,
    );
  }

  void _onPointerMove(PointerMoveEvent event) {
    final drag = _drag;
    if (drag == null) return;
    final box = context.findRenderObject()! as RenderBox;
    final track = _length(box.size);
    if (track <= 0) return;
    final moved = _along(event.localPosition) - drag.pointer;
    widget.controller.scrollTo(_axis, drag.start + moved * drag.extent / track);
  }

  void _onPointerUp(PointerEvent event) {
    if (_drag == null) return;
    setState(() => _drag = null);
    _show();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final delta = event.scrollDelta;
    // A wheel turns along the bar whichever way it turns.
    final along = _axis == Axis.vertical
        ? delta.dy
        : (delta.dx != 0 ? delta.dx : delta.dy);
    final span = ScrollSpan.of(widget.controller, _axis);
    widget.controller.scrollTo(
      _axis,
      span.start + widget.controller.viewport.toPageDistance(along),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = _hovering || _drag != null;
    final thumb = active ? _ScrollbarPainter.full : _ScrollbarPainter.slim;
    return MouseRegion(
      onEnter: (_) {
        setState(() => _hovering = true);
        _show();
      },
      onExit: (_) {
        setState(() => _hovering = false);
        _show();
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerUp,
        onPointerCancel: _onPointerUp,
        onPointerSignal: _onPointerSignal,
        // The thumb follows the page by repainting, with nothing built
        // or laid out again.
        child: RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: thumb),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 120),
            builder: (context, width, _) => CustomPaint(
              size: _axis == Axis.vertical
                  ? const Size.fromWidth(PageScrollbar.thickness)
                  : const Size.fromHeight(PageScrollbar.thickness),
              painter: _ScrollbarPainter(
                controller: widget.controller,
                axis: _axis,
                colour: active ? _held : _rest,
                width: width,
                seen: _seen,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The thumb at rest, and under the hand: greys let through, seen on the
/// white paper as on the dark desk about sheets of it.
const Color _rest = Color(0x598A8882);
const Color _held = Color(0xB38A8882);

class _ScrollbarPainter extends CustomPainter {
  _ScrollbarPainter({
    required this.controller,
    required this.axis,
    required this.colour,
    required this.width,
    required this.seen,
  }) : super(
         repaint: Listenable.merge(<Listenable>[
           controller.view,
           controller.contents,
           seen,
         ]),
       );

  final CanvasController controller;
  final Axis axis;
  final Color colour;

  /// How thick the thumb is drawn.
  final double width;

  /// How much of it is seen, from 0 to 1.
  final Animation<double> seen;

  /// How thick the thumb is at rest, and under the hand.
  static const double slim = 4;
  static const double full = 8;

  /// The shortest the thumb is drawn, so it can always be taken hold of.
  static const double minThumb = 24;

  /// Where the thumb runs along a track [track] long.
  static ({double start, double end}) thumbOf(ScrollSpan span, double track) {
    final length = math.min(
      track,
      math.max(minThumb, span.lengthFraction * track),
    );
    final start = (span.startFraction * track).clamp(0.0, track - length);
    return (start: start, end: start + length);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (seen.value == 0) return;
    final span = ScrollSpan.of(controller, axis);
    // All of it in view, there is nothing to scroll to, and no thumb.
    if (span.lengthFraction >= 1 && span.start <= 0) return;
    final vertical = axis == Axis.vertical;
    final along = thumbOf(span, vertical ? size.height : size.width);
    // Along the far edge, its ends round.
    const edge = 2.0;
    final across = vertical ? size.width : size.height;
    final from = across - edge - width;
    final rect = vertical
        ? Rect.fromLTRB(from, along.start, from + width, along.end)
        : Rect.fromLTRB(along.start, from, along.end, from + width);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(width / 2)),
      Paint()..color = colour.withValues(alpha: colour.a * seen.value),
    );
  }

  @override
  bool shouldRepaint(_ScrollbarPainter old) =>
      old.controller != controller ||
      old.axis != axis ||
      old.colour != colour ||
      old.width != width;
}
