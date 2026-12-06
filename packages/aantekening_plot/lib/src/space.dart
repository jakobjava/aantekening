/// What a plot in space draws, worked out where it is drawn: surfaces as
/// triangles cut off at the walls of the box, curves as runs of points,
/// and points — all in the box's own coordinates, −1 to 1 each way, so
/// that the plot is turned without anything being worked out again.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';

import 'linear.dart';
import 'plot_graph.dart';
import 'sampler.dart';

/// A surface: triangles, each three corners and each corner's normal, x y
/// and z after one another, within the box.
final class SpaceSurface {
  SpaceSurface(this.corners, this.normals, [Float32List? lines])
    : lines = lines ?? Float32List(0);

  /// Nine numbers a triangle.
  final Float32List corners;
  final Float32List normals;

  /// Lines drawn on it, which show its shape: segments of two points, six
  /// numbers each.
  final Float32List lines;

  int get triangles => corners.length ~/ 9;
  int get segments => lines.length ~/ 6;
}

/// What one formula draws in space.
final class SpaceShape {
  const SpaceShape({
    this.surface,
    this.runs = const <Float32List>[],
    this.dots,
    this.arrows,
  });

  final SpaceSurface? surface;

  /// A curve's runs of points, x y and z after one another.
  final List<Float32List> runs;

  /// Points, x y and z after one another.
  final Float32List? dots;

  /// Arrows, from a point to a point, six numbers each: vectors. Their
  /// heads are drawn where they end, if that is within the box.
  final Float32List? arrows;

  static const SpaceShape none = SpaceShape();
}

/// Works out what the formulas of a plot draw in a box.
final class SpaceSampler {
  SpaceSampler(this.sampler);

  final PlotSampler sampler;

  /// How many cells across a surface is worked out in, each way.
  static const int cells = 100;

  /// How many cells apart the lines drawn on a surface are.
  static const int lineEvery = 10;

  /// How many cells across the box an equation's surface, or a volume's,
  /// is found in, each way.
  static const int solidCells = 56;

  /// How many points along a curve.
  static const int alongCurve = 2048;

  /// [item] of [graph] in [box].
  SpaceShape shape(PlotGraph graph, PlotItem item, PlotBox box) =>
      switch (item.kind) {
        PlotKind.surface ||
        PlotKind.surfaceOfUV => SpaceShape(surface: _surface(graph, item, box)),
        PlotKind.surfaceOfEquation => SpaceShape(
          surface: _solid(graph, item, box, caps: false),
        ),
        PlotKind.volume => SpaceShape(
          surface: _solid(graph, item, box, caps: true),
        ),
        PlotKind.curveInSpace => SpaceShape(runs: _curve(graph, item, box)),
        PlotKind.pointsInSpace => SpaceShape(dots: _points(graph, item, box)),
        PlotKind.vector ||
        PlotKind.matrix ||
        PlotKind.eigen ||
        PlotKind.line => _linear(graph, item, box),
        _ => SpaceShape.none,
      };

