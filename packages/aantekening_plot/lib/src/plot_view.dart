/// A plot drawn: its grid and axes, numbered, and its curves — moved and
/// zoomed with the pointer, the fingers or a trackpad.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aantekening_canvas/aantekening_canvas.dart'
    show TouchpadFingers, TrackpadGesture;
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'interest.dart';
import 'plot_graph.dart';
import 'sampler.dart';
import 'space_view.dart';
import 'trace.dart';

/// [window] made as tall, for [size], as its x and y are drawn at the same
/// scale: its middle kept, its width kept.
PlotWindow squareWindow(PlotWindow window, Size size) {
  if (size.width <= 0 || size.height <= 0) return window;
  final middle = (window.yMin + window.yMax) / 2;
  final half = window.width * size.height / size.width / 2;
  return PlotWindow(
    xMin: window.xMin,
    xMax: window.xMax,
    yMin: middle - half,
    yMax: middle + half,
  );
}

/// The colours a plot is drawn in.
@immutable
final class PlotColors {
  const PlotColors({
    required this.paper,
    required this.grid,
    required this.minorGrid,
    required this.axis,
    required this.label,
  });

  /// On white paper, as plots are in the notes.
  static const PlotColors paperColors = PlotColors(
    paper: Color(0xFFFFFFFF),
    grid: Color(0x24000000),
    minorGrid: Color(0x0F000000),
    axis: Color(0xB3000000),
    label: Color(0xA6000000),
  );

  final Color paper;
  final Color grid;
  final Color minorGrid;
  final Color axis;
  final Color label;
}

/// A plot of [data], read as [graph], drawn in its window — made as tall as
/// the view is at the same scale.
///
/// With [interactive] it is moved as the page is: the wheel or two fingers
/// on a touchpad scroll it, Shift and the wheel sideways; Ctrl and the
/// wheel, or a pinch, zoom it about the pointer; it is dragged by the
/// pointer or a finger; a wheel's notch glides, and a flick coasts on. It
/// keeps where it is while it moves, and says so through [onWindow] once it
/// rests, so nothing else is built again at each frame of it.
///
/// [repaint] redraws it without anything built again: a slider dragged.
/// [data] painted onto [canvas] in [size], in the plane or in space, as its
/// view draws it where it was left — read as [graph], if it has been: for a
/// page printed, or a picture.
void paintPlot(
  Canvas canvas,
  Size size,
  PlotData data, {
  PlotGraph? graph,
  PlotColors colors = PlotColors.paperColors,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final read = graph ?? PlotGraph.of(data);
  if (data.inSpace) {
    paintSpace(
      canvas,
      size,
      data,
      read,
      colors: colors,
      textScaler: textScaler,
    );
    return;
  }
  final labels = _Labels();
  _PlotPainter(
    drawn: PlotDrawn(),
    data: data,
    graph: read,
    window: squareWindow(data.window, size),
    sampler: PlotSampler(),
    labels: labels,
    colors: colors,
    textScaler: textScaler,
  ).paint(canvas, size);
  labels.dispose();
}

/// [data] as a picture [size] large, [pixelRatio] pixels to each unit of
/// it.
Future<ui.Image> plotImage(
  PlotData data,
  Size size, {
  double pixelRatio = 2,
  PlotColors colors = PlotColors.paperColors,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(pixelRatio);
  paintPlot(canvas, size, data, colors: colors);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
      (size.width * pixelRatio).ceil(),
      (size.height * pixelRatio).ceil(),
    );
  } finally {
    picture.dispose();
  }
}

/// A plot of [data] that is only looked at, as it stands on a page: drawn
/// where it was left, in the plane or in space, read again only as its
/// formulas change.
class PlotPicture extends StatefulWidget {
  const PlotPicture({
    required this.data,
    this.colors = PlotColors.paperColors,
    super.key,
  });

  final PlotData data;
  final PlotColors colors;

  @override
  State<PlotPicture> createState() => _PlotPictureState();
}

class _PlotPictureState extends State<PlotPicture> {
  PlotGraph? _graph;
  PlotData? _readFrom;

  PlotGraph get _read {
    final data = widget.data;
    final read = _readFrom;
    if (_graph == null ||
        read == null ||
        read.inSpace != data.inSpace ||
        !identical(read.entries, data.entries) &&
            !_sameEntries(read.entries, data.entries)) {
      _graph = PlotGraph.of(data);
    }
    _readFrom = data;
    return _graph!;
  }

  static bool _sameEntries(List<PlotEntry> a, List<PlotEntry> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final graph = _read;
    return widget.data.inSpace
        ? SpaceView(
            data: widget.data,
            graph: graph,
            colors: widget.colors,
            interactive: false,
          )
        : PlotView(
            data: widget.data,
            graph: graph,
            colors: widget.colors,
            interactive: false,
          );
  }
}

