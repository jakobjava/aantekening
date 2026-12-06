/// Curves worked out where they are drawn: points along them, in the
/// pixels of the plot.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';

import 'linear.dart';
import 'plot_graph.dart';
import 'program.dart';

/// The plane in [window] drawn [width] by [height] pixels.
final class PlotFrame {
  const PlotFrame(this.window, this.width, this.height);

  final PlotWindow window;
  final double width;
  final double height;

  double get pixelsPerX => width / window.width;
  double get pixelsPerY => height / window.height;

  double screenX(double x) => (x - window.xMin) * pixelsPerX;
  double screenY(double y) => (window.yMax - y) * pixelsPerY;
  double planeX(double sx) => window.xMin + sx / pixelsPerX;
  double planeY(double sy) => window.yMax - sy / pixelsPerY;
}

/// A curve as it is drawn: runs of points joined by lines, each run broken
/// where the curve is — beyond its domain, or at a jump — and lines alone,
/// and dots.
final class SampledCurve {
  const SampledCurve({
    this.runs = const <Float32List>[],
    this.lines,
    this.dots,
    this.areas = const <Float32List>[],
    this.arrows,
    this.grid,
  });

  /// Each run's points, x and y after one another.
  final List<Float32List> runs;

  /// Lines of their own, two points each: what traces an equation.
  final Float32List? lines;

  /// Points, x and y after one another.
  final Float32List? dots;

  /// Regions, each a polygon, its corners x and y after one another: where
  /// an inequality holds.
  final List<Float32List> areas;

  /// Arrows, from a point to a point, four numbers each: vectors.
  final Float32List? arrows;

  /// Lines drawn thin and faint, two points each: a grid as a matrix maps
  /// it.
  final Float32List? grid;

  static const SampledCurve none = SampledCurve();
}

/// Works curves out where they are drawn, keeping the arrays it works in
/// from one frame to the next.
final class PlotSampler {
  /// How many points a pixel across has worked out on a curve of x.
  static const double perPixel = 2;

  /// How large the cells are, in pixels, an equation is traced through.
  static const double cell = 3;

  /// How many points a curve of t or θ is worked out at.
  static const int alongCurve = 4096;

  Float64List _a = Float64List(0);
  Float64List _b = Float64List(0);
  Float64List _out = Float64List(0);
  Float64List _second = Float64List(0);
  final Map<int, Float64List> _sliders = <int, Float64List>{};

  Float64List _grow(Float64List list, int n) =>
      list.length >= n ? list : Float64List(n);

  /// The inputs of a run over [n] points: [variables] by slot, and the
  /// sliders' values filled out to [n].
  List<Float64List> _inputs(
    PlotGraph graph,
    int n,
    Map<int, Float64List> variables,
  ) {
    final empty = Float64List(0);
    return <Float64List>[
      for (var slot = 0; slot < graph.slots; slot++)
        variables[slot] ??
            (slot >= PlotSlots.sliders
                ? _slider(slot, graph.sliderValues[slot - PlotSlots.sliders], n)
                : empty),
    ];
  }

  Float64List _slider(int slot, double value, int n) {
    var values = _sliders[slot];
    if (values == null || values.length < n) {
      values = _sliders[slot] = Float64List(n);
    }
    return values..fillRange(0, n, value);
  }

  /// [program] of [graph] worked out at [n] points, where the variables
  /// in [variables], by slot, have the values given, and the sliders stand
  /// as they do.
  Float64List evaluate(
    PlotGraph graph,
    Program program,
    int n,
    Map<int, Float64List> variables,
  ) {
    final out = Float64List(n);
    program.run(n, _inputs(graph, n, variables), out);
    return out;
  }