  /// A vector, a line, a matrix's columns and the unit cube as it maps it,
  /// or the lines of its eigenvectors.
  SpaceShape _linear(PlotGraph graph, PlotItem item, PlotBox box) {
    final values = graph.values;
    final runs = <Float32List>[];
    // The line through p going d, as far as the box goes.
    void line(List<double> p, List<double> d) {
      final (px, py, pz) = inBox(box, p[0], p[1], p[2]);
      final dx = 2 * d[0] / box.width;
      final dy = 2 * d[1] / box.depth;
      final dz = 2 * d[2] / box.height;
      if (_clip(px, py, pz, dx, dy, dz, -double.infinity, double.infinity)
          case (final from, final to)?) {
        runs.add(
          Float32List.fromList(<double>[
            px + from * dx,
            py + from * dy,
            pz + from * dz,
            px + to * dx,
            py + to * dy,
            pz + to * dz,
          ]),
        );
      }
    }

    final arrows = <double>[];
    // The arrow from the origin to v, as much of it as is in the box.
    void arrow(List<double> v) {
      if (!v.every((n) => n.isFinite)) return;
      final (ox, oy, oz) = inBox(box, 0, 0, 0);
      final (tx, ty, tz) = inBox(box, v[0], v[1], v[2]);
      final (dx, dy, dz) = (tx - ox, ty - oy, tz - oz);
      if (_clip(ox, oy, oz, dx, dy, dz, 0, 1) case (final from, final to)?) {
        final ends = <double>[
          ox + from * dx,
          oy + from * dy,
          oz + from * dz,
          ox + to * dx,
          oy + to * dy,
          oz + to * dz,
        ];
        // Cut off by the walls, it has no head.
        if (to < 1) {
          runs.add(Float32List.fromList(ends));
        } else {
          arrows.addAll(ends);
        }
      }
    }

    List<double> column(List<List<double>> m, int j) => <double>[
      for (final row in m) row[j],
    ];

    switch (item.kind) {
      case PlotKind.line:
        line(
          <double>[for (final e in item.along) e.evaluate(values)],
          <double>[for (final e in item.direction) e.evaluate(values)],
        );
      case PlotKind.vector:
        final v = item.linear!.evaluate(values);
        if (v.length == 3) arrow(<double>[for (final row in v) row[0]]);
      case PlotKind.matrix:
        final m = item.linear!.evaluate(values);
        if (m.length != 3 || m[0].length != 3) break;
        final columns = <List<double>>[
          for (var j = 0; j < 3; j++) column(m, j),
        ];
        columns.forEach(arrow);
        // The unit cube's edges, as it takes them: each sampled, so that
        // the box's walls cut it where it leaves.
        List<double> at(int i, int j, int k) => <double>[
          for (var r = 0; r < 3; r++)
            i * columns[0][r] + j * columns[1][r] + k * columns[2][r],
        ];
        for (var a = 0; a < 3; a++) {
          for (final (p, q) in <(int, int)>[(0, 0), (0, 1), (1, 0), (1, 1)]) {
            List<double> corner(int along) {
              final index = <int>[0, 0, 0];
              index[a] = along;
              index[(a + 1) % 3] = p;
              index[(a + 2) % 3] = q;
              return at(index[0], index[1], index[2]);
            }

            runs.addAll(_edge(box, corner(0), corner(1)));
          }
        }
      case PlotKind.eigen:
        final m = item.linear!.evaluate(values);
        if (m.length != 3) break;
        final found = <double>[];
        for (final (value, imaginary) in eigenvalues(m)) {
          if (imaginary != 0 || found.any((v) => (v - value).abs() < 1e-9)) {
            continue;
          }
          found.add(value);
          if (eigenvector(m, value) case final vector?) {
            line(const <double>[0, 0, 0], vector);
          }
        }
      default:
        break;
    }
    return SpaceShape(
      runs: runs,
      arrows: arrows.isEmpty ? null : Float32List.fromList(arrows),
    );
  }

  /// The edge from [a] to [b], in the box's coordinates, cut where it
  /// leaves the box.
  static List<Float32List> _edge(PlotBox box, List<double> a, List<double> b) {
    const steps = 24;
    final runs = <Float32List>[];
    final run = <double>[];
    for (var k = 0; k <= steps; k++) {
      final s = k / steps;
      final (x, y, z) = inBox(
        box,
        a[0] + (b[0] - a[0]) * s,
        a[1] + (b[1] - a[1]) * s,
        a[2] + (b[2] - a[2]) * s,
      );
      if (_within(x, y, z)) {
        run.addAll(<double>[x, y, z]);
      } else {
        if (run.length >= 6) runs.add(Float32List.fromList(run));
        run.clear();
      }
    }
    if (run.length >= 6) runs.add(Float32List.fromList(run));
    return runs;
  }

