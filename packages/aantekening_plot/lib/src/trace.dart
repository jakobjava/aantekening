/// A point taken hold of on a curve and moved along it, as its
/// coordinates are read off: where a press lands on a curve, and where on
/// the curve the pointer is as it moves.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'plot_graph.dart';
import 'sampler.dart';

/// A point on a curve: which formula's, where along it — x for a curve of
/// x, y for one of y, t or θ for one that goes round — and where it is.
final class PlotTrace {
  const PlotTrace({
    required this.item,
    required this.along,
    required this.x,
    required this.y,
  });

  /// The formula's place among the plot's.
  final int item;

  /// Where along the curve it is, as the curve is worked out.
  final double along;
  final double x;
  final double y;
}

/// How far from a curve, in pixels, a press takes hold of it.
const double traceReach = 12;

/// The curves as last drawn, to find what a press lands on.
final class PlotDrawn {
  PlotFrame? frame;
  final Map<int, SampledCurve> curves = <int, SampledCurve>{};

  /// The formula drawn nearest [at], within [traceReach], and the nearest
  /// point of it there.
  (int, Offset)? nearest(Offset at) {
    (int, Offset)? best;
    var bestDistance = traceReach;
    void consider(int item, Offset point) {
      final distance = (point - at).distance;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = (item, point);
      }
    }

    // The last drawn lies on top.
    for (final MapEntry(key: item, value: curve)
        in curves.entries.toList().reversed) {
      for (final run in curve.runs) {
        for (var i = 2; i + 1 < run.length; i += 2) {
          consider(item, _closest(at, run, i - 2, i));
        }
      }
      if (curve.lines case final lines?) {
        for (var i = 0; i + 3 < lines.length; i += 4) {
          consider(item, _closest(at, lines, i, i + 2));
        }
      }
      if (curve.dots case final dots?) {
        for (var i = 0; i + 1 < dots.length; i += 2) {
          consider(item, Offset(dots[i], dots[i + 1]));
        }
      }
    }
    return best;
  }

  /// The point of the segment from [a] to [b] in [points] nearest [at].
  static Offset _closest(Offset at, Float32List points, int a, int b) {
    final ax = points[a];
    final ay = points[a + 1];
    final dx = points[b] - ax;
    final dy = points[b + 1] - ay;
    final length = dx * dx + dy * dy;
    var t = length == 0
        ? 0.0
        : ((at.dx - ax) * dx + (at.dy - ay) * dy) / length;
    t = t.clamp(0.0, 1.0);
    return Offset(ax + dx * t, ay + dy * t);
  }
}

/// Finds and moves points on the curves of a plot.
final class PlotTracer {
  PlotTracer(this.sampler);

  final PlotSampler sampler;

  /// How many points of a curve that goes round are tried, to find the
  /// one nearest the pointer.
  static const int _tries = 2048;

  /// A point on formula [item] of [graph] where [at] lies on it, in
  /// [frame]; or null, if there is none near.
  PlotTrace? at(PlotGraph graph, int item, Offset at, PlotFrame frame) =>
      _find(graph, graph.items[item], at, frame, null);

  /// [trace] moved to where on its curve the pointer, at [at], is: along x
  /// for a curve of x, along its own way for one that goes round — near
  /// where it was, so it does not leap to another part.
  PlotTrace? moved(
    PlotGraph graph,
    PlotTrace trace,
    Offset at,
    PlotFrame frame,
  ) {
    if (trace.item >= graph.items.length) return null;
    return _find(graph, graph.items[trace.item], at, frame, trace);
  }

  /// [trace] where its curve is now — after a slider moved it, say — if
  /// it is still there.
  PlotTrace? again(PlotGraph graph, PlotTrace trace) {
    if (trace.item >= graph.items.length) return null;
    final item = graph.items[trace.item];
    switch (_way(item)) {
      case PlotKind.graphOfX:
        final y = _one(graph, item, PlotSlots.x, trace.along);
        return y.isFinite ? _trace(item, trace.along, trace.along, y) : null;
      case PlotKind.graphOfY:
        final x = _one(graph, item, PlotSlots.y, trace.along);
        return x.isFinite ? _trace(item, trace.along, x, trace.along) : null;
      case PlotKind.polar || PlotKind.parametric:
        final (x, y) = _round(
          graph,
          item,
          Float64List.fromList(<double>[trace.along]),
        );
        return x[0].isFinite && y[0].isFinite
            ? _trace(item, trace.along, x[0], y[0])
            : null;
      default:
        return trace;
    }
  }

  /// What a formula is traced along: an inequality, along its edge.
  static PlotKind _way(PlotItem item) =>
      item.kind == PlotKind.inequality ? item.inequality!.along : item.kind;

  static PlotTrace _trace(PlotItem item, double along, double x, double y) =>
      PlotTrace(item: item.index, along: along, x: x, y: y);