  /// [item] of [graph] drawn in [frame].
  SampledCurve sample(PlotGraph graph, PlotItem item, PlotFrame frame) {
    if (frame.width <= 0 || frame.height <= 0) return SampledCurve.none;
    return switch (item.kind) {
      PlotKind.graphOfX => _ofOne(graph, item, frame, ofY: false),
      PlotKind.graphOfY => _ofOne(graph, item, frame, ofY: true),
      PlotKind.polar => _alongCurve(graph, item, frame, polar: true),
      PlotKind.parametric => _alongCurve(graph, item, frame, polar: false),
      PlotKind.implicit => _traced(graph, item, frame),
      PlotKind.points => _points(graph, item, frame),
      PlotKind.inequality => _region(graph, item, frame),
      PlotKind.vector ||
      PlotKind.matrix ||
      PlotKind.eigen ||
      PlotKind.line => _linear(graph, item, frame),
      _ => SampledCurve.none,
    };
  }

  /// y of x, or with [ofY] x of y: worked out at [perPixel] points a pixel
  /// across. Where two points next to each other are more than a pixel
  /// apart, or one is beyond the domain and the other is not, the interval
  /// between them is halved until it is told what lies there: a steep
  /// stretch, a jump — floor's at each whole number, tan's at π/2 — or the
  /// domain's end. A jump breaks the run, and its sides and the domain's
  /// ends are drawn to where they are, not to the point before them.
  SampledCurve _ofOne(
    PlotGraph graph,
    PlotItem item,
    PlotFrame frame, {
    required bool ofY,
  }) {
    final across = ofY ? frame.height : frame.width;
    final n = (across * perPixel).ceil().clamp(2, 1 << 14) + 1;
    final from = ofY ? frame.window.yMin : frame.window.xMin;
    final span = ofY ? frame.window.height : frame.window.width;
    final step = span / (n - 1);
    final at = _a = _grow(_a, n);
    for (var k = 0; k < n; k++) {
      at[k] = from + k * step;
    }
    final out = _out = _grow(_out, n);
    final slot = ofY ? PlotSlots.y : PlotSlots.x;
    final program = item.program!;
    program.run(n, _inputs(graph, n, <int, Float64List>{slot: at}), out);

    final size = ofY ? frame.width : frame.height;
    double toScreenAlong(double v) => ofY ? frame.screenY(v) : frame.screenX(v);
    double toScreenValue(double v) => ofY ? frame.screenX(v) : frame.screenY(v);
    // How far apart two values are on the plot: off it, all are at its
    // edge, so that a curve beyond it on one side is not steep there.
    double apart(double a, double b) =>
        (toScreenValue(a).clamp(-1.0, size + 1) -
                toScreenValue(b).clamp(-1.0, size + 1))
            .abs();

    final edges = _Edges(_bisect(graph, program, slot, n, step, apart));
    final runs = <Float32List>[];
    final run = _Run();
    void add(double along, double value) {
      final a = toScreenAlong(along);
      final v = _clamp(toScreenValue(value), size);
      if (ofY) {
        run.addOnce(v, a);
      } else {
        run.addOnce(a, v);
      }
    }

    for (var k = 0; k < n; k++) {
      final value = out[k];
      if (value.isFinite) {
        add(at[k], value);
      } else {
        run.end(runs);
      }
      edges.after(k, add, () => run.end(runs));
    }
    run.end(runs);
    return SampledCurve(runs: runs);
  }

  /// How many times an interval is halved at most: from a step of half a
  /// pixel to a millionth of one. A steep stretch is less than a pixel
  /// across in a dozen halvings, however tall the plot; one that still is
  /// not after twenty is drawn as the jump it looks like.
  static const int _halvings = 20;

