/// A plot in space drawn: its box, its axes numbered, its surfaces shaded
/// and drawn from the back forward, its curves and its points — turned by
/// dragging it, and zoomed.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aantekening_canvas/aantekening_canvas.dart'
    show TouchpadFingers, TrackpadGesture;
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'plot_graph.dart';
import 'plot_view.dart';
import 'sampler.dart';
import 'space.dart';

/// Moves a [SpaceView] from outside it: its zoom buttons.
class SpaceViewController {
  _SpaceViewState? _view;

  /// Zooms in [factor] times; less than 1, out.
  void zoom(double factor) => _view?._zoomBy(factor);

  /// Shows the box and the view it starts with.
  void reset() => _view?._set(PlotBox.standard, PlotCamera.standard);
}

/// How a plot in space is put on the screen: turned, tilted and scaled
/// about the middle of the view, seen from a few box-widths off, so that
/// what is near is drawn larger than what is far; and how it is lit.
final class SpaceProjection {
  SpaceProjection(PlotCamera camera, Size size)
    : _cosYaw = math.cos(camera.yaw),
      _sinYaw = math.sin(camera.yaw),
      _cosPitch = math.cos(camera.pitch),
      _sinPitch = math.sin(camera.pitch),
      _scale = math.min(size.width, size.height) * 0.33,
      _middle = size.center(Offset.zero);

  /// How far off the viewer is, in half-widths of the box from its middle.
  static const double distance = 4.5;

  final double _cosYaw;
  final double _sinYaw;
  final double _cosPitch;
  final double _sinPitch;
  final double _scale;
  final Offset _middle;

  /// Where (x, y, z), in the box's coordinates, is on the screen.
  Offset screen(double x, double y, double z) {
    final across = x * _cosYaw - y * _sinYaw;
    final into = x * _sinYaw + y * _cosYaw;
    final up = z * _cosPitch + into * _sinPitch;
    final depth = into * _cosPitch - z * _sinPitch;
    final near = _scale * distance / (distance + depth);
    return Offset(_middle.dx + across * near, _middle.dy - up * near);
  }

  /// How far (x, y, z) is from the middle, away from the viewer: the
  /// farther the larger.
  double depth(double x, double y, double z) {
    final into = x * _sinYaw + y * _cosYaw;
    return into * _cosPitch - z * _sinPitch;
  }

  /// The way the viewer looks, in the box's coordinates.
  (double, double, double) get looking =>
      (_sinYaw * _cosPitch, _cosYaw * _cosPitch, -_sinPitch);

  /// How many pixels a step of 1 along [axis] of the box takes, as seen.
  double pixelsAlong(int axis) {
    final a = screen(0, 0, 0);
    final b = switch (axis) {
      0 => screen(1, 0, 0),
      1 => screen(0, 1, 0),
      _ => screen(0, 0, 1),
    };
    return (b - a).distance;
  }

  // The light, as seen — across, up, and into the view — from above and
  // to the left of the viewer, as in a photograph; and halfway between it
  // and the viewer, where a highlight is.
  static const double _lightAcross = -0.45;
  static const double _lightUp = 0.75;
  static const double _lightInto = -0.48;
  static final double _lightLength = math.sqrt(
    _lightAcross * _lightAcross + _lightUp * _lightUp + _lightInto * _lightInto,
  );