/// Moves a [PlotView] from outside it: its zoom buttons.
class PlotViewController {
  _PlotViewState? _view;

  /// Zooms in [factor] times about the middle, gliding; less than 1, out.
  void zoom(double factor) {
    final view = _view;
    if (view == null) return;
    view._glideZoom(factor, view._size.center(Offset.zero));
  }

  /// Shows [window], at once.
  void show(PlotWindow window) => _view?._show(window);

  /// Lets go of the point taken hold of on a curve, if there is one.
  void letGo() => _view?._trace.value = null;
}

class PlotView extends StatefulWidget {
  const PlotView({
    required this.data,
    required this.graph,
    this.onWindow,
    this.interactive = true,
    this.repaint,
    this.colors = PlotColors.paperColors,
    this.trackpadPanScale = 1,
    this.touchpadFingers,
    this.controller,
    this.readoutStyle = const TextStyle(fontSize: 13),
    super.key,
  });

  final PlotViewController? controller;

  /// What coordinates are written in: those of the point taken hold of on
  /// a curve, and of the pointer.
  final TextStyle readoutStyle;

  final PlotData data;
  final PlotGraph graph;
  final ValueChanged<PlotWindow>? onWindow;
  final bool interactive;
  final Listenable? repaint;
  final PlotColors colors;

  /// How far it moves per pixel of pan a touchpad reports, as the page
  /// does.
  final double trackpadPanScale;

  /// What fingers on the touchpad are doing, where the platform says: put
  /// down, they catch it coasting.
  final ValueListenable<TouchpadFingers>? touchpadFingers;

  @override
  State<PlotView> createState() => _PlotViewState();
}