  /// The intervals between the points at [_a] worked out into [_out] that
  /// hide a jump or an end of the domain, each halved until it is found:
  /// all halved together, the halves still in question worked out at once.
  ///
  /// The steps of the search, by how they end: what is drawn after the
  /// point at an index, in [_Found].
  List<_Found> _bisect(
    PlotGraph graph,
    Program program,
    int slot,
    int n,
    double step,
    double Function(double, double) apart,
  ) {
    final at = _a;
    final out = _out;
    // The intervals in question: where each starts and ends, its values
    // there, which point it follows, and whether it is an end of the
    // domain sought rather than a jump.
    var open = <_Interval>[];
    for (var k = 0; k + 1 < n; k++) {
      final a = out[k];
      final b = out[k + 1];
      if (a.isFinite != b.isFinite) {
        open.add(_Interval(k, at[k], at[k + 1], a, b, edge: true));
      } else if (a.isFinite && apart(a, b) > 1) {
        open.add(_Interval(k, at[k], at[k + 1], a, b, edge: false));
      }
    }
    final found = <_Found>[];
    final smallest = step / math.pow(2, _halvings);
    while (open.isNotEmpty) {
      final m = open.length;
      final middles = _b = _grow(_b, m);
      for (var i = 0; i < m; i++) {
        middles[i] = (open[i].from + open[i].to) / 2;
      }
      final values = _second = _grow(_second, m);
      program.run(
        m,
        _inputs(graph, m, <int, Float64List>{slot: middles}),
        values,
      );
      final next = <_Interval>[];
      for (var i = 0; i < m; i++) {
        final interval = open[i];
        final middle = middles[i];
        final value = values[i];
        if (interval.edge) {
          // The half where the domain still ends.
          if (value.isFinite == interval.fromValue.isFinite) {
            interval.from = middle;
            interval.fromValue = value;
          } else {
            interval.to = middle;
            interval.toValue = value;
          }
        } else if (!value.isFinite) {
          // A hole in the domain: each side of it sought on its own.
          found.add(_Found.cut(interval.index));
          next
            ..add(
              _Interval(
                interval.index,
                interval.from,
                middle,
                interval.fromValue,
                value,
                edge: true,
              ),
            )
            ..add(
              _Interval(
                interval.index,
                middle,
                interval.to,
                value,
                interval.toValue,
                edge: true,
              ),
            );
          continue;
        } else {
          // The half the values change most over: a jump's, if there is
          // one.
          if (apart(interval.fromValue, value) >=
              apart(value, interval.toValue)) {
            interval.to = middle;
            interval.toValue = value;
          } else {
            interval.from = middle;
            interval.fromValue = value;
          }
          if (apart(interval.fromValue, interval.toValue) <= 1) continue;
        }
        final halved = (interval.from + interval.to) / 2;
        final small =
            interval.to - interval.from <= smallest ||
            halved == interval.from ||
            halved == interval.to;
        if (!small) {
          next.add(interval);
        } else if (interval.edge) {
          found.add(
            interval.fromValue.isFinite
                ? _Found.point(
                    interval.index,
                    interval.from,
                    interval.fromValue,
                  )
                : _Found.point(
                    interval.index,
                    interval.to,
                    interval.toValue,
                    side: 1,
                  ),
          );
        } else {
          found
            ..add(
              _Found.point(interval.index, interval.from, interval.fromValue),
            )
            ..add(_Found.cut(interval.index))
            ..add(
              _Found.point(
                interval.index,
                interval.to,
                interval.toValue,
                side: 1,
              ),
            );
        }
      }
      open = next;
    }
    return found;
  }

  /// A curve of t or, [polar], r of θ: worked out at [alongCurve] points
  /// from 0 to 2π.
  SampledCurve _alongCurve(
    PlotGraph graph,
    PlotItem item,
    PlotFrame frame, {
    required bool polar,
  }) {
    const n = alongCurve;
    final at = _a = _grow(_a, n);
    for (var k = 0; k < n; k++) {
      at[k] = 2 * math.pi * k / (n - 1);
    }
    final inputs = _inputs(graph, n, <int, Float64List>{
      polar ? PlotSlots.theta : PlotSlots.t: at,
    });
    final first = _out = _grow(_out, n);
    item.program!.run(n, inputs, first);
    final second = _second = _grow(_second, n);
    if (!polar) item.second!.run(n, inputs, second);
    final runs = <Float32List>[];
    final run = _Run();
    for (var k = 0; k < n; k++) {
      final double x;
      final double y;
      if (polar) {
        final r = first[k];
        x = r * math.cos(at[k]);
        y = r * math.sin(at[k]);
      } else {
        x = first[k];
        y = second[k];
      }
      if (!x.isFinite || !y.isFinite) {
        run.end(runs);
        continue;
      }
      run.add(
        _clamp(frame.screenX(x), frame.width),
        _clamp(frame.screenY(y), frame.height),
      );
    }
    run.end(runs);
    return SampledCurve(runs: runs);
  }