  /// [color], at [depth], where its surface faces (nx, ny, nz) in the box's
  /// coordinates: lit from above-left and a little from the viewer, never
  /// quite dark, the side turned away a shade darker, with a highlight, and
  /// a little paler farther off — towards [paper].
  int lit(
    Color color,
    double nx,
    double ny,
    double nz,
    double depth,
    Color paper,
  ) {
    var across = nx * _cosYaw - ny * _sinYaw;
    final into = nx * _sinYaw + ny * _cosYaw;
    var up = nz * _cosPitch + into * _sinPitch;
    var away = into * _cosPitch - nz * _sinPitch;
    // Both sides are seen: the one turned to the viewer is lit.
    final back = away > 0;
    if (back) {
      across = -across;
      up = -up;
      away = -away;
    }
    final lx = _lightAcross / _lightLength;
    final ly = _lightUp / _lightLength;
    final lz = _lightInto / _lightLength;
    final diffuse = math.max(0.0, across * lx + up * ly + away * lz);
    final facing = -away;
    // Halfway between the light and the viewer, who looks into the view.
    var hx = lx;
    var hy = ly;
    var hz = lz - 1;
    final hl = math.sqrt(hx * hx + hy * hy + hz * hz);
    hx /= hl;
    hy /= hl;
    hz /= hl;
    final highlight =
        math.pow(math.max(0.0, across * hx + up * hy + away * hz), 36) * 0.32;
    var light = 0.26 + 0.56 * diffuse + 0.24 * facing;
    if (back) light *= 0.82;
    final fade = ((depth + 1.7) / 3.4).clamp(0.0, 1.0) * 0.2;
    int channel(double c, double p) {
      final shaded = c * light + highlight;
      return ((shaded + (p - shaded) * fade) * 255).round().clamp(0, 255);
    }

    return 0xFF000000 |
        channel(color.r, paper.r) << 16 |
        channel(color.g, paper.g) << 8 |
        channel(color.b, paper.b);
  }
}

/// A plot of [data] in space, read as [graph], in its box as seen from its
/// camera. Dragged, it turns; scrolled or pinched, it zooms; it says where
/// it was left through [onSpace] once it rests.
class SpaceView extends StatefulWidget {
  const SpaceView({
    required this.data,
    required this.graph,
    this.onSpace,
    this.repaint,
    this.colors = PlotColors.paperColors,
    this.trackpadPanScale = 1,
    this.touchpadFingers,
    this.controller,
    this.labelStyle = const TextStyle(fontSize: 12),
    this.interactive = true,
    super.key,
  });

  /// Whether it is turned and zoomed by the pointer and the fingers.
  final bool interactive;

  final PlotData data;
  final PlotGraph graph;
  final void Function(PlotBox box, PlotCamera camera)? onSpace;

  /// Redraws it as a slider is dragged.
  final Listenable? repaint;
  final PlotColors colors;
  final double trackpadPanScale;
  final ValueListenable<TouchpadFingers>? touchpadFingers;
  final SpaceViewController? controller;

  /// What the axes are numbered in.
  final TextStyle labelStyle;

  @override
  State<SpaceView> createState() => _SpaceViewState();
}

class _SpaceViewState extends State<SpaceView> {
  late final SpaceSampler _sampler = SpaceSampler(PlotSampler());

  /// Where it is, once moved, until it is put elsewhere from outside; and
  /// where it last said it was.
  PlotBox? _box;
  PlotCamera? _camera;
  (PlotBox, PlotCamera)? _told;
  Timer? _telling;

  TrackpadGesture? _trackpad;
  double _lastScale = 1;

  /// What each formula draws, kept while the formulas, the sliders and the
  /// box are as they were: turning the plot works nothing out again.
  final Map<int, SpaceShape> _shapes = <int, SpaceShape>{};
  PlotGraph? _shapedGraph;
  PlotBox? _shapedBox;
  List<double> _shapedSliders = const <double>[];

  PlotBox get box => _box ?? widget.data.box;
  PlotCamera get camera => _camera ?? widget.data.camera;

  @override
  void initState() {
    super.initState();
    widget.controller?._view = this;
  }