  /// How far along (p + s·d) the box's walls let it go, between [from]
  /// and [to]: the part within, or null if none of it is.
  static (double, double)? _clip(
    double px,
    double py,
    double pz,
    double dx,
    double dy,
    double dz,
    double from,
    double to,
  ) {
    if (dx == 0 && dy == 0 && dz == 0) return null;
    for (final (p, d) in <(double, double)>[(px, dx), (py, dy), (pz, dz)]) {
      if (d == 0) {
        if (p.abs() > 1) return null;
        continue;
      }
      final a = (-1 - p) / d;
      final b = (1 - p) / d;
      from = math.max(from, math.min(a, b));
      to = math.min(to, math.max(a, b));
    }
    if (from >= to || !from.isFinite || !to.isFinite) return null;
    return (from, to);
  }

  /// [x], [y] and [z] in the box's own coordinates.
  static (double, double, double) inBox(
    PlotBox box,
    double x,
    double y,
    double z,
  ) => (
    2 * (x - box.xMin) / box.width - 1,
    2 * (y - box.yMin) / box.depth - 1,
    2 * (z - box.zMin) / box.height - 1,
  );

  SpaceSurface _surface(PlotGraph graph, PlotItem item, PlotBox box) {
    const n = cells + 1;
    const count = n * n;
    final a = Float64List(count);
    final b = Float64List(count);
    final Float64List xs;
    final Float64List ys;
    final Float64List zs;
    if (item.kind == PlotKind.surfaceOfUV) {
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < n; j++) {
          a[i * n + j] = 2 * math.pi * i / cells;
          b[i * n + j] = 2 * math.pi * j / cells;
        }
      }
      final over = <int, Float64List>{PlotSlots.u: a, PlotSlots.v: b};
      xs = sampler.evaluate(graph, item.program!, count, over);
      ys = sampler.evaluate(graph, item.second!, count, over);
      zs = sampler.evaluate(graph, item.third!, count, over);
    } else {
      // Over the box's sides along the other two axes, in order.
      final (aMin, aMax, bMin, bMax, aSlot, bSlot) = switch (item.axis) {
        0 => (box.yMin, box.yMax, box.zMin, box.zMax, PlotSlots.y, PlotSlots.z),
        1 => (box.xMin, box.xMax, box.zMin, box.zMax, PlotSlots.x, PlotSlots.z),
        _ => (box.xMin, box.xMax, box.yMin, box.yMax, PlotSlots.x, PlotSlots.y),
      };
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < n; j++) {
          a[i * n + j] = aMin + (aMax - aMin) * i / cells;
          b[i * n + j] = bMin + (bMax - bMin) * j / cells;
        }
      }
      final values = sampler.evaluate(
        graph,
        item.program!,
        count,
        <int, Float64List>{aSlot: a, bSlot: b},
      );
      (xs, ys, zs) = switch (item.axis) {
        0 => (values, a, b),
        1 => (a, values, b),
        _ => (a, b, values),
      };
    }
    // The grid in the box's coordinates.
    final px = Float64List(count);
    final py = Float64List(count);
    final pz = Float64List(count);
    for (var k = 0; k < count; k++) {
      final (x, y, z) = inBox(box, xs[k], ys[k], zs[k]);
      px[k] = x;
      py[k] = y;
      pz[k] = z;
    }
    // Each point's normal, across its neighbours along the grid.
    final nx = Float64List(count);
    final ny = Float64List(count);
    final nz = Float64List(count);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final k = i * n + j;
        final i0 = i > 0 && px[k - n].isFinite ? k - n : k;
        final i1 = i < cells && px[k + n].isFinite ? k + n : k;
        final j0 = j > 0 && px[k - 1].isFinite ? k - 1 : k;
        final j1 = j < cells && px[k + 1].isFinite ? k + 1 : k;
        final ax = px[i1] - px[i0];
        final ay = py[i1] - py[i0];
        final az = pz[i1] - pz[i0];
        final bx = px[j1] - px[j0];
        final by = py[j1] - py[j0];
        final bz = pz[j1] - pz[j0];
        var cx = ay * bz - az * by;
        var cy = az * bx - ax * bz;
        var cz = ax * by - ay * bx;
        final length = math.sqrt(cx * cx + cy * cy + cz * cz);
        if (length > 0 && length.isFinite) {
          cx /= length;
          cy /= length;
          cz /= length;
        } else {
          cx = 0;
          cy = 0;
          cz = 1;
        }
        nx[k] = cx;
        ny[k] = cy;
        nz[k] = cz;
      }
    }
    final corners = _Floats();
    final normals = _Floats();
    final clipper = _Clipper(corners, normals);
    for (var i = 0; i < cells; i++) {
      for (var j = 0; j < cells; j++) {
        final k = i * n + j;
        final quad = <int>[k, k + n, k + n + 1, k + 1];
        if (quad.any(
          (q) => !pz[q].isFinite || !px[q].isFinite || !py[q].isFinite,
        )) {
          continue;
        }
        for (final triangle in const <List<int>>[
          <int>[0, 1, 2],
          <int>[0, 2, 3],
        ]) {
          clipper.add(<_Corner>[
            for (final c in triangle)
              _Corner(
                px[quad[c]],
                py[quad[c]],
                pz[quad[c]],
                nx[quad[c]],
                ny[quad[c]],
                nz[quad[c]],
              ),
          ]);
        }
      }
    }
    // Lines along the grid, every few cells each way, within the box.
    final lines = _Floats();
    void segment(int p, int q) {
      if (!_within(px[p], py[p], pz[p]) || !_within(px[q], py[q], pz[q])) {
        return;
      }
      for (final value in <double>[px[p], py[p], pz[p], px[q], py[q], pz[q]]) {
        lines.add(value);
      }
    }

    for (var line = 0; line <= cells; line += lineEvery) {
      for (var step = 0; step < cells; step++) {
        segment(line * n + step, line * n + step + 1);
        segment(step * n + line, (step + 1) * n + line);
      }
    }
    return SpaceSurface(corners.take(), normals.take(), lines.take());
  }

  /// Where [item]'s formula is 0 — an equation's two sides equal — found
  /// in a grid of cubes, each cut into six tetrahedra that each hold a
  /// triangle or two of the surface (marching tetrahedra: no cracks, no
  /// cases to choose between). With [caps], the solid where it is below 0
  /// is closed where the box's walls cut it.
  SpaceSurface _solid(
    PlotGraph graph,
    PlotItem item,
    PlotBox box, {
    required bool caps,
  }) {
    const cells = solidCells;
    const n = cells + 1;
    const count = n * n * n;
    final xs = Float64List(count);
    final ys = Float64List(count);
    final zs = Float64List(count);
    int at(int i, int j, int k) => (k * n + j) * n + i;
    for (var k = 0; k < n; k++) {
      for (var j = 0; j < n; j++) {
        for (var i = 0; i < n; i++) {
          final p = at(i, j, k);
          xs[p] = box.xMin + box.width * i / cells;
          ys[p] = box.yMin + box.depth * j / cells;
          zs[p] = box.zMin + box.height * k / cells;
        }
      }
    }
    final f = sampler.evaluate(graph, item.program!, count, <int, Float64List>{
      PlotSlots.x: xs,
      PlotSlots.y: ys,
      PlotSlots.z: zs,
    });
    // Where a grid line is in the box's coordinates.
    double q(int index) => -1 + 2 * index / cells;

    // The slope of f at the point (i, j, k), along the grid: which way the
    // surface faces there.
    (double, double, double) slope(int i, int j, int k) {
      final i0 = i > 0 ? i - 1 : i;
      final i1 = i < cells ? i + 1 : i;
      final j0 = j > 0 ? j - 1 : j;
      final j1 = j < cells ? j + 1 : j;
      final k0 = k > 0 ? k - 1 : k;
      final k1 = k < cells ? k + 1 : k;
      return (
        (f[at(i1, j, k)] - f[at(i0, j, k)]) / (i1 - i0),
        (f[at(i, j1, k)] - f[at(i, j0, k)]) / (j1 - j0),
        (f[at(i, j, k1)] - f[at(i, j, k0)]) / (k1 - k0),
      );
    }

    final corners = _Floats();
    final normals = _Floats();
    void put(_Corner c) {
      corners
        ..add(c.x)
        ..add(c.y)
        ..add(c.z);
      final length = math.sqrt(c.nx * c.nx + c.ny * c.ny + c.nz * c.nz);
      if (length > 0 && length.isFinite) {
        normals
          ..add(c.nx / length)
          ..add(c.ny / length)
          ..add(c.nz / length);
      } else {
        normals
          ..add(0)
          ..add(0)
          ..add(1);
      }
    }

    // A cube's corners, from (i, j, k), and its six tetrahedra about the
    // diagonal from its first corner to its seventh: the same diagonal in
    // every cube, so neighbours' triangles meet.
    const offsets = <(int, int, int)>[
      (0, 0, 0),
      (1, 0, 0),
      (1, 1, 0),
      (0, 1, 0),
      (0, 0, 1),
      (1, 0, 1),
      (1, 1, 1),
      (0, 1, 1),
    ];
    const tetrahedra = <List<int>>[
      <int>[0, 5, 1, 6],
      <int>[0, 1, 2, 6],
      <int>[0, 2, 3, 6],
      <int>[0, 3, 7, 6],
      <int>[0, 7, 4, 6],
      <int>[0, 4, 5, 6],
    ];
    final value = Float64List(8);
    final index = List<(int, int, int)>.filled(8, (0, 0, 0));
    _Corner crossing(int a, int b) {
      final va = value[a];
      final vb = value[b];
      var t = va / (va - vb);
      if (!t.isFinite) t = 0.5;
      final (ai, aj, ak) = index[a];
      final (bi, bj, bk) = index[b];
      final (agx, agy, agz) = slope(ai, aj, ak);
      final (bgx, bgy, bgz) = slope(bi, bj, bk);
      return _Corner(
        q(ai) + (q(bi) - q(ai)) * t,
        q(aj) + (q(bj) - q(aj)) * t,
        q(ak) + (q(bk) - q(ak)) * t,
        agx + (bgx - agx) * t,
        agy + (bgy - agy) * t,
        agz + (bgz - agz) * t,
      );
    }

    for (var k = 0; k < cells; k++) {
      for (var j = 0; j < cells; j++) {
        for (var i = 0; i < cells; i++) {
          var inside = 0;
          var finite = true;
          for (var c = 0; c < 8; c++) {
            final (di, dj, dk) = offsets[c];
            final v = f[at(i + di, j + dj, k + dk)];
            value[c] = v;
            index[c] = (i + di, j + dj, k + dk);
            if (!v.isFinite) finite = false;
            if (v < 0) inside++;
          }
          // Wholly on one side: nothing crosses it.
          if (!finite || inside == 0 || inside == 8) continue;
          for (final tetrahedron in tetrahedra) {
            final within = <int>[];
            final without = <int>[];
            for (final c in tetrahedron) {
              (value[c] < 0 ? within : without).add(c);
            }
            if (within.isEmpty || without.isEmpty) continue;
            if (within.length == 1 || without.length == 1) {
              // A corner alone on its side: a triangle across its edges.
              final alone = within.length == 1 ? within.single : without.single;
              final others = within.length == 1 ? without : within;
              for (final other in others) {
                put(crossing(alone, other));
              }
            } else {
              // Two and two: a quadrilateral, as two triangles.
              final ac = crossing(within[0], without[0]);
              final ad = crossing(within[0], without[1]);
              final bd = crossing(within[1], without[1]);
              final bc = crossing(within[1], without[0]);
              put(ac);
              put(ad);
              put(bd);
              put(ac);
              put(bd);
              put(bc);
            }
          }
        }
      }
    }
    if (caps) _caps(f, at, corners, normals);
    return SpaceSurface(corners.take(), normals.take());
  }

  /// The box's walls, where a solid below 0 in [f] meets them: each wall's
  /// cells filled where the solid is, cut where it ends.
  static void _caps(
    Float64List f,
    int Function(int i, int j, int k) at,
    _Floats corners,
    _Floats normals,
  ) {
    const cells = solidCells;
    double q(double index) => -1 + 2 * index / cells;
    for (var axis = 0; axis < 3; axis++) {
      for (final side in const <int>[0, cells]) {
        final wall = side == 0 ? -1.0 : 1.0;
        // The wall's grid point (a, b).
        int point(int a, int b) => switch (axis) {
          0 => at(side, a, b),
          1 => at(a, side, b),
          _ => at(a, b, side),
        };
        void corner((double, double) ab) {
          final (a, b) = ab;
          final (x, y, z) = switch (axis) {
            0 => (wall, q(a), q(b)),
            1 => (q(a), wall, q(b)),
            _ => (q(a), q(b), wall),
          };
          corners
            ..add(x)
            ..add(y)
            ..add(z);
          normals
            ..add(axis == 0 ? wall : 0)
            ..add(axis == 1 ? wall : 0)
            ..add(axis == 2 ? wall : 0);
        }

        for (var a = 0; a < cells; a++) {
          for (var b = 0; b < cells; b++) {
            // Round the cell: its corners and their values.
            final values = <double>[
              f[point(a, b)],
              f[point(a + 1, b)],
              f[point(a + 1, b + 1)],
              f[point(a, b + 1)],
            ];
            if (values.any((v) => !v.isFinite)) continue;
            final inside = values.where((v) => v < 0).length;
            if (inside == 0) continue;
            final square = <(double, double)>[
              (a.toDouble(), b.toDouble()),
              (a + 1.0, b.toDouble()),
              (a + 1.0, b + 1.0),
              (a.toDouble(), b + 1.0),
            ];
            final polygon = <(double, double)>[];
            if (inside == 4) {
              polygon.addAll(square);
            } else {
              for (var c = 0; c < 4; c++) {
                final v = values[c];
                final w = values[(c + 1) % 4];
                if (v < 0) polygon.add(square[c]);
                if ((v < 0) != (w < 0)) {
                  final t = v / (v - w);
                  final (a0, b0) = square[c];
                  final (a1, b1) = square[(c + 1) % 4];
                  polygon.add((a0 + (a1 - a0) * t, b0 + (b1 - b0) * t));
                }
              }
            }
            for (var p = 1; p + 1 < polygon.length; p++) {
              corner(polygon[0]);
              corner(polygon[p]);
              corner(polygon[p + 1]);
            }
          }
        }
      }
    }
  }

  List<Float32List> _curve(PlotGraph graph, PlotItem item, PlotBox box) {
    const n = alongCurve;
    final t = Float64List(n);
    for (var k = 0; k < n; k++) {
      t[k] = 2 * math.pi * k / (n - 1);
    }
    final over = <int, Float64List>{PlotSlots.t: t};
    final xs = sampler.evaluate(graph, item.program!, n, over);
    final ys = sampler.evaluate(graph, item.second!, n, over);
    final zs = sampler.evaluate(graph, item.third!, n, over);
    final runs = <Float32List>[];
    final run = <double>[];
    void end() {
      if (run.length >= 6) runs.add(Float32List.fromList(run));
      run.clear();
    }

    for (var k = 0; k < n; k++) {
      final (x, y, z) = inBox(box, xs[k], ys[k], zs[k]);
      if (!_within(x, y, z)) {
        end();
        continue;
      }
      run.addAll(<double>[x, y, z]);
    }
    end();
    return runs;
  }

  Float32List _points(PlotGraph graph, PlotItem item, PlotBox box) {
    final values = graph.values;
    final out = <double>[];
    for (final (ex, ey, ez) in item.pointsInSpace) {
      final (x, y, z) = inBox(
        box,
        ex.evaluate(values),
        ey.evaluate(values),
        ez.evaluate(values),
      );
      if (_within(x, y, z)) out.addAll(<double>[x, y, z]);
    }
    return Float32List.fromList(out);
  }

  static bool _within(double x, double y, double z) =>
      x.abs() <= 1 && y.abs() <= 1 && z.abs() <= 1;
}