  /// An equation, traced where its two sides are equal: their difference
  /// worked out at the corners of small cells, and a line drawn across
  /// each cell where it changes sign (marching squares).
  SampledCurve _traced(
    PlotGraph graph,
    PlotItem item,
    PlotFrame frame, {
    bool areas = false,
  }) {
    final columns = (frame.width / cell).ceil().clamp(1, 2048);
    final rows = (frame.height / cell).ceil().clamp(1, 2048);
    final across = columns + 1;
    final n = across * (rows + 1);
    final xs = _a = _grow(_a, n);
    final ys = _b = _grow(_b, n);
    final cellWidth = frame.width / columns;
    final cellHeight = frame.height / rows;
    for (var row = 0; row <= rows; row++) {
      final y = frame.planeY(row * cellHeight);
      for (var column = 0; column <= across - 1; column++) {
        final k = row * across + column;
        xs[k] = frame.planeX(column * cellWidth);
        ys[k] = y;
      }
    }
    final f = _out = _grow(_out, n);
    item.program!.run(
      n,
      _inputs(graph, n, <int, Float64List>{PlotSlots.x: xs, PlotSlots.y: ys}),
      f,
    );

    final lines = _Run();
    // Where along the edge from a to b the difference is 0, from a.
    double cross(double a, double b) {
      final t = a / (a - b);
      return t.isFinite ? t.clamp(0.0, 1.0) : 0.5;
    }

    for (var row = 0; row < rows; row++) {
      final top = row * cellHeight;
      for (var column = 0; column < columns; column++) {
        final k = row * across + column;
        final a = f[k]; // top left
        final b = f[k + 1]; // top right
        final c = f[k + across + 1]; // bottom right
        final d = f[k + across]; // bottom left
        if (!a.isFinite || !b.isFinite || !c.isFinite || !d.isFinite) continue;
        final index =
            (a > 0 ? 8 : 0) |
            (b > 0 ? 4 : 0) |
            (c > 0 ? 2 : 0) |
            (d > 0 ? 1 : 0);
        if (index == 0 || index == 15) continue;
        final left = column * cellWidth;
        // The crossings on each edge.
        double topX() => left + cross(a, b) * cellWidth;
        double rightY() => top + cross(b, c) * cellHeight;
        double bottomX() => left + cross(d, c) * cellWidth;
        double leftY() => top + cross(a, d) * cellHeight;
        final right = left + cellWidth;
        final bottom = top + cellHeight;
        void line(double x0, double y0, double x1, double y1) {
          lines
            ..add(x0, y0)
            ..add(x1, y1);
        }

        switch (index) {
          case 1 || 14:
            line(left, leftY(), bottomX(), bottom);
          case 2 || 13:
            line(bottomX(), bottom, right, rightY());
          case 3 || 12:
            line(left, leftY(), right, rightY());
          case 4 || 11:
            line(topX(), top, right, rightY());
          case 6 || 9:
            line(topX(), top, bottomX(), bottom);
          case 7 || 8:
            line(left, leftY(), topX(), top);
          case 5 || 10:
            // A saddle: which corners are joined is told by the middle.
            final middle = (a + b + c + d) / 4;
            final joinsTopLeft = (middle > 0) == (a > 0);
            if ((index == 5) == joinsTopLeft) {
              line(left, leftY(), topX(), top);
              line(bottomX(), bottom, right, rightY());
            } else {
              line(left, leftY(), bottomX(), bottom);
              line(topX(), top, right, rightY());
            }
        }
      }
    }
    return SampledCurve(
      lines: lines.take(),
      areas: areas
          ? _cellsBelow(f, columns, rows, cellWidth, cellHeight)
          : const <Float32List>[],
    );
  }