class _PlotViewState extends State<PlotView>
    with SingleTickerProviderStateMixin {
  final PlotSampler _sampler = PlotSampler();
  final _Labels _labels = _Labels();
  late final Ticker _ticker = createTicker(_tick);
  late final PlotTracer _tracer = PlotTracer(_sampler);
  late final PlotInterest _interest = PlotInterest(_sampler);
  final PlotDrawn _drawn = PlotDrawn();

  /// The point taken hold of on a curve, and where the pointer is over the
  /// plot: drawn over it, on their own, so that moving them draws no curve
  /// again.
  final ValueNotifier<PlotTrace?> _trace = ValueNotifier<PlotTrace?>(null);
  final ValueNotifier<Offset?> _hover = ValueNotifier<Offset?>(null);

  /// Whether the press under way took hold of a curve, and where it began.
  bool _tracing = false;
  Offset? _pressedAt;
  bool _overCurve = false;

  /// Where it is, once it has been moved, until the plot is put elsewhere
  /// from outside; and where it last said it was.
  PlotWindow? _own;
  PlotWindow? _told;
  Timer? _telling;
  Size _size = Size.zero;

  /// Where the pointer is over it, which a pinch zooms about.
  Offset? _pointer;

  /// The touchpad gesture under way, and two fingers' or a finger's.
  TrackpadGesture? _trackpad;
  double _lastScale = 1;
  PointerDeviceKind? _dragKind;

  /// What it still has to glide through — screen pixels of pan, and the
  /// logarithm of a zoom about [_zoomFocus] — and how fast it coasts, in
  /// pixels a second.
  Offset _panning = Offset.zero;
  double _zooming = 0;
  Offset _zoomFocus = Offset.zero;
  Offset _velocity = Offset.zero;
  Duration _last = Duration.zero;

  /// How quickly a glide closes on where it is going, and a flick slows:
  /// as the page's.
  static const double _glideTime = 0.035;
  static const double _coast = 0.45;
  static const double _minSpeed = 150;
  static const double _maxSpeed = 9000;

  /// How long it rests before it says where it is.
  static const Duration _rest = Duration(milliseconds: 250);

  PlotWindow get _window => squareWindow(_own ?? widget.data.window, _size);

  @override
  void initState() {
    super.initState();
    widget.touchpadFingers?.addListener(_onFingers);
    widget.controller?._view = this;
    widget.repaint?.addListener(_followTrace);
  }

  /// The point taken hold of, kept on its curve as a slider moves it.
  void _followTrace() {
    final trace = _trace.value;
    if (trace != null) _trace.value = _tracer.again(widget.graph, trace);
  }

  void _show(PlotWindow window) {
    _halt();
    _set(window);
  }

  @override
  void didUpdateWidget(PlotView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._view == this) old.controller!._view = null;
      widget.controller?._view = this;
    }
    if (old.repaint != widget.repaint) {
      old.repaint?.removeListener(_followTrace);
      widget.repaint?.addListener(_followTrace);
    }
    if (old.graph != widget.graph) {
      final trace = _trace.value;
      if (trace != null) _trace.value = _tracer.again(widget.graph, trace);
    }
    if (old.touchpadFingers != widget.touchpadFingers) {
      old.touchpadFingers?.removeListener(_onFingers);
      widget.touchpadFingers?.addListener(_onFingers);
    }
    // Put elsewhere from outside — its whole view again — it goes there.
    final window = widget.data.window;
    if (window != old.data.window && window != _told) {
      _halt();
      _own = null;
    }
  }

  @override
  void dispose() {
    widget.touchpadFingers?.removeListener(_onFingers);
    widget.repaint?.removeListener(_followTrace);
    if (widget.controller?._view == this) widget.controller!._view = null;
    _trace.dispose();
    _hover.dispose();
    _telling?.cancel();
    _ticker.dispose();
    _labels.dispose();
    super.dispose();
  }

  PlotFrame get _frame => PlotFrame(_window, _size.width, _size.height);

  void _set(PlotWindow window) {
    setState(() => _own = window);
    _telling?.cancel();
    _telling = Timer(_rest, () {
      final own = _own;
      if (own == null || !mounted) return;
      _told = own;
      widget.onWindow?.call(own);
    });
  }

  /// Moves what is drawn by [delta] pixels.
  void _panBy(Offset delta) {
    if (delta == Offset.zero || _size.isEmpty) return;
    final frame = _frame;
    _set(
      frame.window.shifted(
        -delta.dx / frame.pixelsPerX,
        delta.dy / frame.pixelsPerY,
      ),
    );
  }

  /// Zooms in [factor] times about [at], in pixels: less than 1, out.
  void _zoomBy(double factor, Offset at) {
    if (factor == 1 || factor <= 0 || _size.isEmpty) return;
    final frame = _frame;
    final next = frame.window.zoomed(
      1 / factor,
      frame.planeX(at.dx),
      frame.planeY(at.dy),
    );
    // Neither so far in that numbers run out, nor so far out.
    if (next.width < 1e-9 || next.width > 1e9) return;
    _set(next);
  }

  // ------------------------------------------------------------ by itself

  void _glide(Offset delta) {
    _panning += delta;
    _run();
  }

  void _glideZoom(double factor, Offset at) {
    _zooming += math.log(factor);
    _zoomFocus = at;
    _run();
  }

  void _fling(Offset velocity) {
    final speed = velocity.distance;
    _velocity = speed < _minSpeed
        ? Offset.zero
        : velocity * (math.min(speed, _maxSpeed) / speed);
    _run();
  }

  void _run() {
    if (_ticker.isActive) return;
    if (_velocity == Offset.zero && _panning == Offset.zero && _zooming == 0) {
      return;
    }
    _last = Duration.zero;
    _ticker.start();
  }

  /// Stops at once, where a glide was going: taken hold of again.
  void _halt() {
    _velocity = Offset.zero;
    if (_ticker.isActive) _ticker.stop();
    _step(1);
  }

  void _step(double share) {
    if (_panning != Offset.zero) {
      var pan = _panning * share;
      if ((_panning - pan).distance < 0.5) pan = _panning;
      _panning -= pan;
      _panBy(pan);
    }
    if (_zooming != 0) {
      var zoom = _zooming * share;
      if ((_zooming - zoom).abs() < 1e-3) zoom = _zooming;
      _zooming -= zoom;
      _zoomBy(math.exp(zoom), _zoomFocus);
    }
  }

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (seconds <= 0) return;
    _step(1 - math.exp(-seconds / _glideTime));
    // The exact distance an exponentially slowing flick covers in this
    // time, so it goes as far at 30 frames a second as at 120.
    final decay = math.exp(-seconds / _coast);
    _panBy(_velocity * (_coast * (1 - decay)));
    _velocity *= decay;
    if (_velocity.distance < 20) _velocity = Offset.zero;
    if (_velocity == Offset.zero && _panning == Offset.zero && _zooming == 0) {
      _ticker.stop();
    }
  }

  void _onFingers() {
    if (widget.touchpadFingers?.value == TouchpadFingers.resting) {
      _velocity = Offset.zero;
    }
  }

  // ---------------------------------------------------------------- input

  static bool get _zoomKey =>
      HardwareKeyboard.instance.isControlPressed ||
      HardwareKeyboard.instance.isMetaPressed;

  void _onSignal(PointerSignalEvent event) {
    switch (event) {
      case PointerScrollEvent():
        GestureBinding.instance.pointerSignalResolver.register(
          event,
          (_) => _onScroll(event),
        );
      case PointerScaleEvent():
        _zoomBy(event.scale, event.localPosition);
      case _:
        break;
    }
  }

  void _onScroll(PointerScrollEvent event) {
    _velocity = Offset.zero;
    if (_zoomKey) {
      _glideZoom(
        TrackpadGesture.scrollZoom(event.scrollDelta.dy),
        event.localPosition,
      );
      return;
    }
    final pan = -(HardwareKeyboard.instance.isShiftPressed
        ? Offset(event.scrollDelta.dy, 0)
        : event.scrollDelta);
    if (pan.distance >= TrackpadGesture.notch) {
      _glide(pan);
    } else {
      _panBy(pan);
    }
  }

  void _onPanZoomStart(PointerPanZoomStartEvent event) {
    _halt();
    // A start while a gesture is under way is the other stream beginning;
    // the scroll's running total is kept.
    _trackpad = TrackpadGesture(lastPan: _trackpad?.lastPan ?? Offset.zero);
  }

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    final gesture = _trackpad;
    if (gesture == null) {
      _trackpad = TrackpadGesture(lastPan: event.pan, lastScale: event.scale);
      return;
    }
    final pan = PointerEvent.transformDeltaViaPositions(
      transform: event.transform,
      untransformedEndPosition: event.position,
      untransformedDelta: gesture.panStep(event.pan, widget.trackpadPanScale),
    );
    final zooming = event.scale != 1 && event.scale != gesture.lastScale;
    final scale = gesture.scaleStep(event.scale, event.pan);
    final focus = _pointer ?? event.localPosition;
    if (_zoomKey) {
      // Ctrl with a two-finger swipe zooms, as Ctrl with the wheel does.
      if (pan.dy == 0) return;
      gesture.zoomed = true;
      _zoomBy(TrackpadGesture.scrollZoom(-pan.dy), focus);
      return;
    }
    if (scale != 1) {
      gesture.zoomed = true;
      _zoomBy(scale, focus);
    }
    if (pan != Offset.zero && !zooming) {
      _panBy(pan);
      gesture.record(event.timeStamp, pan);
    }
  }

  void _onPanZoomEnd(PointerPanZoomEndEvent event) {
    final gesture = _trackpad;
    _trackpad = null;
    if (gesture != null) _fling(gesture.flick(event.timeStamp));
  }

  // ---------------------------------------------------------------- trace

  bool _shown(int item) =>
      item < widget.data.entries.length && !widget.data.entries[item].hidden;

  /// The points of interest of what is drawn.
  List<PlotPoint> _interesting() =>
      _interest.of(widget.graph, widget.data, _window);

  /// The curve picked: the one the point taken hold of is on.
  int? get _selected => _trace.value?.item;

  /// The point of interest within reach of [at] that a press takes: any
  /// crossing of two curves, and the others of the curve picked.
  PlotPoint? _pointAt(Offset at) {
    final frame = _drawn.frame;
    if (frame == null) return null;
    final selected = _selected;
    PlotPoint? best;
    var bestDistance = traceReach;
    for (final point in _interesting()) {
      if (point.kind != PlotPointKind.intersection &&
          !point.items.contains(selected)) {
        continue;
      }
      final distance =
          (Offset(frame.screenX(point.x), frame.screenY(point.y)) - at)
              .distance;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = point;
      }
    }
    return best;
  }

  /// A press: on a curve, it takes hold of the point there.
  void _onDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
      return;
    }
    _pressedAt = event.localPosition;
    _tracing = false;
    if (_pointAt(event.localPosition) case final point?) {
      final selected = _selected;
      final item = point.items.contains(selected)
          ? selected!
          : point.items.first;
      _halt();
      _tracing = true;
      _trace.value = PlotTrace(
        item: item,
        along: point.x,
        x: point.x,
        y: point.y,
      );
      return;
    }
    final frame = _drawn.frame;
    final hit = _drawn.nearest(event.localPosition);
    if (frame == null || hit == null || !_shown(hit.$1)) return;
    final trace = _tracer.at(widget.graph, hit.$1, hit.$2, frame);
    if (trace == null) return;
    _halt();
    _tracing = true;
    _trace.value = trace;
  }

  /// Let go: a click on nothing lets go of the point.
  void _onUp(PointerUpEvent event) {
    final from = _pressedAt;
    if (!_tracing &&
        from != null &&
        (event.localPosition - from).distance < 4) {
      _trace.value = null;
    }
    _pressedAt = null;
    _tracing = false;
  }

  /// The point dragged along its curve.
  void _traceTo(Offset at) {
    final trace = _trace.value;
    final frame = _drawn.frame;
    if (trace == null || frame == null) return;
    final moved = _tracer.moved(widget.graph, trace, at, frame);
    if (moved != null) _trace.value = moved;
  }

  void _onHover(PointerHoverEvent event) {
    _pointer = event.localPosition;
    _hover.value = event.localPosition;
    final over =
        _drawn.nearest(event.localPosition) != null ||
        _pointAt(event.localPosition) != null;
    if (over != _overCurve) setState(() => _overCurve = over);
  }

  @override
  Widget build(BuildContext context) {
    final painted = LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        return CustomPaint(
          size: constraints.biggest,
          isComplex: true,
          painter: _PlotPainter(
            drawn: _drawn,
            data: widget.data,
            graph: widget.graph,
            window: _window,
            sampler: _sampler,
            labels: _labels,
            colors: widget.colors,
            textScaler: MediaQuery.textScalerOf(context),
            repaint: widget.repaint,
          ),
        );
      },
    );
    if (!widget.interactive) return painted;
    final overlaid = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        RepaintBoundary(child: painted),
        RepaintBoundary(
          child: CustomPaint(
            painter: _OverlayPainter(
              interest: _interesting,
              trace: _trace,
              hover: _hover,
              data: widget.data,
              window: _window,
              colors: widget.colors,
              style: widget.readoutStyle,
              textScaler: MediaQuery.textScalerOf(context),
            ),
          ),
        ),
      ],
    );
    return MouseRegion(
      cursor: _overCurve ? SystemMouseCursors.click : SystemMouseCursors.grab,
      onHover: _onHover,
      onExit: (_) {
        _pointer = null;
        _hover.value = null;
      },
      child: Listener(
        onPointerDown: _onDown,
        onPointerUp: _onUp,
        onPointerSignal: _onSignal,
        onPointerPanZoomStart: _onPanZoomStart,
        onPointerPanZoomUpdate: _onPanZoomUpdate,
        onPointerPanZoomEnd: _onPanZoomEnd,
        child: RawGestureDetector(
          gestures: <Type, GestureRecognizerFactory>{
            _DragOrPinch: GestureRecognizerFactoryWithHandlers<_DragOrPinch>(
              _DragOrPinch.new,
              (recognizer) => recognizer
                ..onStart = (details) {
                  _halt();
                  _lastScale = 1;
                  _dragKind = details.kind;
                }
                ..onUpdate = (details) {
                  if (_tracing && details.pointerCount == 1) {
                    _traceTo(details.localFocalPoint);
                    return;
                  }
                  if (details.pointerCount > 1 && details.scale != _lastScale) {
                    _zoomBy(
                      details.scale / _lastScale,
                      details.localFocalPoint,
                    );
                    _lastScale = details.scale;
                  }
                  _panBy(details.focalPointDelta);
                }
                ..onEnd = (details) {
                  if (_tracing) return;
                  // Fingers flick it on; a mouse puts it where it is
                  // let go.
                  if (_dragKind == PointerDeviceKind.touch) {
                    _fling(details.velocity.pixelsPerSecond);
                  }
                },
            ),
          },
          child: overlaid,
        ),
      ),
    );
  }
}

