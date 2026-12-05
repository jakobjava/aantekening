import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_math/aantekening_math.dart';
import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A plot in space of [formulas], typed in the maths typing's own syntax.
PlotData spaceOf(List<String> formulas) => PlotData(
  inSpace: true,
  entries: <PlotEntry>[
    for (final formula in formulas)
      PlotEntry(latex: LinearMath.toLatex(formula), color: 0xFF2D70B3),
  ],
);

PlotGraph graphInSpace(List<String> formulas) =>
    PlotGraph.of(spaceOf(formulas));

void main() {
  final sampler = SpaceSampler(PlotSampler());
  const box = PlotBox.standard;

  group('formulas in space', () {
    test('surfaces over any two axes, and functions of two values', () {
      final graph = graphInSpace(<String>[
        'z = x y',
        'x = y^2 - z',
        'y = sin(x z)',
        'f(a, b) = a + b',
        'x^2 - y^2',
      ]);
      expect(
        graph.items.map((item) => item.kind),
        everyElement(PlotKind.surface),
      );
      expect(graph.items.map((item) => item.axis), <int>[2, 0, 1, 2, 2]);
      expect(graph.items[3].name, 'f');
    });

    test('curves, surfaces of u and v, and points', () {
      final graph = graphInSpace(<String>[
        '(cos t, sin t, t/4)',
        '(cos u sin v, sin u sin v, cos v)',
        '(1,2,3)',
        '(1, 2, 3), (0, 0, 0)',
        'A = (1, 1, 1)',
      ]);
      expect(graph.items.map((item) => item.kind), <PlotKind>[
        PlotKind.curveInSpace,
        PlotKind.surfaceOfUV,
        PlotKind.pointsInSpace,
        PlotKind.pointsInSpace,
        PlotKind.pointsInSpace,
      ]);
      final (x, y, z) = graph.items[2].pointsInSpace.single;
      expect(
        <double>[
          x.evaluate(graph.values),
          y.evaluate(graph.values),
          z.evaluate(graph.values),
        ],
        <double>[1, 2, 3],
      );
      expect(graph.items[3].pointsInSpace, hasLength(2));
      expect(graph.items[4].name, 'A');
    });

    test('sliders, equations and inequalities in x, y and z', () {
      final graph = graphInSpace(<String>[
        'z = a x',
        'a = 2',
        'x^2 + y^2 + z^2 = 4',
        'z < x',
        '5cos(x) + 3cos(y) + cos(z) > 7',
        '0 < z < x',
      ]);
      expect(graph.items.map((item) => item.kind), <PlotKind>[
        PlotKind.surface,
        PlotKind.slider,
        PlotKind.surfaceOfEquation,
        PlotKind.volume,
        PlotKind.volume,
        PlotKind.error,
      ]);
      expect(graph.items[3].inequality!.strict, isTrue);
      expect(graph.missing, isEmpty);
    });
  });

  group('shapes', () {
    test('a surface is triangles within the box, lit along its normals', () {
      final graph = graphInSpace(<String>['z = (x^2 + y^2) / 5']);
      final surface = sampler.shape(graph, graph.items.single, box).surface!;
      expect(surface.triangles, greaterThan(10000));
      for (final value in surface.corners) {
        expect(value.abs(), lessThanOrEqualTo(1 + 1e-6));
      }
      // At the bottom of the bowl, the normal points up or down.
      var nearest = double.infinity;
      var normalZ = 0.0;
      for (var i = 0; i < surface.corners.length; i += 3) {
        final d =
            surface.corners[i] * surface.corners[i] +
            surface.corners[i + 1] * surface.corners[i + 1];
        if (d < nearest) {
          nearest = d;
          normalZ = surface.normals[i + 2];
        }
      }
      expect(normalZ.abs(), closeTo(1, 1e-3));
    });

    test('a steep surface is cut off at the top and the bottom', () {
      final graph = graphInSpace(<String>['z = 10 x']);
      final surface = sampler.shape(graph, graph.items.single, box).surface!;
      final zs = <double>[
        for (var i = 2; i < surface.corners.length; i += 3) surface.corners[i],
      ];
      expect(zs.reduce(math.max), closeTo(1, 1e-6));
      expect(zs.reduce(math.min), closeTo(-1, 1e-6));
    });

    test('a curve stays within the box, and so do points', () {
      final graph = graphInSpace(<String>[
        '(4cos t, 4sin t, 2t - 6)',
        '(1, 2, 9)',
        '(1, 2, 3)',
      ]);
      final runs = sampler.shape(graph, graph.items[0], box).runs;
      expect(runs, isNotEmpty);
      for (final run in runs) {
        for (final value in run) {
          expect(value.abs(), lessThanOrEqualTo(1));
        }
      }
      expect(sampler.shape(graph, graph.items[1], box).dots, isEmpty);
      expect(sampler.shape(graph, graph.items[2], box).dots, <Matcher>[
        closeTo(0.2, 1e-6),
        closeTo(0.4, 1e-6),
        closeTo(0.6, 1e-6),
      ]);
    });
  });

  group('equations and volumes', () {
    /// [surface]'s corners, in the box's own units.
    List<(double, double, double)> cornersOf(SpaceSurface surface) =>
        <(double, double, double)>[
          for (var i = 0; i < surface.corners.length; i += 3)
            (
              surface.corners[i] * 5,
              surface.corners[i + 1] * 5,
              surface.corners[i + 2] * 5,
            ),
        ];

    test('a sphere is found where it is', () {
      final graph = graphInSpace(<String>['x^2 + y^2 + z^2 = 4']);
      final surface = sampler.shape(graph, graph.items.single, box).surface!;
      expect(surface.triangles, greaterThan(1000));
      for (final (x, y, z) in cornersOf(surface)) {
        expect(math.sqrt(x * x + y * y + z * z), closeTo(2, 0.03));
      }
    });

    test('a solid within the box needs no caps; one cut by it has them', () {
      final within = graphInSpace(<String>['x^2 + y^2 + z^2 < 4']);
      final ball = sampler.shape(within, within.items.single, box).surface!;
      for (final (x, y, z) in cornersOf(ball)) {
        expect(math.sqrt(x * x + y * y + z * z), closeTo(2, 0.03));
      }
      // A ball larger than the box: all of it the box's walls, but where
      // its corners are cut off.
      final cut = graphInSpace(<String>['x^2 + y^2 + z^2 < 64']);
      final walls = sampler.shape(cut, cut.items.single, box).surface!;
      var onWalls = 0;
      for (var i = 0; i < walls.normals.length; i += 3) {
        final n = <double>[
          walls.normals[i],
          walls.normals[i + 1],
          walls.normals[i + 2],
        ];
        if (n.where((v) => v.abs() == 1).length == 1) onWalls++;
      }
      expect(onWalls, greaterThan(walls.corners.length ~/ 3 * 0.8));
    });

    test('a volume of cosines, quickly', () {
      final graph = graphInSpace(<String>['5cos(x) + 3cos(y) + cos(z) > 7']);
      final item = graph.items.single;
      sampler.shape(graph, item, box);
      final clock = Stopwatch()..start();
      final surface = sampler.shape(graph, item, box).surface!;
      // ignore: avoid_print
      print(
        'A volume of cosines: ${clock.elapsedMilliseconds} ms, '
        '${surface.triangles} triangles',
      );
      expect(surface.triangles, greaterThan(1000));
      // Each corner is where it holds or on its edge.
      for (final (x, y, z) in cornersOf(surface)) {
        expect(
          5 * math.cos(x) + 3 * math.cos(y) + math.cos(z),
          greaterThan(7 - 0.4),
        );
      }
    });
  });

  test('the near is nearer than the far, as seen', () {
    final view = SpaceProjection(PlotCamera.standard, const Size(600, 600));
    final (lx, ly, lz) = view.looking;
    // Along the way the viewer looks, depth grows.
    expect(view.depth(lx, ly, lz), greaterThan(view.depth(-lx, -ly, -lz)));
    // Looked at a little from above: the top is nearer than the bottom.
    expect(view.depth(0, 0, 1), lessThan(view.depth(0, 0, -1)));
    expect(view.screen(0, 0, 1).dy, lessThan(view.screen(0, 0, -1).dy));
  });

  test('what is near is drawn larger, and lit from above', () {
    final view = SpaceProjection(PlotCamera.standard, const Size(600, 600));
    final (lx, ly, lz) = view.looking;
    // A step across, near and far.
    double across(double t) {
      final a = view.screen(-lx * t, -ly * t, -lz * t);
      final b = view.screen(-lx * t + ly, -ly * t - lx, -lz * t);
      return (b - a).distance;
    }

    expect(across(0.8), greaterThan(across(-0.8)));
    // A level surface is brighter from above than from below.
    const grey = Color(0xFF808080);
    const paper = Color(0xFFFFFFFF);
    int brightness(int argb) => (argb >> 16) & 0xFF;
    expect(
      brightness(view.lit(grey, 0, 0, 1, 0, paper)),
      greaterThan(brightness(view.lit(grey, 0, 0, -1, 0, paper))),
    );
  });

  test('a surface has lines on it to show its shape; a volume none', () {
    final graph = graphInSpace(<String>['z = x y / 5', 'x^2 + y^2 + z^2 < 4']);
    final surface = sampler
        .shape(graph, graph.items[0], PlotBox.standard)
        .surface!;
    expect(surface.segments, greaterThan(1000));
    final volume = sampler
        .shape(graph, graph.items[1], PlotBox.standard)
        .surface!;
    expect(volume.segments, 0);
  });

  testWidgets('dragged, it turns, and says so once it rests', (tester) async {
    final told = <PlotCamera>[];
    final data = spaceOf(<String>['z = sin(x) cos(y)']);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 500,
          height: 500,
          child: SpaceView(
            data: data,
            graph: PlotGraph.of(data),
            onSpace: (box, camera) => told.add(camera),
          ),
        ),
      ),
    );
    final drag = await tester.startGesture(
      const Offset(250, 250),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(40, 0));
    await drag.moveBy(const Offset(40, 20));
    await drag.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(told, hasLength(1));
    // Turned as a hand turns it: what faces the viewer went right.
    final before = SpaceProjection(PlotCamera.standard, const Size(500, 500));
    final after = SpaceProjection(told.single, const Size(500, 500));
    final (lx, ly, lz) = before.looking;
    // The point of the box nearest the viewer, before.
    final near = (-lx, -ly, -lz);
    expect(
      after.screen(near.$1, near.$2, near.$3).dx,
      greaterThan(before.screen(near.$1, near.$2, near.$3).dx),
    );
    expect(tester.takeException(), isNull);
  });
}
