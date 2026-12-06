import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_math/aantekening_math.dart';
import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:flutter_test/flutter_test.dart';

/// A plot of [formulas], typed in the maths typing's own syntax.
PlotGraph graphOf(List<String> formulas, {bool inSpace = false}) =>
    PlotGraph.of(
      PlotData(
        entries: <PlotEntry>[
          for (final formula in formulas)
            PlotEntry(latex: LinearMath.toLatex(formula), color: 0xFF000000),
        ],
        inSpace: inSpace,
      ),
    );

/// The last formula of [formulas], read without an error.
PlotItem lastOf(PlotGraph graph) {
  for (final item in graph.items) {
    expect(item.error, isNull, reason: 'formula ${item.index}');
  }
  return graph.items.last;
}

List<List<double>> numbersOf(PlotGraph graph, PlotItem item) =>
    item.linear!.evaluate(graph.values);

double valueOf(PlotGraph graph, PlotItem item) {
  expect(item.kind, PlotKind.value);
  return item.value!.evaluate(graph.values);
}

void main() {
  group('matrices', () {
    const a = 'A = mat(1, 2; 3, 4)';

    test('a matrix is one, its determinant and trace numbers', () {
      final graph = graphOf(<String>[a, 'det(A)', 'tr(A)', 'abs(A)']);
      expect(lastOf(graph), isNotNull);
      expect(graph.items[0].kind, PlotKind.matrix);
      expect(graph.items[0].name, 'A');
      expect(numbersOf(graph, graph.items[0]), <List<double>>[
        <double>[1, 2],
        <double>[3, 4],
      ]);
      expect(valueOf(graph, graph.items[1]), -2);
      expect(valueOf(graph, graph.items[2]), 5);
      expect(valueOf(graph, graph.items[3]), -2);
      final bars = graphOf(<String>['vmat(1, 2; 3, 4)']);
      expect(valueOf(bars, lastOf(bars)), -2);
    });

    test('transposed, inverted, raised and multiplied', () {
      final graph = graphOf(<String>[
        a,
        'A^T',
        'A^(-1)',
        'A^2',
        'A A^(-1)',
        '2A - A',
      ]);
      lastOf(graph);
      expect(numbersOf(graph, graph.items[1]), <List<double>>[
        <double>[1, 3],
        <double>[2, 4],
      ]);
      final inverse = numbersOf(graph, graph.items[2]);
      expect(inverse[0][0], closeTo(-2, 1e-12));
      expect(inverse[0][1], closeTo(1, 1e-12));
      expect(inverse[1][0], closeTo(1.5, 1e-12));
      expect(inverse[1][1], closeTo(-0.5, 1e-12));
      expect(numbersOf(graph, graph.items[3]), <List<double>>[
        <double>[7, 10],
        <double>[15, 22],
      ]);
      final identity = numbersOf(graph, graph.items[4]);
      expect(identity[0][0], closeTo(1, 1e-12));
      expect(identity[0][1], closeTo(0, 1e-12));
      expect(identity[1][1], closeTo(1, 1e-12));
      expect(numbersOf(graph, graph.items[5]), <List<double>>[
        <double>[1, 2],
        <double>[3, 4],
      ]);
    });

    test('a 3×3 determinant and inverse', () {
      final graph = graphOf(<String>[
        'B = mat(2, 0, 1; 1, 3, 2; 1, 1, 2)',
        'det(B)',
        'B B^(-1)',
      ]);
      lastOf(graph);
      expect(valueOf(graph, graph.items[1]), 6);
      final identity = numbersOf(graph, graph.items[2]);
      for (var i = 0; i < 3; i++) {
        for (var j = 0; j < 3; j++) {
          expect(identity[i][j], closeTo(i == j ? 1 : 0, 1e-12));
        }
      }
    });

    test('a turn by a slider, as the guide has it', () {
      final graph = graphOf(<String>[
        'a = 0',
        'mat(cos a, -sin a; sin a, cos a)',
        'vec(1, 2) * (x, y) = 3',
      ]);
      final turn = graph.items[1];
      lastOf(graph);
      expect(turn.kind, PlotKind.matrix);
      expect(graph.items[2].kind, PlotKind.implicit);
      graph.setSlider('a', 1.5707963267948966);
      final m = numbersOf(graph, turn);
      expect(m[0][0], closeTo(0, 1e-12));
      expect(m[1][0], closeTo(1, 1e-12));
    });

    test('a matrix with a slider in it follows the slider', () {
      final graph = graphOf(<String>['k = 2', 'M = mat(k, 0; 0, 1)', 'det(M)']);
      lastOf(graph);
      expect(valueOf(graph, graph.items[2]), 2);
      graph.setSlider('k', 5);
      expect(valueOf(graph, graph.items[2]), 5);
    });

    test('a matrix where a number is wanted, or of the wrong size, is said '
        'to be', () {
      final wrong = graphOf(<String>[a, 'A vec(1, 2, 3)']);
      expect(wrong.items[1].kind, PlotKind.error);
      final noInverse = graphOf(<String>['mat(1, 2; 2, 4)^(-1)']);
      expect(noInverse.items.single.kind, PlotKind.error);
    });

    test('eig(A) has the eigenvalues, largest first', () {
      final graph = graphOf(<String>[
        'S = mat(2, 1; 1, 2)',
        'eig(S)',
        'eig(mat(0, -1; 1, 0))',
      ]);
      lastOf(graph);
      final item = graph.items[1];
      expect(item.kind, PlotKind.eigen);
      final values = eigenvalues(numbersOf(graph, item));
      expect(values[0].$1, closeTo(3, 1e-12));
      expect(values[1].$1, closeTo(1, 1e-12));
      // A turn by a right angle: ±i.
      final turn = eigenvalues(numbersOf(graph, graph.items[2]));
      expect(turn.map((v) => v.$1), everyElement(closeTo(0, 1e-12)));
      expect(turn.map((v) => v.$2.abs()), everyElement(closeTo(1, 1e-12)));
    });

    test('eigenvalues of a larger matrix, and their vectors', () {
      final values = eigenvalues(<List<double>>[
        <double>[2, 1, 0],
        <double>[1, 2, 0],
        <double>[0, 0, 5],
      ]);
      expect(values.map((v) => v.$1), <Matcher>[
        closeTo(5, 1e-9),
        closeTo(3, 1e-9),
        closeTo(1, 1e-9),
      ]);
      expect(values.every((v) => v.$2 == 0), isTrue);
      final vector = eigenvector(<List<double>>[
        <double>[2, 1],
        <double>[1, 2],
      ], 3)!;
      expect(vector[0], closeTo(vector[1], 1e-12));
    });
  });

  group('vectors', () {
    test('a vector is an arrow; a matrix takes it to another', () {
      final graph = graphOf(<String>[
        'A = mat(1, 2; 3, 4)',
        'v = vec(1, 2)',
        'A v',
      ]);
      final item = lastOf(graph);
      expect(graph.items[1].kind, PlotKind.vector);
      expect(item.kind, PlotKind.vector);
      expect(item.draws, isTrue);
      expect(numbersOf(graph, item), <List<double>>[
        <double>[5],
        <double>[11],
      ]);
    });

    test('dot and cross products, lengths', () {
      final graph = graphOf(<String>[
        'u = vec(1, 0, 0)',
        'w = vec(0, 1, 0)',
        'u times w',
        'u * w',
        'norm(vec(3, 4))',
        'abs(vec(3, 4))',
        'vec(1, 2) * (3, 4)',
      ], inSpace: true);
      lastOf(graph);
      expect(numbersOf(graph, graph.items[2]), <List<double>>[
        <double>[0],
        <double>[0],
        <double>[1],
      ]);
      expect(valueOf(graph, graph.items[3]), 0);
      expect(valueOf(graph, graph.items[4]), 5);
      expect(valueOf(graph, graph.items[5]), 5);
      expect(valueOf(graph, graph.items[6]), 11);
    });

    test('a vector of t of the first power is a line, of more a curve', () {
      final graph = graphOf(<String>['(1, 2) + t (3, 1)', 'vec(cos t, sin t)']);
      lastOf(graph);
      final line = graph.items[0];
      expect(line.kind, PlotKind.line);
      final values = graph.values;
      expect(
        <double>[for (final e in line.along) e.evaluate(values)],
        <double>[1, 2],
      );
      expect(
        <double>[for (final e in line.direction) e.evaluate(values)],
        <double>[3, 1],
      );
      expect(graph.items[1].kind, PlotKind.parametric);
    });

    test('a line in space, and a plane through a normal', () {
      final graph = graphOf(<String>[
        'p = vec(1, 0, 0)',
        'n = vec(1, 1, 1)',
        'p + t n',
        'n * (x, y, z) = 1',
      ], inSpace: true);
      lastOf(graph);
      expect(graph.items[2].kind, PlotKind.line);
      expect(graph.items[3].kind, PlotKind.surfaceOfEquation);
    });

    test('a number of vectors is used in a curve, as any number', () {
      final graph = graphOf(<String>['A = mat(1, 2; 3, 4)', 'y = det(A) x']);
      final item = lastOf(graph);
      expect(item.kind, PlotKind.graphOfX);
      final inputs = <Float64List>[
        for (final value in graph.values..[PlotSlots.x] = 3)
          Float64List.fromList(<double>[value]),
      ];
      final out = Float64List(1);
      item.program!.run(1, inputs, out);
      expect(out.single, -6);
    });
  });

  group('drawn', () {
    const frame = PlotFrame(PlotWindow.standard, 1000, 600);
    final sampler = PlotSampler();

    test('a vector as an arrow from the origin', () {
      final graph = graphOf(<String>['vec(5, 3)']);
      final curve = sampler.sample(graph, lastOf(graph), frame);
      expect(curve.arrows, <double>[
        frame.screenX(0),
        frame.screenY(0),
        frame.screenX(5),
        frame.screenY(3),
      ]);
    });

    test('a line across the whole plot', () {
      final graph = graphOf(<String>['(0, 1) + t (1, 0)']);
      final lines = sampler.sample(graph, lastOf(graph), frame).lines!;
      expect(lines, hasLength(4));
      expect(lines[0], closeTo(0, 1e-3));
      expect(lines[2], closeTo(1000, 1e-3));
      expect(lines[1], closeTo(frame.screenY(1), 1e-3));
    });

    test('a matrix as the grid it maps, its unit square and its columns', () {
      final graph = graphOf(<String>['mat(2, 1; 0, 1)']);
      final curve = sampler.sample(graph, lastOf(graph), frame);
      expect(curve.grid!.length, greaterThan(40));
      expect(curve.areas.single, hasLength(8));
      expect(curve.arrows, hasLength(8));
      expect(curve.arrows![2], closeTo(frame.screenX(2), 1e-3));
      expect(curve.arrows![6], closeTo(frame.screenX(1), 1e-3));
      expect(curve.arrows![7], closeTo(frame.screenY(1), 1e-3));
    });

    test('eig(A) as the lines its eigenvectors lie along', () {
      final graph = graphOf(<String>['eig(mat(2, 1; 1, 2))']);
      final curve = sampler.sample(graph, lastOf(graph), frame);
      // Two lines through the origin.
      expect(curve.lines, hasLength(8));
    });

    test('in space: an arrow, a line, and a matrix\'s columns and cube', () {
      final graph = graphOf(<String>[
        'vec(1, 2, 3)',
        '(0, 0, 0) + t (1, 1, 1)',
        'mat(1, 0, 0; 0, 2, 0; 0, 0, 1)',
        'vec(1, 0, 9)',
      ], inSpace: true);
      lastOf(graph);
      final space = SpaceSampler(sampler);
      final arrow = space.shape(graph, graph.items[0], PlotBox.standard);
      expect(arrow.arrows, hasLength(6));
      expect(arrow.arrows![3], closeTo(0.2, 1e-6));
      expect(arrow.arrows![5], closeTo(0.6, 1e-6));
      final line = space.shape(graph, graph.items[1], PlotBox.standard);
      expect(line.runs.single.first, closeTo(-1, 1e-6));
      expect(line.runs.single.last, closeTo(1, 1e-6));
      final matrix = space.shape(graph, graph.items[2], PlotBox.standard);
      expect(matrix.arrows, hasLength(18));
      expect(matrix.runs, hasLength(12));
      // Beyond the box: no head where the walls cut it.
      final out = space.shape(graph, graph.items[3], PlotBox.standard);
      expect(out.arrows, isNull);
      expect(out.runs, hasLength(1));
    });
  });

  test('what has no vectors in it is read as it always was', () {
    final graph = graphOf(<String>[
      'gcd(4, 6)',
      'nCr(5, 2)',
      '(1, 2)',
      '(cos t, sin t)',
      'f(x, y) = x y',
    ]);
    lastOf(graph);
    expect(valueOf(graph, graph.items[0]), 2);
    expect(valueOf(graph, graph.items[1]), 10);
    expect(graph.items[2].kind, PlotKind.points);
    expect(graph.items[3].kind, PlotKind.parametric);
    expect(graph.items[4].kind, PlotKind.function);
  });
}