/// Drawn over the plot: the point taken hold of on a curve, ringed in its
/// colour, with its coordinates; and the pointer's, in a corner.
class _OverlayPainter extends CustomPainter {
  _OverlayPainter({
    required this.interest,
    required this.trace,
    required this.hover,
    required this.data,
    required this.window,
    required this.colors,
    required this.style,
    required this.textScaler,
  }) : super(repaint: Listenable.merge(<Listenable>[trace, hover]));

  /// The plot's points of interest.
  final List<PlotPoint> Function() interest;
  final ValueListenable<PlotTrace?> trace;
  final ValueListenable<Offset?> hover;
  final PlotData data;
  final PlotWindow window;
  final PlotColors colors;
  final TextStyle style;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = PlotFrame(window, size.width, size.height);
    String coordinates(double x, double y) =>
        '(${plotCoordinate(x, frame.pixelsPerX)}, '
        '${plotCoordinate(y, frame.pixelsPerY)})';

    // The points of interest of the curve picked, and the coordinates of
    // the one the pointer is on.
    final picked = trace.value?.item;
    final hovered = hover.value;
    PlotPoint? under;
    if (picked != null) {
      for (final point in interest()) {
        if (!point.items.contains(picked)) continue;
        final at = Offset(frame.screenX(point.x), frame.screenY(point.y));
        if (!(Offset.zero & size).contains(at)) continue;
        canvas
          ..drawCircle(at, 6.5, Paint()..color = colors.paper)
          ..drawCircle(at, 4.5, Paint()..color = const Color(0xFF8A8A8A));
        if (hovered != null && (hovered - at).distance < traceReach) {
          under = point;
        }
      }
    }
    if (under != null) {
      final at = Offset(frame.screenX(under.x), frame.screenY(under.y));
      final right = at.dx < size.width - 180;
      final below = at.dy < 48;
      _label(
        canvas,
        coordinates(under.x, under.y),
        at + Offset(right ? 10 : -10, below ? 10 : -10),
        style.copyWith(color: const Color(0xFF555555)),
        below: below,
        right: right,
      );
    }