/// A corner of a triangle, and its normal.
final class _Corner {
  const _Corner(this.x, this.y, this.z, this.nx, this.ny, this.nz);

  final double x;
  final double y;
  final double z;
  final double nx;
  final double ny;
  final double nz;

  double of(int axis) => axis == 0 ? x : (axis == 1 ? y : z);

  /// The point [t] of the way from here to [other].
  _Corner toward(_Corner other, double t) => _Corner(
    x + (other.x - x) * t,
    y + (other.y - y) * t,
    z + (other.z - z) * t,
    nx + (other.nx - nx) * t,
    ny + (other.ny - ny) * t,
    nz + (other.nz - nz) * t,
  );
}

/// Triangles cut off at the box's walls, the part within it kept as
/// triangles again.
final class _Clipper {
  _Clipper(this.corners, this.normals);

  final _Floats corners;
  final _Floats normals;

  void add(List<_Corner> triangle) {
    if (triangle.every(
      (c) => c.x.abs() <= 1 && c.y.abs() <= 1 && c.z.abs() <= 1,
    )) {
      _put(triangle[0], triangle[1], triangle[2]);
      return;
    }
    var polygon = triangle;
    for (var axis = 0; axis < 3; axis++) {
      for (final side in const <double>[-1, 1]) {
        polygon = _cut(polygon, axis, side);
        if (polygon.length < 3) return;
      }
    }
    for (var i = 1; i + 1 < polygon.length; i++) {
      _put(polygon[0], polygon[i], polygon[i + 1]);
    }
  }

