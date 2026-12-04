import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_math/aantekening_math.dart';
import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:flutter_test/flutter_test.dart';

/// A plot of [formulas], typed in the maths typing's own syntax.
PlotGraph graphOf(List<String> formulas) => PlotGraph.of(
  PlotData(
    entries: <PlotEntry>[
      for (final formula in formulas)
        PlotEntry(latex: LinearMath.toLatex(formula), color: 0xFF000000),
    ],
  ),
);

/// [item]'s program worked out where its variable is each of [at].
List<double> valuesOf(PlotGraph graph, PlotItem item, List<double> at) {
  final n = at.length;
  final variable = Float64List.fromList(at);
  final inputs = <Float64List>[
    for (var slot = 0; slot < graph.slots; slot++)
      slot >= PlotSlots.sliders
          ? (Float64List(n)
              ..fillRange(0, n, graph.sliderValues[slot - PlotSlots.sliders]))
          : variable,
  ];
  final out = Float64List(n);
  item.program!.run(n, inputs, out);
  return out;
}

double valueAt(String formula, double x) {
  final graph = graphOf(<String>[formula]);
  final item = graph.items.single;
  expect(item.error, isNull, reason: formula);
  return valuesOf(graph, item, <double>[x]).single;
}

void main() {
  group('a formula worked out', () {
    test('as the maths typing reads it', () {
      expect(valueAt('y = 2x + 1', 3), 7);
      expect(valueAt('y = x^2/3', 3), closeTo(3, 1e-12));
      expect(valueAt('y = sin(2x)', 0.25), closeTo(math.sin(0.5), 1e-12));
      expect(valueAt('y = sin 2x', 0.25), closeTo(math.sin(0.5), 1e-12));
      expect(
        valueAt('y = sin x cos x', 0.3),
        closeTo(math.sin(0.3) * math.cos(0.3), 1e-12),
      );
      expect(valueAt('y = 2 sin x', 0.3), closeTo(2 * math.sin(0.3), 1e-12));
      expect(valueAt('y = sqrt(x)', 9), 3);
      expect(valueAt('y = root(3, x)', -8), closeTo(-2, 1e-12));
      expect(valueAt('y = x^(1/3)', -8), closeTo(-2, 1e-12));
      expect(valueAt('y = |x|', -4), 4);
      expect(valueAt('y = abs(x - 5)', 1), 4);
      expect(valueAt('y = e^(-x^2)', 1), closeTo(math.exp(-1), 1e-12));
      expect(valueAt('y = ln x', math.e), closeTo(1, 1e-12));
      expect(valueAt('y = log_2(x)', 8), closeTo(3, 1e-12));
      expect(valueAt('y = log(x)', 1000), closeTo(3, 1e-12));
      expect(valueAt('y = 2pi x', 1), closeTo(2 * math.pi, 1e-12));
      expect(valueAt('y = sin^2(x) + cos^2(x)', 0.7), closeTo(1, 1e-12));
      expect(valueAt('y = sin^-1(x)', 1), closeTo(math.pi / 2, 1e-12));
      expect(valueAt('y = x!', 5), closeTo(120, 1e-9));
      expect(valueAt('y = max(x, 1)', -3), 1);
      expect(valueAt('y = floor(x)', 2.7), 2);
      expect(valueAt('y = 1,5x', 2), 3);
      expect(valueAt('y = -x^2', 3), -9);
    });

    test('a function alone is plotted as y of x', () {
      final item = graphOf(<String>['x^2']).items.single;
      expect(item.kind, PlotKind.graphOfX);
    });

    test('without x it is a value', () {
      final graph = graphOf(<String>['2^10 + 1']);
      final item = graph.items.single;
      expect(item.kind, PlotKind.value);
      expect(item.value!.evaluate(graph.values), 1025);
    });
  });

  group('the formulas of a plot read', () {
    test('as the kind of curve each is', () {
      final kinds = graphOf(<String>[
        'y = x^2',
        'x = y^2',
        'r = 1 + cos(θ)',
        'x^2 + y^2 = 4',
        '(cos t, sin t)',
        '(1, 2)',
        '',
      ]).items.map((item) => item.kind);
      expect(kinds, <PlotKind>[
        PlotKind.graphOfX,
        PlotKind.graphOfY,
        PlotKind.polar,
        PlotKind.implicit,
        PlotKind.parametric,
        PlotKind.points,
        PlotKind.empty,
      ]);
    });

    test('a number named is a slider, used wherever it is', () {
      final graph = graphOf(<String>['y = a x', 'a = 3']);
      expect(graph.items[1].kind, PlotKind.slider);
      expect(graph.sliderNames, <String>['a']);
      expect(graph.missing, isEmpty);
      final line = graph.items[0];
      expect(valuesOf(graph, line, <double>[2]).single, 6);
      // Dragged, without anything compiled again.
      graph.setSlider('a', -1);
      expect(valuesOf(graph, line, <double>[2]).single, -2);
    });

    test('a name nothing defines wants a slider, and is 1 meanwhile', () {
      final graph = graphOf(<String>['y = k x + d']);
      expect(graph.missing, <String>['k', 'd']);
      expect(valuesOf(graph, graph.items.single, <double>[2]).single, 3);
    });

    test('a value is defined from sliders', () {
      final graph = graphOf(<String>['b = 2a', 'a = 4', 'y = b']);
      expect(graph.items[0].kind, PlotKind.value);
      expect(graph.items[0].value!.evaluate(graph.values), 8);
      expect(valuesOf(graph, graph.items[2], <double>[0]).single, 8);
    });

    test('a function defined is used, and plotted', () {
      final graph = graphOf(<String>['f(x) = x^2 + 1', 'y = f(2x) - 1']);
      expect(graph.items[0].kind, PlotKind.graphOfX);
      expect(graph.items[0].name, 'f');
      expect(valuesOf(graph, graph.items[0], <double>[3]).single, 10);
      expect(valuesOf(graph, graph.items[1], <double>[3]).single, 36);
    });

    test('a function of a parameter called otherwise is plotted over x', () {
      final graph = graphOf(<String>['g(u) = 2u']);
      expect(valuesOf(graph, graph.items.single, <double>[5]).single, 10);
    });

    test('what cannot be plotted says why', () {
      final graph = graphOf(<String>['y = 2 +', '0 < y < x', 'x y', 'a = 2a']);
      expect(graph.items[0].error, isNotNull);
      expect(graph.items[1].error, contains('two sides'));
      expect(graph.items[2].error, contains('='));
      expect(graph.items[3].kind, isNot(PlotKind.slider));
    });

    test('points are worked out as the sliders stand', () {
      final graph = graphOf(<String>['(a, 2a), (0, 1)', 'a = 3']);
      final item = graph.items.first;
      expect(item.kind, PlotKind.points);
      expect(
        <List<double>>[
          for (final (x, y) in item.points)
            <double>[x.evaluate(graph.values), y.evaluate(graph.values)],
        ],
        <List<double>>[
          <double>[3, 6],
          <double>[0, 1],
        ],
      );
    });
  });

  test(
    'a formula is worked out at a million points in well under a second',
    () {
      final graph = graphOf(<String>['y = sin(3x) e^(-x^2/10) + 0,5 x^2']);
      final item = graph.items.single;
      const n = 1 << 20;
      final x = Float64List(n);
      for (var i = 0; i < n; i++) {
        x[i] = -10 + 20 * i / n;
      }
      final out = Float64List(n);
      final inputs = <Float64List>[x];
      item.program!.run(n, inputs, out);
      final clock = Stopwatch()..start();
      item.program!.run(n, inputs, out);
      clock.stop();
      expect(out[n ~/ 2], closeTo(math.sin(0), 1e-9));
      // Debug builds are far slower than the app; this keeps it honest.
      expect(clock.elapsedMilliseconds, lessThan(1000));
    },
  );
}
