import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:flutter_test/flutter_test.dart';

import 'graph_test.dart' show graphOf;

void main() {
  const window = PlotWindow(xMin: -5, xMax: 5, yMin: -5, yMax: 5);
  final interest = PlotInterest(PlotSampler());

  List<PlotPoint> of(List<String> formulas, PlotPointKind kind) {
    final graph = graphOf(formulas);
    final data = PlotData(
      entries: <PlotEntry>[
        for (final _ in formulas) const PlotEntry(latex: '', color: 0),
      ],
    );
    return <PlotPoint>[
      for (final point in interest.of(graph, data, window))
        if (point.kind == kind) point,
    ];
  }

  group('points typed', () {
    test('with a comma and no space, a point, where a point is typed', () {
      for (final typed in <String>['(1,2)', '(1, 2)', 'A = (1,2)']) {
        final item = graphOf(<String>[typed]).items.single;
        expect(item.kind, PlotKind.points, reason: typed);
        final (x, y) = item.points.single;
        expect(x.evaluate(const <double>[]), 1, reason: typed);
        expect(y.evaluate(const <double>[]), 2, reason: typed);
      }
      expect(
        graphOf(<String>['(1,2), (3,4)']).items.single.points,
        hasLength(2),
      );
      expect(graphOf(<String>['A = (1, 2)']).items.single.name, 'A');
      // A decimal comma elsewhere is one still.
      expect(graphOf(<String>['b = 1,5']).items.single.kind, PlotKind.slider);
    });
  });

  group('points of interest', () {
    test('where two curves cross, to the last digit', () {
      final crossings = of(<String>[
        'y = x^2',
        'y = x + 1',
      ], PlotPointKind.intersection);
      final golden = (1 + math.sqrt(5)) / 2;
      expect(crossings.map((point) => point.x), <Matcher>[
        closeTo(1 - golden, 1e-12),
        closeTo(golden, 1e-12),
      ]);
      expect(crossings.first.items, <int>[0, 1]);
      expect(crossings.last.y, closeTo(golden + 1, 1e-12));
    });

    test('zeros, turns and the y axis', () {
      final zeros = of(<String>['y = sin x'], PlotPointKind.zero);
      expect(zeros.map((point) => point.x), <Matcher>[
        closeTo(-math.pi, 1e-12),
        closeTo(0, 1e-12),
        closeTo(math.pi, 1e-12),
      ]);
      final turns = of(<String>['y = sin x'], PlotPointKind.extremum);
      expect(turns.map((point) => point.x), <Matcher>[
        closeTo(-3 * math.pi / 2, 1e-7),
        closeTo(-math.pi / 2, 1e-7),
        closeTo(math.pi / 2, 1e-7),
        closeTo(3 * math.pi / 2, 1e-7),
      ]);
      expect(turns[2].y, closeTo(1, 1e-12));
      final intercept = of(<String>['y = x^2 + 3'], PlotPointKind.intercept);
      expect(intercept.single.y, 3);
    });

    test('a jump is no zero, nor a turn', () {
      // tan changes sign at its poles, where it is not 0.
      final zeros = of(<String>['y = tan x'], PlotPointKind.zero);
      for (final zero in zeros) {
        expect(
          zero.x / math.pi,
          closeTo((zero.x / math.pi).roundToDouble(), 1e-9),
        );
      }
      expect(of(<String>['y = 1/x'], PlotPointKind.zero), isEmpty);
      expect(of(<String>['y = 1/x'], PlotPointKind.extremum), isEmpty);
    });
  });
}