    if (hover.value case final at?) {
      _label(
        canvas,
        coordinates(frame.planeX(at.dx), frame.planeY(at.dy)),
        Offset(8, size.height - 8),
        style.copyWith(color: colors.label),
        below: false,
        right: true,
      );
    }
    final point = trace.value;
    if (point == null || point.item >= data.entries.length) return;
    final entry = data.entries[point.item];
    if (entry.hidden) return;
    final at = Offset(frame.screenX(point.x), frame.screenY(point.y));
    if (!(Offset.zero & size).inflate(8).contains(at)) return;
    final color = Color(entry.color);
    canvas
      ..drawCircle(at, 7.5, Paint()..color = colors.paper)
      ..drawCircle(at, 5.5, Paint()..color = color);
    // Above and right of the point, unless that is off the plot.
    final right = at.dx < size.width - 180;
    final below = at.dy < 48;
    _label(
      canvas,
      coordinates(point.x, point.y),
      at + Offset(right ? 12 : -12, below ? 12 : -12),
      style.copyWith(
        color: const Color(0xFF111111),
        fontWeight: FontWeight.w600,
      ),
      below: below,
      right: right,
      rim: color,
    );
  }

  /// [text] in a box with a corner at [at]: the box below or above it,
  /// right of it or left.
  void _label(
    Canvas canvas,
    String text,
    Offset at,
    TextStyle style, {
    required bool below,
    required bool right,
    Color? rim,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    const pad = EdgeInsets.symmetric(horizontal: 7, vertical: 4);
    final width = painter.width + pad.horizontal;
    final height = painter.height + pad.vertical;
    final box = Rect.fromLTWH(
      right ? at.dx : at.dx - width,
      below ? at.dy : at.dy - height,
      width,
      height,
    );
    final rounded = RRect.fromRectAndRadius(box, const Radius.circular(5));
    canvas
      ..drawRRect(
        rounded,
        Paint()..color = colors.paper.withValues(alpha: 0.92),
      )
      ..drawRRect(
        rounded,
        Paint()
          ..color = rim ?? colors.grid
          ..style = PaintingStyle.stroke
          ..strokeWidth = rim == null ? 1 : 1.5,
      );
    painter
      ..paint(canvas, box.topLeft + Offset(pad.left, pad.top))
      ..dispose();
  }

  @override
  bool shouldRepaint(_OverlayPainter old) =>
      old.window != window ||
      old.data != data ||
      old.colors != colors ||
      old.style != style ||
      old.trace != trace ||
      old.hover != hover;
}