  @override
  void didUpdateWidget(SpaceView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._view == this) old.controller!._view = null;
      widget.controller?._view = this;
    }
    final data = widget.data;
    if ((data.box != old.data.box || data.camera != old.data.camera) &&
        (data.box, data.camera) != _told) {
      _box = null;
      _camera = null;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._view == this) widget.controller!._view = null;
    _telling?.cancel();
    super.dispose();
  }

  void _set(PlotBox box, PlotCamera camera) {
    setState(() {
      _box = box;
      _camera = camera;
    });
    _telling?.cancel();
    _telling = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _told = (this.box, this.camera);
      widget.onSpace?.call(this.box, this.camera);
    });
  }

  /// Turned by [delta] pixels of dragging.
  /// Turned as a hand turns what it holds: what faces the viewer goes the
  /// way the pointer, or the fingers, go.
  void _turn(Offset delta) {
    const perPixel = 0.008;
    final turned = PlotCamera(
      yaw: camera.yaw + delta.dx * perPixel,
      pitch: (camera.pitch + delta.dy * perPixel).clamp(
        -math.pi / 2,
        math.pi / 2,
      ),
    );
    _set(box, turned);
  }

  /// Zoomed in [factor] times: the box made smaller about its middle.
  void _zoomBy(double factor) {
    if (factor <= 0 || factor == 1) return;
    final next = box.zoomed(1 / factor);
    if (next.width < 1e-9 || next.width > 1e9) return;
    _set(next, camera);
  }

  Map<int, SpaceShape> _shapesNow() {
    final graph = widget.graph;
    final sliders = graph.sliderValues;
    var same =
        identical(graph, _shapedGraph) &&
        box == _shapedBox &&
        sliders.length == _shapedSliders.length;
    for (var i = 0; same && i < sliders.length; i++) {
      same = sliders[i] == _shapedSliders[i];
    }
    if (!same) {
      _shapes.clear();
      _shapedGraph = graph;
      _shapedBox = box;
      _shapedSliders = List<double>.of(sliders);
      for (final item in graph.items) {
        if (!item.draws) continue;
        _shapes[item.index] = _sampler.shape(graph, item, box);
      }
    }
    return _shapes;
  }

  void _onSignal(PointerSignalEvent event) {
    switch (event) {
      case PointerScrollEvent():
        GestureBinding.instance.pointerSignalResolver.register(event, (_) {
          _zoomBy(TrackpadGesture.scrollZoom(event.scrollDelta.dy));
        });
      case PointerScaleEvent():
        _zoomBy(event.scale);
      case _:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final painted = CustomPaint(
      isComplex: true,
      willChange: true,
      size: Size.infinite,
      painter: _SpacePainter(
        shapes: _shapesNow,
        data: widget.data,
        graph: widget.graph,
        box: box,
        camera: camera,
        colors: widget.colors,
        labelStyle: widget.labelStyle,
        textScaler: MediaQuery.textScalerOf(context),
        repaint: widget.repaint,
      ),
    );
    if (!widget.interactive) return painted;
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Listener(
        onPointerSignal: _onSignal,
        onPointerPanZoomStart: (_) => _trackpad = TrackpadGesture(),
        onPointerPanZoomUpdate: (event) {
          final gesture = _trackpad ??= TrackpadGesture(
            lastPan: event.pan,
            lastScale: event.scale,
          );
          final pan = gesture.panStep(event.pan, widget.trackpadPanScale);
          final scale = gesture.scaleStep(event.scale, event.pan);
          // Two fingers turn it, as a drag does; a pinch zooms.
          if (scale != 1) _zoomBy(scale);
          if (pan != Offset.zero) _turn(pan);
        },
        onPointerPanZoomEnd: (_) => _trackpad = null,
        child: RawGestureDetector(
          gestures: <Type, GestureRecognizerFactory>{
            _TurnOrPinch: GestureRecognizerFactoryWithHandlers<_TurnOrPinch>(
              _TurnOrPinch.new,
              (recognizer) => recognizer
                ..onStart = (_) {
                  _lastScale = 1;
                }
                ..onUpdate = (details) {
                  if (details.pointerCount > 1) {
                    if (details.scale != _lastScale) {
                      _zoomBy(details.scale / _lastScale);
                      _lastScale = details.scale;
                    }
                    return;
                  }
                  _turn(details.focalPointDelta);
                },
            ),
          },
          child: painted,
        ),
      ),
    );
  }
}