  /// Where an inequality holds, with its edge.
  SampledCurve _region(PlotGraph graph, PlotItem item, PlotFrame frame) {
    final inequality = item.inequality!;
    if (inequality.along == PlotKind.implicit) {
      return _traced(graph, item, frame, areas: true);
    }
    final ofY = inequality.along == PlotKind.graphOfY;
    final curve = _ofOne(graph, item, frame, ofY: ofY);
    // Each run of the curve closed along the plot's edge on its side: just
    // past it, so the edge of the plot is not drawn.
    final double edge;
    if (ofY) {
      edge = inequality.below ? -2 : frame.width + 2;
    } else {
      edge = inequality.below ? frame.height + 2 : -2;
    }
    final areas = <Float32List>[
      for (final run in curve.runs)
        Float32List(run.length + 4)
          ..setRange(0, run.length, run)
          ..setAll(
            run.length,
            ofY
                ? <double>[edge, run[run.length - 1], edge, run[1]]
                : <double>[run[run.length - 2], edge, run[0], edge],
          ),
    ];
    return SampledCurve(runs: curve.runs, areas: areas);
  }

  /// The cells of a grid, [f] at its corners row by row, where [f] is below
  /// 0: a cell wholly so as part of a rectangle along its row, and one
  /// partly so cut where [f] crosses 0 along its sides.
  static List<Float32List> _cellsBelow(
    Float64List f,
    int columns,
    int rows,
    double cellWidth,
    double cellHeight,
  ) {
    final across = columns + 1;
    final areas = <Float32List>[];
    bool inside(double v) => v < 0;
    for (var row = 0; row < rows; row++) {
      final top = row * cellHeight;
      final bottom = top + cellHeight;
      var runFrom = -1;
      void endRun(int column) {
        if (runFrom < 0) return;
        final left = runFrom * cellWidth;
        final right = column * cellWidth;
        areas.add(
          Float32List.fromList(<double>[
            left,
            top,
            right,
            top,
            right,
            bottom,
            left,
            bottom,
          ]),
        );
        runFrom = -1;
      }

      for (var column = 0; column < columns; column++) {
        final k = row * across + column;
        // Clockwise from the top left.
        final corners = <double>[
          f[k],
          f[k + 1],
          f[k + across + 1],
          f[k + across],
        ];
        final count = corners.where(inside).length;
        if (count == 4) {
          if (runFrom < 0) runFrom = column;
          continue;
        }
        endRun(column);
        if (count == 0) continue;
        final left = column * cellWidth;
        final xs = <double>[left, left + cellWidth, left + cellWidth, left];
        final ys = <double>[top, top, bottom, bottom];
        final polygon = <double>[];
        for (var c = 0; c < 4; c++) {
          final a = corners[c];
          final b = corners[(c + 1) % 4];
          if (inside(a)) polygon.addAll(<double>[xs[c], ys[c]]);
          if (inside(a) != inside(b)) {
            // Where along the side it crosses 0; at its middle if a value
            // there is not a number.
            var t = a / (a - b);
            if (!t.isFinite) t = 0.5;
            t = t.clamp(0.0, 1.0);
            final next = (c + 1) % 4;
            polygon.addAll(<double>[
              xs[c] + (xs[next] - xs[c]) * t,
              ys[c] + (ys[next] - ys[c]) * t,
            ]);
          }
        }
        areas.add(Float32List.fromList(polygon));
      }
      endRun(columns);
    }
    return areas;
  }

  SampledCurve _points(PlotGraph graph, PlotItem item, PlotFrame frame) {
    final values = graph.values;
    final dots = _Run();
    for (final (x, y) in item.points) {
      final px = x.evaluate(values);
      final py = y.evaluate(values);
      if (!px.isFinite || !py.isFinite) continue;
      dots.add(frame.screenX(px), frame.screenY(py));
    }
    return SampledCurve(dots: dots.take());
  }