  /// [polygon] on the inner side of the wall where [axis] is [side].
  static List<_Corner> _cut(List<_Corner> polygon, int axis, double side) {
    bool inside(_Corner c) => side < 0 ? c.of(axis) >= -1 : c.of(axis) <= 1;
    final out = <_Corner>[];
    for (var i = 0; i < polygon.length; i++) {
      final a = polygon[i];
      final b = polygon[(i + 1) % polygon.length];
      final aIn = inside(a);
      final bIn = inside(b);
      if (aIn) out.add(a);
      if (aIn != bIn) {
        final t = (side - a.of(axis)) / (b.of(axis) - a.of(axis));
        out.add(a.toward(b, t));
      }
    }
    return out;
  }

  void _put(_Corner a, _Corner b, _Corner c) {
    for (final corner in <_Corner>[a, b, c]) {
      corners
        ..add(corner.x)
        ..add(corner.y)
        ..add(corner.z);
      normals
        ..add(corner.nx)
        ..add(corner.ny)
        ..add(corner.nz);
    }
  }
}

/// Numbers gathered, grown as needed.
final class _Floats {
  Float32List _values = Float32List(1024);
  int _count = 0;

  void add(double value) {
    if (_count == _values.length) {
      _values = Float32List(_values.length * 2)..setRange(0, _count, _values);
    }
    _values[_count++] = value;
  }

  Float32List take() =>
      Float32List.fromList(Float32List.sublistView(_values, 0, _count));
}