/// [data], read as [graph], in space, painted onto [canvas] in [size] as
/// its view draws it, seen as it was left: for a page printed, or a picture.
void paintSpace(
  Canvas canvas,
  Size size,
  PlotData data,
  PlotGraph graph, {
  PlotColors colors = PlotColors.paperColors,
  TextScaler textScaler = TextScaler.noScaling,
  TextStyle labelStyle = const TextStyle(fontSize: 12),
}) {
  final sampler = SpaceSampler(PlotSampler());
  final shapes = <int, SpaceShape>{
    for (final item in graph.items)
      if (item.draws) item.index: sampler.shape(graph, item, data.box),
  };
  _SpacePainter(
    shapes: () => shapes,
    data: data,
    graph: graph,
    box: data.box,
    camera: data.camera,
    colors: colors,
    labelStyle: labelStyle,
    textScaler: textScaler,
  ).paint(canvas, size);
}

/// A drag or a pinch, not a touchpad's gestures, which the view follows by
/// itself.
class _TurnOrPinch extends ScaleGestureRecognizer {
  _TurnOrPinch();

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => false;
}

class _SpacePainter extends CustomPainter {
  _SpacePainter({
    required this.shapes,
    required this.data,
    required this.graph,
    required this.box,
    required this.camera,
    required this.colors,
    required this.labelStyle,
    required this.textScaler,
    super.repaint,
  });

  final Map<int, SpaceShape> Function() shapes;
  final PlotData data;
  final PlotGraph graph;
  final PlotBox box;
  final PlotCamera camera;
  final PlotColors colors;
  final TextStyle labelStyle;
  final TextScaler textScaler;