/// A drag by the pointer or a finger, or a pinch by two fingers: not a
/// touchpad's gestures, which a scale recognizer takes whatever devices it
/// is told it supports, and which the plot follows by itself.
class _DragOrPinch extends ScaleGestureRecognizer {
  _DragOrPinch();

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => false;
}

/// [lines], segments of two points each, joined end to end into the
/// polylines they make: what traces an equation, in pieces a cell long,
/// made into lines again to be dashed along.
List<Float32List> chainSegments(Float32List lines) {
  final count = lines.length ~/ 4;
  // Where each segment ends: a neighbour's crossing on a shared side is
  // worked out from the same two values, so ends meet exactly.
  final ends = <(double, double), List<int>>{};
  (double, double) end(int segment, int which) =>
      (lines[segment * 4 + which * 2], lines[segment * 4 + which * 2 + 1]);
  for (var i = 0; i < count; i++) {
    (ends[end(i, 0)] ??= <int>[]).add(i);
    (ends[end(i, 1)] ??= <int>[]).add(i);
  }
  final used = List<bool>.filled(count, false);
  final chains = <Float32List>[];
  for (var first = 0; first < count; first++) {
    if (used[first]) continue;
    used[first] = true;
    final points = <(double, double)>[end(first, 0), end(first, 1)];
    // On from its last point, then back from its first.
    for (final forward in <bool>[true, false]) {
      while (true) {
        final at = forward ? points.last : points.first;
        int? next;
        for (final candidate in ends[at]!) {
          if (!used[candidate]) {
            next = candidate;
            break;
          }
        }
        if (next == null) break;
        used[next] = true;
        final other = end(next, 0) == at ? end(next, 1) : end(next, 0);
        if (forward) {
          points.add(other);
        } else {
          points.insert(0, other);
        }
      }
    }
    chains.add(
      Float32List.fromList(<double>[
        for (final (x, y) in points) ...<double>[x, y],
      ]),
    );
  }
  return chains;
}

/// [polylines] dashed: segments of two points each, [on] pixels drawn and
/// [off] left out, on along each.
Float32List dashLines(
  List<Float32List> polylines, {
  double on = 8,
  double off = 6,
}) {
  final out = <double>[];
  final period = on + off;
  for (final line in polylines) {
    var phase = 0.0;
    for (var i = 2; i + 1 < line.length; i += 2) {
      final x0 = line[i - 2];
      final y0 = line[i - 1];
      final dx = line[i] - x0;
      final dy = line[i + 1] - y0;
      final length = math.sqrt(dx * dx + dy * dy);
      if (length == 0) continue;
      var along = 0.0;
      while (along < length) {
        final into = phase % period;
        final left = (into < on ? on : period) - into;
        final step = math.min(left, length - along);
        if (into < on) {
          out
            ..add(x0 + dx * along / length)
            ..add(y0 + dy * along / length)
            ..add(x0 + dx * (along + step) / length)
            ..add(y0 + dy * (along + step) / length);
        }
        along += step;
        phase += step;
      }
    }
  }
  return Float32List.fromList(out);
}