  /// A vector, a line, a matrix's grid, or the lines of its eigenvectors.
  SampledCurve _linear(PlotGraph graph, PlotItem item, PlotFrame frame) {
    final values = graph.values;
    final window = frame.window;
    final lines = <double>[];
    // The line through (px, py) going (dx, dy), as far as the plot shows,
    // in pixels.
    void line(double px, double py, double dx, double dy, List<double> into) {
      final ends = clipLine(
        px,
        py,
        dx,
        dy,
        window.xMin,
        window.xMax,
        window.yMin,
        window.yMax,
      );
      if (ends == null) return;
      into.addAll(<double>[
        frame.screenX(ends.$1),
        frame.screenY(ends.$2),
        frame.screenX(ends.$3),
        frame.screenY(ends.$4),
      ]);
    }

    List<double> arrow(double x, double y) => <double>[
      frame.screenX(0),
      frame.screenY(0),
      frame.screenX(x),
      frame.screenY(y),
    ];

    switch (item.kind) {
      case PlotKind.line:
        final p = <double>[for (final e in item.along) e.evaluate(values)];
        final d = <double>[for (final e in item.direction) e.evaluate(values)];
        line(p[0], p[1], d[0], d[1], lines);
        return SampledCurve(lines: Float32List.fromList(lines));
      case PlotKind.vector:
        final v = item.linear!.evaluate(values);
        if (v.length != 2 || !v[0][0].isFinite || !v[1][0].isFinite) {
          return SampledCurve.none;
        }
        return SampledCurve(
          arrows: Float32List.fromList(arrow(v[0][0], v[1][0])),
        );
      case PlotKind.matrix:
        final m = item.linear!.evaluate(values);
        if (m.length != 2 || m[0].length != 2) return SampledCurve.none;
        final (a, b, c, d) = (m[0][0], m[0][1], m[1][0], m[1][1]);
        if (![a, b, c, d].every((n) => n.isFinite)) return SampledCurve.none;
        final grid = <double>[];
        final det = a * d - b * c;
        if (det.abs() > 1e-12) {
          // Which whole numbers' grid lines it takes into the plot: those
          // of the corners taken back.
          var (lowX, highX, lowY, highY) = (
            double.infinity,
            -double.infinity,
            double.infinity,
            -double.infinity,
          );
          for (final (x, y) in <(double, double)>[
            (window.xMin, window.yMin),
            (window.xMin, window.yMax),
            (window.xMax, window.yMin),
            (window.xMax, window.yMax),
          ]) {
            final u = (d * x - b * y) / det;
            final v = (-c * x + a * y) / det;
            lowX = math.min(lowX, u);
            highX = math.max(highX, u);
            lowY = math.min(lowY, v);
            highY = math.max(highY, v);
          }
          double stepOf(double low, double high) {
            var step = 1.0;
            while ((high - low) / step > 120) {
              step *= 10;
            }
            return step;
          }

          final stepX = stepOf(lowX, highX);
          for (var k = (lowX / stepX).floor() * stepX; k <= highX; k += stepX) {
            // The line x = k, taken to k·Ae₁ + s·Ae₂.
            line(k * a, k * c, b, d, grid);
          }
          final stepY = stepOf(lowY, highY);
          for (var k = (lowY / stepY).floor() * stepY; k <= highY; k += stepY) {
            line(k * b, k * d, a, c, grid);
          }
        }
        // The unit square, as it takes it.
        final square = Float32List.fromList(<double>[
          frame.screenX(0),
          frame.screenY(0),
          frame.screenX(a),
          frame.screenY(c),
          frame.screenX(a + b),
          frame.screenY(c + d),
          frame.screenX(b),
          frame.screenY(d),
        ]);
        return SampledCurve(
          grid: Float32List.fromList(grid),
          areas: <Float32List>[square],
          arrows: Float32List.fromList(<double>[
            ...arrow(a, c),
            ...arrow(b, d),
          ]),
        );
      case PlotKind.eigen:
        final m = item.linear!.evaluate(values);
        if (m.length != 2) return SampledCurve.none;
        final found = <double>[];
        for (final (value, imaginary) in eigenvalues(m)) {
          if (imaginary != 0 || found.any((v) => (v - value).abs() < 1e-9)) {
            continue;
          }
          found.add(value);
          if (eigenvector(m, value) case [final x, final y]) {
            line(0, 0, x, y, lines);
          }
        }
        return SampledCurve(lines: Float32List.fromList(lines));
      default:
        return SampledCurve.none;
    }
  }