  /// How many steps of depth the triangles are sorted into.
  static const int _depths = 4096;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = colors.paper);
    final view = SpaceProjection(camera, size);
    _box(canvas, view);
    _axes(canvas, view);
    final drawn = shapes();
    _surfaces(canvas, view, drawn);
    _curves(canvas, view, drawn);
    _labels(canvas, view);
    canvas.restore();
  }

  Color _colorOf(int item) => Color(data.entries[item].color);

  bool _shown(int item) =>
      item < data.entries.length && !data.entries[item].hidden;

  /// The box's twelve edges, faint.
  void _box(Canvas canvas, SpaceProjection view) {
    final paint = Paint()
      ..color = colors.grid
      ..strokeWidth = 1;
    for (final (a, b) in _edges) {
      canvas.drawLine(
        view.screen(a.$1, a.$2, a.$3),
        view.screen(b.$1, b.$2, b.$3),
        paint,
      );
    }
  }

  static const List<((double, double, double), (double, double, double))>
  _edges = <((double, double, double), (double, double, double))>[
    ((-1, -1, -1), (1, -1, -1)),
    ((-1, 1, -1), (1, 1, -1)),
    ((-1, -1, 1), (1, -1, 1)),
    ((-1, 1, 1), (1, 1, 1)),
    ((-1, -1, -1), (-1, 1, -1)),
    ((1, -1, -1), (1, 1, -1)),
    ((-1, -1, 1), (-1, 1, 1)),
    ((1, -1, 1), (1, 1, 1)),
    ((-1, -1, -1), (-1, -1, 1)),
    ((1, -1, -1), (1, -1, 1)),
    ((-1, 1, -1), (-1, 1, 1)),
    ((1, 1, -1), (1, 1, 1)),
  ];

  /// Where 0 is along each axis, within the box.
  (double, double, double) get _origin {
    final (x, y, z) = SpaceSampler.inBox(box, 0, 0, 0);
    return (x.clamp(-1.0, 1.0), y.clamp(-1.0, 1.0), z.clamp(-1.0, 1.0));
  }

  /// The axes, through 0, with their numbers.
  void _axes(Canvas canvas, SpaceProjection view) {
    final (ox, oy, oz) = _origin;
    final line = Paint()
      ..color = colors.axis
      ..strokeWidth = 1.3;
    final tick = Paint()
      ..color = colors.axis
      ..strokeWidth = 1;
    final style = labelStyle.copyWith(color: colors.label);
    final ranges = <(double, double)>[
      (box.xMin, box.xMax),
      (box.yMin, box.yMax),
      (box.zMin, box.zMax),
    ];
    for (var axis = 0; axis < 3; axis++) {
      (double, double, double) at(double t) => switch (axis) {
        0 => (t, oy, oz),
        1 => (ox, t, oz),
        _ => (ox, oy, t),
      };
      final from = at(-1);
      final to = at(1);
      canvas.drawLine(
        view.screen(from.$1, from.$2, from.$3),
        view.screen(to.$1, to.$2, to.$3),
        line,
      );
      final (low, high) = ranges[axis];
      final span = high - low;
      // Pixels a unit of the axis takes, as seen.
      final perUnit = view.pixelsAlong(axis) * 2 / span;
      if (perUnit < 1e-6) continue;
      final step = gridStep(perUnit, target: 70);
      final first = (low / step).ceil();
      final last = (high / step).floor();
      if (last - first > 40) continue;
      for (var k = first; k <= last; k++) {
        final value = k * step;
        if (value.abs() < step * 1e-6) continue;
        final t = 2 * (value - low) / span - 1;
        final p = at(t);
        final point = view.screen(p.$1, p.$2, p.$3);
        canvas.drawCircle(point, 1.6, tick);
        _text(
          canvas,
          axisNumber(value, step),
          point + const Offset(4, 2),
          style,
        );
      }
    }
  }

  /// The axes' names, past their ends.
  void _labels(Canvas canvas, SpaceProjection view) {
    final (ox, oy, oz) = _origin;
    final style = labelStyle.copyWith(
      color: colors.axis,
      fontSize: (labelStyle.fontSize ?? 12) + 3,
      fontStyle: FontStyle.italic,
      fontWeight: FontWeight.w600,
    );
    for (final (name, p) in <(String, (double, double, double))>[
      ('x', (1.12, oy, oz)),
      ('y', (ox, 1.12, oz)),
      ('z', (ox, oy, 1.12)),
    ]) {
      _text(canvas, name, view.screen(p.$1, p.$2, p.$3), style, centred: true);
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset at,
    TextStyle style, {
    bool centred = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    painter.paint(
      canvas,
      centred ? at - Offset(painter.width / 2, painter.height / 2) : at,
    );
    painter.dispose();
  }

  /// Every surface's triangles together, drawn from the farthest to the
  /// nearest, each corner lit by how squarely it faces the viewer.
  void _surfaces(
    Canvas canvas,
    SpaceProjection view,
    Map<int, SpaceShape> drawn,
  ) {
    var total = 0;
    final surfaces = <(int, SpaceSurface)>[];
    for (final MapEntry(key: item, value: shape) in drawn.entries) {
      final surface = shape.surface;
      if (surface == null || !_shown(item)) continue;
      surfaces.add((item, surface));
      // Each segment of its lines is two triangles of its own.
      total += surface.triangles + surface.segments * 2;
    }
    if (total == 0) return;
    final positions = Float32List(total * 6);
    final colors = Int32List(total * 3);
    final depths = Float64List(total);
    final paper = this.colors.paper;
    var t = 0;
    for (final (item, surface) in surfaces) {
      final color = _colorOf(item);
      final corners = surface.corners;
      final normals = surface.normals;
      for (var i = 0; i < surface.triangles; i++, t++) {
        var depth = 0.0;
        for (var c = 0; c < 3; c++) {
          final o = i * 9 + c * 3;
          final x = corners[o];
          final y = corners[o + 1];
          final z = corners[o + 2];
          final at = view.screen(x, y, z);
          positions[t * 6 + c * 2] = at.dx;
          positions[t * 6 + c * 2 + 1] = at.dy;
          final d = view.depth(x, y, z);
          depth += d;
          colors[t * 3 + c] = view.lit(
            color,
            normals[o],
            normals[o + 1],
            normals[o + 2],
            d,
            paper,
          );
        }
        depths[t] = depth / 3;
      }
      // Its lines, thin strips sorted with its triangles, a little nearer
      // than the surface they lie on.
      final lines = surface.lines;
      final ink = Color.lerp(color, const Color(0xFF000000), 0.55)!;
      for (var i = 0; i < surface.segments; i++) {
        final o = i * 6;
        final a = view.screen(lines[o], lines[o + 1], lines[o + 2]);
        final b = view.screen(lines[o + 3], lines[o + 4], lines[o + 5]);
        final along = b - a;
        final length = along.distance;
        final depth =
            (view.depth(lines[o], lines[o + 1], lines[o + 2]) +
                    view.depth(lines[o + 3], lines[o + 4], lines[o + 5])) /
                2 -
            0.02;
        final side = length == 0
            ? Offset.zero
            : Offset(-along.dy, along.dx) * (_lineWidth / 2 / length);
        final shade = view.lit(ink, 0, 0, 0, depth, paper) | 0xFF000000;
        final strip = <Offset>[
          a - side,
          a + side,
          b + side,
          a - side,
          b + side,
          b - side,
        ];
        for (var half = 0; half < 2; half++, t++) {
          for (var c = 0; c < 3; c++) {
            final p = strip[half * 3 + c];
            positions[t * 6 + c * 2] = p.dx;
            positions[t * 6 + c * 2 + 1] = p.dy;
            colors[t * 3 + c] = shade;
          }
          depths[t] = depth;
        }
      }
    }
    // Farthest first, by counting sort over steps of depth.
    final counts = Int32List(_depths + 1);
    final bucket = Int32List(total);
    const reach = 1.8; // √3 and a little more: the box's half-diagonal.
    for (var i = 0; i < total; i++) {
      final step = ((reach - depths[i]) / (2 * reach) * _depths)
          .clamp(0, _depths - 1)
          .toInt();
      bucket[i] = step;
      counts[step + 1]++;
    }
    for (var b = 0; b < _depths; b++) {
      counts[b + 1] += counts[b];
    }
    final order = Int32List(total);
    for (var i = 0; i < total; i++) {
      order[counts[bucket[i]]++] = i;
    }
    final sortedPositions = Float32List(total * 6);
    final sortedColors = Int32List(total * 3);
    for (var k = 0; k < total; k++) {
      final i = order[k];
      sortedPositions.setRange(k * 6, k * 6 + 6, positions, i * 6);
      sortedColors.setRange(k * 3, k * 3 + 3, colors, i * 3);
    }
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      sortedPositions,
      colors: sortedColors,
    );
    canvas.drawVertices(vertices, BlendMode.dst, Paint());
    vertices.dispose();
  }

  /// How wide the lines on a surface are drawn.
  static const double _lineWidth = 1.1;

  /// Curves and points, over the surfaces.
  void _curves(
    Canvas canvas,
    SpaceProjection view,
    Map<int, SpaceShape> drawn,
  ) {
    for (final MapEntry(key: item, value: shape) in drawn.entries) {
      if (!_shown(item)) continue;
      final color = _colorOf(item);
      final stroke = Paint()
        ..color = color
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      for (final run in shape.runs) {
        final points = Float32List(run.length ~/ 3 * 2);
        for (var i = 0; i < run.length ~/ 3; i++) {
          final at = view.screen(run[i * 3], run[i * 3 + 1], run[i * 3 + 2]);
          points[i * 2] = at.dx;
          points[i * 2 + 1] = at.dy;
        }
        canvas.drawRawPoints(ui.PointMode.polygon, points, stroke);
      }
      if (shape.arrows case final arrows?) {
        for (var i = 0; i + 5 < arrows.length; i += 6) {
          final from = view.screen(arrows[i], arrows[i + 1], arrows[i + 2]);
          final to = view.screen(arrows[i + 3], arrows[i + 4], arrows[i + 5]);
          drawArrow(canvas, from, to, color);
        }
      }
      if (shape.dots case final dots?) {
        final ring = Paint()..color = colors.paper;
        final fill = Paint()..color = color;
        for (var i = 0; i + 2 < dots.length; i += 3) {
          final at = view.screen(dots[i], dots[i + 1], dots[i + 2]);
          canvas
            ..drawCircle(at, 7.5, ring)
            ..drawCircle(at, 5.5, fill);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_SpacePainter old) =>
      old.data != data ||
      old.graph != graph ||
      old.box != box ||
      old.camera != camera ||
      old.colors != colors ||
      old.labelStyle != labelStyle ||
      old.textScaler != textScaler;
}