/// Numbers drawn along the axes, laid out once and kept while they show.
final class _Labels {
  final Map<String, TextPainter> _kept = <String, TextPainter>{};
  final Set<String> _used = <String>{};
  TextStyle? _style;

  TextPainter of(String text, TextStyle style, TextScaler scaler) {
    if (style != _style) {
      dispose();
      _style = style;
    }
    _used.add(text);
    return _kept[text] ??= (TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout());
  }

  /// Lets go of those not drawn since the last time.
  void sweep() {
    _kept.removeWhere((text, painter) {
      if (_used.contains(text)) return false;
      painter.dispose();
      return true;
    });
    _used.clear();
  }

  void dispose() {
    for (final painter in _kept.values) {
      painter.dispose();
    }
    _kept.clear();
    _used.clear();
  }
}

/// The step between gridlines for [pixelsPerUnit]: 1, 2 or 5 times a power
/// of ten, about [target] pixels apart.
double gridStep(double pixelsPerUnit, {double target = 90}) {
  final raw = target / pixelsPerUnit;
  final power = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  for (final multiple in const <double>[1, 2, 5, 10]) {
    if (multiple * power >= raw) return multiple * power;
  }
  return 10 * power;
}

/// [value] as an axis numbers it: as few digits as [step] needs, and a
/// true minus.
String axisNumber(double value, double step) {
  if (value.abs() < step * 1e-6) return '0';
  final digits = math.max(0, -(math.log(step) / math.ln10).floor());
  final text = value.abs() >= 1e6 || value.abs() < 1e-4
      ? value.toStringAsPrecision(3)
      : value.toStringAsFixed(digits);
  return text.replaceFirst('-', '−');
}

class _PlotPainter extends CustomPainter {
  _PlotPainter({
    required this.drawn,
    required this.data,
    required this.graph,
    required this.window,
    required this.sampler,
    required this.labels,
    required this.colors,
    required this.textScaler,
    super.repaint,
  });

  /// Where what it draws is kept, for a press to find.
  final PlotDrawn drawn;
  final PlotData data;
  final PlotGraph graph;
  final PlotWindow window;
  final PlotSampler sampler;
  final _Labels labels;
  final PlotColors colors;
  final TextScaler textScaler;

  static const double curveWidth = 2.5;