  /// [v] kept within a few times the plot's [size] of it, which draws the
  /// same and keeps the numbers drawn with small.
  static double _clamp(double v, double size) => v.clamp(-4 * size, 5 * size);
}

/// An interval between two points worked out, halved while in question.
final class _Interval {
  _Interval(
    this.index,
    this.from,
    this.to,
    this.fromValue,
    this.toValue, {
    required this.edge,
  });

  /// The point it follows.
  final int index;
  double from;
  double to;
  double fromValue;
  double toValue;

  /// Whether the domain ends in it, rather than the values jumping.
  final bool edge;
}

/// What is drawn after the point at [index]: a point, on the [side] of
/// the interval it is on — 0 before a cut, 1 after — or a cut.
final class _Found {
  const _Found.point(this.index, this.along, this.value, {this.side = 0});
  const _Found.cut(this.index) : along = 0, value = double.nan, side = -1;

  final int index;
  final double along;
  final double value;
  final int side;

  bool get isCut => side < 0;

  /// Where it is drawn among those after its point.
  int get order => index * 3 + (isCut ? 1 : side * 2);
}

/// What was found after each point, in the order it is drawn in.
final class _Edges {
  _Edges(List<_Found> found)
    : _found = found..sort((a, b) => a.order.compareTo(b.order));

  final List<_Found> _found;
  int _next = 0;

  /// Draws what was found after the point at [index], by [add] and with
  /// [cut]; called for each index in order.
  void after(
    int index,
    void Function(double along, double value) add,
    void Function() cut,
  ) {
    while (_next < _found.length && _found[_next].index == index) {
      final found = _found[_next++];
      if (found.isCut) {
        cut();
      } else {
        add(found.along, found.value);
      }
    }
  }
}

/// Points gathered into a run, grown as needed.
final class _Run {
  Float32List _points = Float32List(256);
  int _count = 0;

  double _lastX = double.nan;
  double _lastY = double.nan;

  /// Adds a point, unless the run's last point is where it is.
  void addOnce(double x, double y) {
    if (_count >= 2 && x == _lastX && y == _lastY) return;
    _lastX = x;
    _lastY = y;
    add(x, y);
  }

  void add(double x, double y) {
    if (_count + 2 > _points.length) {
      _points = Float32List(_points.length * 2)..setRange(0, _count, _points);
    }
    _points[_count++] = x;
    _points[_count++] = y;
  }

  /// Ends the run, adding it to [runs] if it is a line at all.
  void end(List<Float32List> runs) {
    if (_count >= 4) runs.add(take());
    _count = 0;
  }

  /// The points gathered, which are let go of.
  Float32List take() {
    final points = Float32List.fromList(
      Float32List.sublistView(_points, 0, _count),
    );
    _count = 0;
    return points;
  }
}

/// The part of the line through ([px], [py]) going ([dx], [dy]) within the
/// rectangle given: its two ends, or null if it misses it.
(double, double, double, double)? clipLine(
  double px,
  double py,
  double dx,
  double dy,
  double xMin,
  double xMax,
  double yMin,
  double yMax,
) {
  if (dx == 0 && dy == 0) return null;
  var from = -double.infinity;
  var to = double.infinity;
  for (final (p, d, low, high) in <(double, double, double, double)>[
    (px, dx, xMin, xMax),
    (py, dy, yMin, yMax),
  ]) {
    if (d == 0) {
      if (p < low || p > high) return null;
      continue;
    }
    final a = (low - p) / d;
    final b = (high - p) / d;
    from = math.max(from, math.min(a, b));
    to = math.min(to, math.max(a, b));
  }
  if (from > to || !from.isFinite || !to.isFinite) return null;
  return (px + from * dx, py + from * dy, px + to * dx, py + to * dy);
}
