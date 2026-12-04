import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:flutter_test/flutter_test.dart';

import 'graph_test.dart' show graphOf;

void main() {
  const window = PlotWindow(xMin: -5, xMax: 5, yMin: -5, yMax: 5);
  const frame = PlotFrame(window, 500, 500);
  final sampler = PlotSampler();

  SampledCurve sample(List<String> formulas, [int index = 0]) {
    final graph = graphOf(formulas);
    return sampler.sample(graph, graph.items[index], frame);
  }

  test('a curve of x is one run across the plot, where it is', () {
    final curve = sample(<String>['y = x^2 / 5']);
    expect(curve.runs, hasLength(1));
    final run = curve.runs.single;
    // Its first point is at the left edge, x = −5, y = 5: the top.
    expect(run[0], closeTo(0, 1e-3));
    expect(run[1], closeTo(0, 1e-3));
    // Through the middle, at the origin.
    final middle = run.length ~/ 4 * 2;
    expect(run[middle], closeTo(250, 1));
    expect(run[middle + 1], closeTo(250, 1));
  });

  test('a curve is broken where it jumps, as tan does, and not where it '
      'is steep', () {
    // At ±π/2 and ±3π/2.
    expect(sample(<String>['y = tan x']).runs, hasLength(5));
    expect(sample(<String>['y = x^9']).runs, hasLength(1));
    expect(sample(<String>['y = sqrt(x)']).runs, hasLength(1));
    // At −4, −3, … 4: a step each between them, and one either side.
    expect(sample(<String>['y = floor(x)']).runs, hasLength(10));
    // In the middle, where 1/x is not.
    expect(sample(<String>['y = 1/x']).runs, hasLength(2));
  });

  test('a jump is drawn to where it is', () {
    final steps = sample(<String>['y = floor(x)']).runs;
    for (final run in steps) {
      final xs = <double>[
        for (var i = 0; i < run.length; i += 2) frame.planeX(run[i]),
      ];
      final ys = <double>{
        for (var i = 1; i < run.length; i += 2)
          frame.planeY(run[i]).roundToDouble(),
      };
      // Flat, from one whole number to just short of the next.
      expect(ys, hasLength(1));
      final from = xs.first;
      expect(from - from.roundToDouble(), closeTo(0, 1e-6));
      if (xs.last < 5) {
        expect(xs.last - xs.last.ceilToDouble(), closeTo(0, 1e-6));
      }
    }
    // The ends of the domain, where the curve meets the axis.
    final semicircle = sample(<String>['y = sqrt(4 - x^2)']).runs.single;
    expect(frame.planeX(semicircle.first), closeTo(-2, 1e-6));
    expect(frame.planeY(semicircle[1]), closeTo(0, 1e-3));
    expect(frame.planeX(semicircle[semicircle.length - 2]), closeTo(2, 1e-6));
    // tan goes off the plot at its poles rather than stopping short.
    for (final run in sample(<String>['y = tan x']).runs.skip(1).take(3)) {
      expect(run[1], anyOf(lessThan(0), greaterThan(500)));
      expect(run[run.length - 1], anyOf(lessThan(0), greaterThan(500)));
    }
  });

  test('an equation is traced where it holds', () {
    final curve = sample(<String>['x^2 + y^2 = 4']);
    final lines = curve.lines!;
    expect(lines.length, greaterThan(100));
    for (var i = 0; i < lines.length; i += 2) {
      final x = frame.planeX(lines[i]);
      final y = frame.planeY(lines[i + 1]);
      expect(math.sqrt(x * x + y * y), closeTo(2, 0.05));
    }
  });

  test('a polar curve and a parametric one go round', () {
    final circle = sample(<String>['(2cos t, 2sin t)']).runs.single;
    final rose = sample(<String>['r = 2']).runs.single;
    for (final run in <List<double>>[circle, rose]) {
      for (var i = 0; i < run.length; i += 2) {
        final x = frame.planeX(run[i]);
        final y = frame.planeY(run[i + 1]);
        expect(math.sqrt(x * x + y * y), closeTo(2, 1e-3));
      }
    }
  });

  test('points are where they are, as the sliders stand', () {
    final graph = graphOf(<String>['(a, 1)', 'a = 2']);
    final dots = sampler.sample(graph, graph.items.first, frame).dots!;
    expect(dots, <double>[frame.screenX(2), frame.screenY(1)]);
    graph.setSlider('a', -2);
    expect(
      sampler.sample(graph, graph.items.first, frame).dots!.first,
      frame.screenX(-2),
    );
  });

  group('inequalities', () {
    test('a half of the plane, beside its edge', () {
      final graph = graphOf(<String>['x > 1']);
      final item = graph.items.single;
      expect(item.kind, PlotKind.inequality);
      expect(item.inequality!.strict, isTrue);
      expect(item.inequality!.along, PlotKind.graphOfY);
      final curve = sampler.sample(graph, item, frame);
      // From x = 1 to just past the right edge, all the way up: 4 units of
      // 50 pixels and 2 pixels more, by 500.
      expect(areaOf(curve.areas), closeTo(202 * 500, 1000));
    });

    test('below a curve, and above', () {
      final below = graphOf(<String>['y <= x^2']).items.single;
      expect(below.inequality!.below, isTrue);
      expect(below.inequality!.strict, isFalse);
      final above = graphOf(<String>['x^2 < y']).items.single;
      expect(above.inequality!.below, isFalse);
      expect(
        graphOf(<String>['y > x^2']).items.single.inequality!.below,
        isFalse,
      );
    });

    test('within an equation\'s curve', () {
      final graph = graphOf(<String>['x^2 + y^2 <= 4']);
      final item = graph.items.single;
      expect(item.inequality!.along, PlotKind.implicit);
      final curve = sampler.sample(graph, item, frame);
      // A circle of 2 units, 100 pixels.
      expect(areaOf(curve.areas), closeTo(math.pi * 100 * 100, 300));
      expect(curve.lines!.length, greaterThan(100));
      // Outside it, the other way round.
      final outside = graphOf(<String>['x^2 + y^2 > 4']).items.single;
      expect(
        areaOf(sampler.sample(graph, outside, frame).areas),
        closeTo(500 * 500 - math.pi * 100 * 100, 300),
      );
    });

    test('a strict edge is dashed: pieces joined and cut', () {
      final segments = Float32List.fromList(<double>[0, 0, 3, 0, 3, 0, 6, 0]);
      final chains = chainSegments(segments);
      expect(chains, hasLength(1));
      expect(chains.single, <double>[0, 0, 3, 0, 6, 0]);
      final dashes = dashLines(<Float32List>[
        Float32List.fromList(<double>[0, 0, 30, 0]),
      ]);
      // 0–8, 14–22, 28–30.
      expect(dashes, <double>[0, 0, 8, 0, 14, 0, 22, 0, 28, 0, 30, 0]);
    });
  });

  test('a frame of a wide plot is worked out in a few milliseconds', () {
    const wide = PlotFrame(window, 1600, 1000);
    final graph = graphOf(<String>[
      'y = sin(3x) e^(-x^2/10)',
      'x^2 + y^2 + sin(4x y) = 9',
      'r = 1 + cos(5θ)',
    ]);
    void frameOnce() {
      for (final item in graph.items) {
        sampler.sample(graph, item, wide);
      }
    }

    frameOnce();
    final clock = Stopwatch()..start();
    for (var i = 0; i < 10; i++) {
      frameOnce();
    }
    clock.stop();
    // Ten frames in a debug build, which the app runs many times faster.
    expect(clock.elapsedMilliseconds, lessThan(2000));
    // ignore: avoid_print
    print('A frame of three curves: ${clock.elapsedMicroseconds / 10} µs');
  });
}

/// How large [polygons] are together, in square pixels (the shoelace
/// formula).
double areaOf(List<Float32List> polygons) {
  var total = 0.0;
  for (final p in polygons) {
    var twice = 0.0;
    for (var i = 0; i < p.length; i += 2) {
      final j = (i + 2) % p.length;
      twice += p[i] * p[j + 1] - p[j] * p[i + 1];
    }
    total += twice.abs() / 2;
  }
  return total;
}