  PlotTrace? _find(
    PlotGraph graph,
    PlotItem item,
    Offset at,
    PlotFrame frame,
    PlotTrace? from,
  ) {
    switch (_way(item)) {
      case PlotKind.graphOfX:
        final x = frame.planeX(at.dx);
        final y = _one(graph, item, PlotSlots.x, x);
        return y.isFinite ? _trace(item, x, x, y) : null;
      case PlotKind.graphOfY:
        final y = frame.planeY(at.dy);
        final x = _one(graph, item, PlotSlots.y, y);
        return x.isFinite ? _trace(item, y, x, y) : null;
      case PlotKind.polar || PlotKind.parametric:
        return _nearestAlong(graph, item, at, frame, from?.along);
      case PlotKind.implicit:
        final found = _onto(
          graph,
          item,
          frame.planeX(at.dx),
          frame.planeY(at.dy),
          frame,
        );
        if (found == null) return null;
        return _trace(item, 0, found.$1, found.$2);
      case PlotKind.points:
        // The point pressed on.
        PlotTrace? best;
        var bestDistance = double.infinity;
        final values = graph.values;
        for (final (px, py) in item.points) {
          final x = px.evaluate(values);
          final y = py.evaluate(values);
          if (!x.isFinite || !y.isFinite) continue;
          final distance =
              (Offset(frame.screenX(x), frame.screenY(y)) - at).distance;
          if (distance < bestDistance) {
            bestDistance = distance;
            best = _trace(item, 0, x, y);
          }
        }
        return from ?? best;
      default:
        return null;
    }
  }

  /// [item]'s program at one value of the variable in [slot].
  double _one(PlotGraph graph, PlotItem item, int slot, double value) =>
      sampler.evaluate(graph, item.program!, 1, <int, Float64List>{
        slot: Float64List.fromList(<double>[value]),
      })[0];

  /// The points of a curve that goes round at each of [along].
  (Float64List, Float64List) _round(
    PlotGraph graph,
    PlotItem item,
    Float64List along,
  ) {
    final n = along.length;
    if (_way(item) == PlotKind.polar) {
      final r = sampler.evaluate(graph, item.program!, n, <int, Float64List>{
        PlotSlots.theta: along,
      });
      final xs = Float64List(n);
      final ys = Float64List(n);
      for (var i = 0; i < n; i++) {
        xs[i] = r[i] * math.cos(along[i]);
        ys[i] = r[i] * math.sin(along[i]);
      }
      return (xs, ys);
    }
    final variables = <int, Float64List>{PlotSlots.t: along};
    return (
      sampler.evaluate(graph, item.program!, n, variables),
      sampler.evaluate(graph, item.second!, n, variables),
    );
  }

  /// The point of a curve that goes round nearest [at]: over all of it, or
  /// near [from] while it is moved.
  PlotTrace? _nearestAlong(
    PlotGraph graph,
    PlotItem item,
    Offset at,
    PlotFrame frame,
    double? from,
  ) {
    final lowest = from == null ? 0.0 : from - 0.3;
    final highest = from == null ? 2 * math.pi : from + 0.3;
    final along = Float64List(_tries);
    for (var i = 0; i < _tries; i++) {
      along[i] = lowest + (highest - lowest) * i / (_tries - 1);
    }
    final (xs, ys) = _round(graph, item, along);
    var best = -1;
    var bestDistance = double.infinity;
    for (var i = 0; i < _tries; i++) {
      if (!xs[i].isFinite || !ys[i].isFinite) continue;
      final dx = frame.screenX(xs[i]) - at.dx;
      final dy = frame.screenY(ys[i]) - at.dy;
      final distance = dx * dx + dy * dy;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = i;
      }
    }
    if (best < 0) return null;
    return _trace(item, along[best], xs[best], ys[best]);
  }

  /// The point of an equation's curve nearest (x, y), by Newton's method
  /// along the slope of the difference of its sides; null if it is not
  /// near.
  (double, double)? _onto(
    PlotGraph graph,
    PlotItem item,
    double x,
    double y,
    PlotFrame frame,
  ) {
    final startX = x;
    final startY = y;
    final h = frame.window.width * 1e-7;
    for (var step = 0; step < 16; step++) {
      // The difference there and a little either way along x and y.
      final values = sampler.evaluate(
        graph,
        item.program!,
        5,
        <int, Float64List>{
          PlotSlots.x: Float64List.fromList(<double>[x, x + h, x - h, x, x]),
          PlotSlots.y: Float64List.fromList(<double>[y, y, y, y + h, y - h]),
        },
      );
      final f = values[0];
      if (!f.isFinite) return null;
      final gx = (values[1] - values[2]) / (2 * h);
      final gy = (values[3] - values[4]) / (2 * h);
      final slope = gx * gx + gy * gy;
      if (!slope.isFinite || slope == 0) return null;
      final dx = f * gx / slope;
      final dy = f * gy / slope;
      x -= dx;
      y -= dy;
      if (dx.abs() < h && dy.abs() < h) break;
    }
    final moved = Offset(
      (x - startX) * frame.pixelsPerX,
      (y - startY) * frame.pixelsPerY,
    ).distance;
    return moved <= traceReach * 3 && x.isFinite && y.isFinite ? (x, y) : null;
  }
}

/// [value] to as many decimals as a pixel at [pixelsPerUnit] tells apart,
/// and one more.
String plotCoordinate(double value, double pixelsPerUnit) {
  final decimals =
      (math.log(pixelsPerUnit) / math.ln10).ceil().clamp(0, 12) + 1;
  var text = value.toStringAsFixed(decimals);
  if (text.contains('.')) {
    text = text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
  if (text == '-0') text = '0';
  return text.replaceAll('-', '−');
}
