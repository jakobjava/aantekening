/// The points of a plot worth knowing: where curves of x cross each other
/// and the x axis, where they turn, and where they meet the y axis — each
/// found on the plot's grid of samples, then worked out to the last digit.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';

import 'plot_graph.dart';
import 'sampler.dart';

/// What a point of interest is.
enum PlotPointKind {
  /// Where two curves cross.
  intersection,

  /// Where a curve crosses the x axis.
  zero,

  /// Where a curve turns: a maximum or a minimum.
  extremum,

  /// Where a curve crosses the y axis.
  intercept,
}

/// A point of interest, and the formulas whose curves it is on.
final class PlotPoint {
  const PlotPoint(this.kind, this.x, this.y, this.items);

  final PlotPointKind kind;
  final double x;
  final double y;
  final List<int> items;
}

/// Finds the points of interest of a plot, keeping them while the plot,
/// what it shows and its sliders are as they were.
final class PlotInterest {
  PlotInterest(this.sampler);

  final PlotSampler sampler;

  /// How many samples across the plot sign changes are looked for in.
  static const int samples = 801;

  /// The most points found, however wild the curves.
  static const int most = 400;

  List<PlotPoint> _found = const <PlotPoint>[];
  PlotGraph? _graph;
  PlotData? _data;
  PlotWindow? _window;
  List<double> _sliders = const <double>[];

  /// The points of interest of [graph] drawn as [data] says, in [window].
  List<PlotPoint> of(PlotGraph graph, PlotData data, PlotWindow window) {
    if (identical(graph, _graph) &&
        identical(data, _data) &&
        window == _window &&
        _same(graph.sliderValues, _sliders)) {
      return _found;
    }
    _graph = graph;
    _data = data;
    _window = window;
    _sliders = List<double>.of(graph.sliderValues);
    return _found = _find(graph, data, window);
  }

  static bool _same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Whether [item] is a curve of x, drawn.
  static bool _isCurveOfX(PlotItem item, PlotData data) {
    if (item.program == null || item.index >= data.entries.length) {
      return false;
    }
    if (data.entries[item.index].hidden) return false;
    return item.kind == PlotKind.graphOfX ||
        (item.kind == PlotKind.inequality &&
            item.inequality!.along == PlotKind.graphOfX);
  }

  List<PlotPoint> _find(PlotGraph graph, PlotData data, PlotWindow window) {
    final curves = <PlotItem>[
      for (final item in graph.items)
        if (_isCurveOfX(item, data)) item,
    ];
    if (curves.isEmpty) return const <PlotPoint>[];
    final xs = Float64List(samples);
    for (var k = 0; k < samples; k++) {
      xs[k] = window.xMin + window.width * k / (samples - 1);
    }
    final values = <Float64List>[
      for (final curve in curves)
        sampler.evaluate(graph, curve.program!, samples, <int, Float64List>{
          PlotSlots.x: xs,
        }),
    ];
    // What is less than half a pixel off is on the curve.
    final close = window.height / 2000;
    final found = <PlotPoint>[];
    double at(PlotItem item, double x) =>
        sampler.evaluate(graph, item.program!, 1, <int, Float64List>{
          PlotSlots.x: Float64List.fromList(<double>[x]),
        })[0];

    for (var c = 0; c < curves.length; c++) {
      final curve = curves[c];
      final f = values[c];
      double of(double x) => at(curve, x);
      // Zeros.
      for (final x in _crossings(xs, f, of)) {
        final y = of(x);
        if (y.abs() <= close) {
          found.add(PlotPoint(PlotPointKind.zero, x, 0, <int>[curve.index]));
        }
      }
      // Where it turns.
      for (var k = 1; k + 1 < samples; k++) {
        final a = f[k - 1];
        final b = f[k];
        final d = f[k + 1];
        if (!a.isFinite || !b.isFinite || !d.isFinite) continue;
        final up = b - a;
        final down = d - b;
        final maximum = up > 0 && down < 0;
        final minimum = up < 0 && down > 0;
        if (!maximum && !minimum) continue;
        final x = _turn(xs[k - 1], xs[k + 1], of, maximum: maximum);
        final y = of(x);
        if (!y.isFinite) continue;
        // Not a jump's edge: the turn lies within its neighbours' values.
        if ((y - b).abs() > (a - b).abs() + (d - b).abs() + close) continue;
        found.add(PlotPoint(PlotPointKind.extremum, x, y, <int>[curve.index]));
      }
      // The y axis.
      if (window.xMin <= 0 && window.xMax >= 0) {
        final y = of(0);
        if (y.isFinite) {
          found.add(
            PlotPoint(PlotPointKind.intercept, 0, y, <int>[curve.index]),
          );
        }
      }
      // Where it crosses each curve after it.
      for (var o = c + 1; o < curves.length; o++) {
        final other = curves[o];
        final g = values[o];
        final difference = Float64List(samples);
        for (var k = 0; k < samples; k++) {
          difference[k] = f[k] - g[k];
        }
        double apart(double x) => at(curve, x) - at(other, x);
        for (final x in _crossings(xs, difference, apart)) {
          final y = of(x);
          if (apart(x).abs() <= close && y.isFinite) {
            found.add(
              PlotPoint(PlotPointKind.intersection, x, y, <int>[
                curve.index,
                other.index,
              ]),
            );
          }
        }
      }
      if (found.length > most) break;
    }
    return found.length > most ? found.sublist(0, most) : found;
  }

  /// Where [f], sampled at [xs] as [values], crosses 0: each change of sign
  /// between samples narrowed down by halving to where the numbers end, and
  /// each sample that is 0 between two that are not.
  static List<double> _crossings(
    Float64List xs,
    Float64List values,
    double Function(double x) f,
  ) {
    final found = <double>[];
    for (var k = 0; k + 1 < xs.length; k++) {
      final a = values[k];
      final b = values[k + 1];
      if (!a.isFinite || !b.isFinite) continue;
      if (a == 0) {
        final before = k > 0 ? values[k - 1] : double.nan;
        if (before != 0 && b != 0) found.add(xs[k]);
        continue;
      }
      if ((a < 0) == (b < 0) || b == 0) continue;
      var low = xs[k];
      var high = xs[k + 1];
      final lowNegative = a < 0;
      for (var step = 0; step < 80; step++) {
        final middle = (low + high) / 2;
        if (middle == low || middle == high) break;
        final v = f(middle);
        if (v == 0) {
          low = high = middle;
          break;
        }
        if (!v.isFinite) break;
        if ((v < 0) == lowNegative) {
          low = middle;
        } else {
          high = middle;
        }
      }
      found.add((low + high) / 2);
    }
    return found;
  }

  /// Where [f] is highest — or lowest, unless [maximum] — between [from]
  /// and [to], by golden-section search.
  static double _turn(
    double from,
    double to,
    double Function(double x) f, {
    required bool maximum,
  }) {
    final ratio = (math.sqrt(5) - 1) / 2;
    double better(double a, double b) => maximum ? a - b : b - a;
    var a = from;
    var b = to;
    var c = b - ratio * (b - a);
    var d = a + ratio * (b - a);
    var fc = f(c);
    var fd = f(d);
    for (var step = 0; step < 80; step++) {
      if ((b - a).abs() <= 1e-15 * math.max(1, a.abs())) break;
      if (better(fc, fd) > 0) {
        b = d;
        d = c;
        fd = fc;
        c = b - ratio * (b - a);
        fc = f(c);
      } else {
        a = c;
        c = d;
        fc = fd;
        d = a + ratio * (b - a);
        fd = f(d);
      }
    }
    return (a + b) / 2;
  }
}