  /// How large a point is drawn.
  static const double pointRadius = 5.5;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = colors.paper);
    final frame = PlotFrame(window, size.width, size.height);
    _grid(canvas, frame);
    drawn
      ..frame = frame
      ..curves.clear();
    for (final item in graph.items) {
      if (!item.draws) continue;
      final entry = data.entries[item.index];
      if (entry.hidden) continue;
      final curve = sampler.sample(graph, item, frame);
      drawn.curves[item.index] = curve;
      _curve(
        canvas,
        curve,
        Color(entry.color),
        dashed:
            (item.inequality?.strict ?? false) || item.kind == PlotKind.eigen,
      );
    }
    canvas.restore();
    labels.sweep();
  }

  void _grid(Canvas canvas, PlotFrame frame) {
    final step = gridStep(frame.pixelsPerX);
    final minor = step / (step.toString().startsWith('2') ? 4 : 5);
    final major = Paint()
      ..color = colors.grid
      ..strokeWidth = 1;
    final faint = Paint()
      ..color = colors.minorGrid
      ..strokeWidth = 1;
    final axis = Paint()
      ..color = colors.axis
      ..strokeWidth = 1.5;

    void lines(double spacing, Paint paint) {
      final lines = <double>[];
      for (
        var x = (window.xMin / spacing).ceil() * spacing;
        x <= window.xMax;
        x += spacing
      ) {
        final sx = frame.screenX(x);
        lines.addAll(<double>[sx, 0, sx, frame.height]);
      }
      for (
        var y = (window.yMin / spacing).ceil() * spacing;
        y <= window.yMax;
        y += spacing
      ) {
        final sy = frame.screenY(y);
        lines.addAll(<double>[0, sy, frame.width, sy]);
      }
      canvas.drawRawPoints(
        ui.PointMode.lines,
        Float32List.fromList(lines),
        paint,
      );
    }

    lines(minor, faint);
    lines(step, major);

    // The axes, where they show; numbers along them, or along the edge
    // nearest them where they do not.
    final ax = frame.screenX(0);
    final ay = frame.screenY(0);
    if (ax >= 0 && ax <= frame.width) {
      canvas.drawLine(Offset(ax, 0), Offset(ax, frame.height), axis);
    }
    if (ay >= 0 && ay <= frame.height) {
      canvas.drawLine(Offset(0, ay), Offset(frame.width, ay), axis);
    }
    final style = TextStyle(
      color: colors.label,
      fontSize: 11,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    const gap = 4.0;
    for (
      var x = (window.xMin / step).ceil() * step;
      x <= window.xMax;
      x += step
    ) {
      if (x.abs() < step * 1e-6) continue;
      final label = labels.of(axisNumber(x, step), style, textScaler);
      final sx = frame.screenX(x) - label.width / 2;
      final sy = (ay + gap).clamp(gap, frame.height - label.height - gap);
      label.paint(canvas, Offset(sx, sy));
    }
    for (
      var y = (window.yMin / step).ceil() * step;
      y <= window.yMax;
      y += step
    ) {
      if (y.abs() < step * 1e-6) continue;
      final label = labels.of(axisNumber(y, step), style, textScaler);
      final sx = (ax - label.width - gap).clamp(
        gap,
        frame.width - label.width - gap,
      );
      final sy = frame.screenY(y) - label.height / 2;
      label.paint(canvas, Offset(sx, sy));
    }
    if (ax >= 0 && ax <= frame.width && ay >= 0 && ay <= frame.height) {
      final zero = labels.of('0', style, textScaler);
      zero.paint(canvas, Offset(ax - zero.width - gap, ay + gap));
    }
  }

  /// How strongly a region an inequality holds in is shaded.
  static const double areaAlpha = 0.22;

  void _curve(
    Canvas canvas,
    SampledCurve curve,
    Color color, {
    bool dashed = false,
  }) {
    if (curve.areas.isNotEmpty) {
      // One path: shaded once where its polygons meet, without seams.
      final path = Path();
      for (final area in curve.areas) {
        if (area.length < 6) continue;
        path.moveTo(area[0], area[1]);
        for (var i = 2; i < area.length; i += 2) {
          path.lineTo(area[i], area[i + 1]);
        }
        path.close();
      }
      canvas.drawPath(
        path,
        Paint()..color = color.withValues(alpha: color.a * areaAlpha),
      );
    }
    if (curve.grid case final grid? when grid.isNotEmpty) {
      canvas.drawRawPoints(
        ui.PointMode.lines,
        grid,
        Paint()
          ..color = color.withValues(alpha: color.a * 0.38)
          ..strokeWidth = 1,
      );
    }
    final stroke = Paint()
      ..color = color
      ..strokeWidth = curveWidth
      ..strokeCap = dashed ? StrokeCap.butt : StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (dashed) {
      final lines = curve.lines;
      final polylines = <Float32List>[
        ...curve.runs,
        if (lines != null) ...chainSegments(lines),
      ];
      canvas.drawRawPoints(ui.PointMode.lines, dashLines(polylines), stroke);
    } else {
      for (final run in curve.runs) {
        canvas.drawRawPoints(ui.PointMode.polygon, run, stroke);
      }
      if (curve.lines case final lines?) {
        canvas.drawRawPoints(ui.PointMode.lines, lines, stroke);
      }
    }
    if (curve.dots case final dots?) {
      final ring = Paint()..color = colors.paper;
      final fill = Paint()..color = color;
      for (var i = 0; i + 1 < dots.length; i += 2) {
        final at = Offset(dots[i], dots[i + 1]);
        canvas
          ..drawCircle(at, pointRadius + 2, ring)
          ..drawCircle(at, pointRadius, fill);
      }
    }
    if (curve.arrows case final arrows?) {
      for (var i = 0; i + 3 < arrows.length; i += 4) {
        drawArrow(
          canvas,
          Offset(arrows[i], arrows[i + 1]),
          Offset(arrows[i + 2], arrows[i + 3]),
          color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PlotPainter old) =>
      old.data != data ||
      old.graph != graph ||
      old.window != window ||
      old.colors != colors ||
      old.textScaler != textScaler;
}

/// An arrow from [from] to [to], its head filled, as wide as [width].
void drawArrow(
  Canvas canvas,
  Offset from,
  Offset to,
  Color color, {
  double width = 2.5,
}) {
  final along = to - from;
  final length = along.distance;
  if (!length.isFinite || length < 0.5) return;
  final unit = along / length;
  final across = Offset(-unit.dy, unit.dx);
  final head = math.min(13.0, length * 0.6);
  final base = to - unit * head;
  canvas
    ..drawLine(
      from,
      base + unit * 1.5,
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    )
    ..drawPath(
      Path()
        ..moveTo(to.dx, to.dy)
        ..lineTo(
          base.dx + across.dx * head * 0.42,
          base.dy + across.dy * head * 0.42,
        )
        ..lineTo(
          base.dx - across.dx * head * 0.42,
          base.dy - across.dy * head * 0.42,
        )
        ..close(),
      Paint()..color = color,
    );
}
