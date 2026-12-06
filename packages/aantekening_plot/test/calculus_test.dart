import 'dart:math' as math;

import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:flutter_test/flutter_test.dart';

import 'graph_test.dart' show graphOf, valueAt, valuesOf;

/// [formula], the last of [formulas], worked out at each of [at].
List<double> curve(List<String> formulas, List<double> at) {
  final graph = graphOf(formulas);
  final item = graph.items.last;
  expect(item.error, isNull, reason: formulas.last);
  expect(item.kind, PlotKind.graphOfX, reason: formulas.last);
  return valuesOf(graph, item, at);
}

/// The value [formula] stands for, plotted over nothing.
double number(String formula) {
  final item = graphOf(<String>[formula]).items.single;
  expect(item.error, isNull, reason: formula);
  return item.value!.evaluate(const <double>[0, 0, 0, 0]);
}

void main() {
  const at = <double>[-2, -0.5, 0.3, 1, 2.5];

  group('derivatives', () {
    test('d/dx works on the term after it, by the rules', () {
      for (final x in at) {
        expect(valueAt('y = d/dx x^2', x), closeTo(2 * x, 1e-12));
        expect(valueAt('y = d/dx sin x', x), closeTo(math.cos(x), 1e-12));
        expect(
          valueAt('y = d/dx x^2 sin x', x),
          closeTo(2 * x * math.sin(x) + x * x * math.cos(x), 1e-12),
        );
        expect(
          valueAt('y = d/dx e^(x^2)', x),
          closeTo(2 * x * math.exp(x * x), 1e-9),
        );
        expect(valueAt('y = d^2/dx^2 x^3', x), closeTo(6 * x, 1e-12));
      }
      expect(valueAt('y = d/dx x^x', 2), closeTo(4 * (math.log(2) + 1), 1e-9));
      expect(valueAt('y = d/dx ln x', 4), closeTo(0.25, 1e-12));
      expect(valueAt('y = d/dx |x|', -3), -1);
    });

    test("a function's derivative is f'", () {
      final values = curve(<String>['f(x) = x^3 - 2x', "y = f'(x)"], at);
      final second = curve(<String>['f(x) = x^3 - 2x', "f''(x)"], at);
      for (var i = 0; i < at.length; i++) {
        expect(values[i], closeTo(3 * at[i] * at[i] - 2, 1e-12));
        expect(second[i], closeTo(6 * at[i], 1e-12));
      }
      // Of a function used at another point.
      expect(
        curve(<String>['f(t) = sin t', "y = f'(2x)"], <double>[1]).single,
        closeTo(math.cos(2), 1e-12),
      );
    });

    test('a slider is held still as x moves', () {
      final values = curve(<String>['a = 3', 'y = d/dx a x^2'], <double>[2]);
      expect(values.single, closeTo(12, 1e-12));
    });
  });

  group('integrals', () {
    test('from a number to x', () {
      for (final x in at) {
        expect(valueAt('y = int_0^x t^2 dt', x), closeTo(x * x * x / 3, 1e-12));
        expect(valueAt('y = int_0^x cos t dt', x), closeTo(math.sin(x), 1e-12));
      }
      // The variable outside it, inside it.
      expect(valueAt('y = int_0^1 x t dt', 4), closeTo(2, 1e-12));
    });

    test('to infinity', () {
      expect(number('int_0^oo e^(-t) dt'), closeTo(1, 1e-6));
      expect(
        number('int_(-oo)^oo e^(-t^2) dt'),
        closeTo(math.sqrt(math.pi), 1e-6),
      );
      expect(number('int_1^oo 1/t^2 dt'), closeTo(1, 1e-6));
    });

    test("an integral's derivative is its body, at its end", () {
      for (final x in at) {
        expect(
          valueAt('y = d/dx int_0^x sin(t^2) dt', x),
          closeTo(math.sin(x * x), 1e-12),
        );
      }
    });

    test('nothing it runs over becomes a slider', () {
      final graph = graphOf(<String>['y = int_0^x t dt + sum_(n=1)^3 n']);
      expect(graph.missing, isEmpty);
      expect(graph.items.single.kind, PlotKind.graphOfX);
    });
  });

  group('sums and products', () {
    test('of numbers', () {
      expect(number('sum_(n=1)^10 n^2'), 385);
      expect(number('prod_(n=1)^5 n'), 120);
    });

    test('of x, and up to x', () {
      // The Taylor series of eˣ.
      expect(
        valueAt('y = sum_(n=0)^15 x^n/n!', 1.5),
        closeTo(math.exp(1.5), 1e-9),
      );
      expect(valueAt('y = sum_(n=1)^x n', 4), 10);
      expect(valueAt('y = sum_(n=1)^x n', 4.7), 10);
    });

    test('too long a sum is said to be', () {
      final item = graphOf(<String>['sum_(n=1)^100000 n']).items.single;
      expect(item.kind, PlotKind.error);
    });
  });

  group('pieces', () {
    test('the first piece that holds, or what holds otherwise', () {
      for (final x in at) {
        expect(valueAt('y = {x < 0: -x, x}', x), x.abs());
      }
      expect(valueAt('y = {x < 0: -1, x < 1: 0, 1}', 0.5), 0);
      expect(valueAt('y = {-1 < x < 1: 1, 0}', 0.5), 1);
      expect(valueAt('y = {-1 < x < 1: 1, 0}', 1.5), 0);
    });

    test('where nothing holds, nothing is drawn', () {
      expect(valueAt('y = x^2 {x > 0}', -1), isNaN);
      expect(valueAt('y = x^2 {x > 0}', 2), 4);
      expect(valueAt('y = {x > 0: x^2}', -1), isNaN);
    });

    test('a sign before a function, a sum or a derivative is its', () {
      expect(valueAt('y = -sin x', 1), closeTo(-0.8414709848, 1e-9));
      expect(valueAt('y = -sum_(n=1)^3 n x', 1), -6);
      expect(valueAt('y = -d/dx x^2', 3), -6);
      expect(valueAt('y = 2 - sin x', 0), 2);
    });

    test('LaTeX cases', () {
      final graph = graphOf(<String>[
        r'y = \begin{cases} -x & x < 0 \\ x & x \ge 0 \end{cases}',
      ]);
      expect(graph.items.single.error, isNull);
      expect(valuesOf(graph, graph.items.single, <double>[-3, 2]), <double>[
        3,
        2,
      ]);
    });

    test('a piecewise formula is differentiated piece by piece', () {
      expect(valueAt('y = d/dx {x < 0: x^2, x^3}', -1), -2);
      expect(valueAt('y = d/dx {x < 0: x^2, x^3}', 2), 12);
    });
  });

  test('mod, gcd, lcm, nCr, nPr, binom, round, sign and Γ', () {
    expect(valueAt('y = x mod 3', 7), 1);
    expect(valueAt('y = x mod 3', -1), 2);
    expect(number('gcd(12, 18)'), 6);
    expect(number('lcm(4, 6)'), 12);
    expect(number('nCr(5, 2)'), 10);
    expect(number('nPr(5, 2)'), 20);
    expect(number('binom(6, 3)'), 20);
    expect(valueAt('y = round(x)', 2.6), 3);
    expect(valueAt('y = sign(x)', -2), -1);
    expect(valueAt('y = Gamma(x)', 5), closeTo(24, 1e-9));
  });

  test('a frame of an integral curve is worked out quickly', () {
    final graph = graphOf(<String>['y = int_0^x sin(t) e^(-t^2/10) dt']);
    final item = graph.items.single;
    final points = <double>[for (var i = 0; i < 3200; i++) -10 + i / 160];
    valuesOf(graph, item, points);
    final clock = Stopwatch()..start();
    for (var i = 0; i < 10; i++) {
      valuesOf(graph, item, points);
    }
    // ignore: avoid_print
    print('3200 points of an integral: ${clock.elapsedMicroseconds / 10} µs');
    expect(clock.elapsedMilliseconds, lessThan(1000));
  });
}
