import 'dart:ui';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'graph_test.dart' show graphOf;

void main() {
  const window = PlotWindow(xMin: -5, xMax: 5, yMin: -5, yMax: 5);
  const frame = PlotFrame(window, 500, 500);
  final tracer = PlotTracer(PlotSampler());
  Offset screen(double x, double y) =>
      Offset(frame.screenX(x), frame.screenY(y));

  test('a curve of x is followed along x', () {
    final graph = graphOf(<String>['y = x^2 / 2']);
    final trace = tracer.at(graph, 0, screen(1, 0.5), frame)!;
    expect(trace.x, closeTo(1, 1e-9));
    expect(trace.y, closeTo(0.5, 1e-9));
    // Wherever the pointer is up or down, the point is on the curve.
    final moved = tracer.moved(graph, trace, screen(2, -3), frame)!;
    expect(moved.x, closeTo(2, 1e-9));
    expect(moved.y, closeTo(2, 1e-9));
  });

  test('an equation is followed to its curve nearest the pointer', () {
    final graph = graphOf(<String>['x^2 + y^2 = 4']);
    final trace = tracer.at(graph, 0, screen(2.1, 0.05), frame)!;
    expect(trace.x * trace.x + trace.y * trace.y, closeTo(4, 1e-9));
    expect(trace.x, closeTo(2, 0.05));
    // Too far from it, the point stays where it was.
    expect(tracer.moved(graph, trace, screen(0, 0), frame), isNull);
  });

  test('a curve that goes round is followed near where it was', () {
    final graph = graphOf(<String>['r = 2']);
    final trace = tracer.at(graph, 0, screen(0, 2), frame)!;
    expect(trace.along, closeTo(1.5708, 0.01));
    final moved = tracer.moved(graph, trace, screen(-0.3, 2), frame)!;
    expect(moved.along, greaterThan(trace.along));
    expect(moved.x * moved.x + moved.y * moved.y, closeTo(4, 1e-9));
  });

  test('a slider moved, the point stays on its curve', () {
    final graph = graphOf(<String>['y = a x', 'a = 1']);
    final trace = tracer.at(graph, 0, screen(2, 2), frame)!;
    graph.setSlider('a', 2);
    final again = tracer.again(graph, trace)!;
    expect(again.x, 2);
    expect(again.y, 4);
  });

  test('coordinates to what a pixel tells apart', () {
    expect(plotCoordinate(1.23456, 50), '1.235');
    expect(plotCoordinate(-0.5, 50), '−0.5');
    expect(plotCoordinate(-0.0001, 50), '0');
  });

  testWidgets('a drag begun on a curve moves the point, not the plot', (
    tester,
  ) async {
    final windows = <PlotWindow>[];
    const data = PlotData(
      entries: <PlotEntry>[PlotEntry(latex: 'y=0', color: 0xFF000000)],
      window: window,
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 500,
            height: 500,
            child: PlotView(
              data: data,
              graph: PlotGraph.of(data),
              onWindow: windows.add,
            ),
          ),
        ),
      ),
    );
    // On the x axis, where y = 0 is drawn.
    final gesture = await tester.startGesture(
      const Offset(250, 251),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(60, 40));
    await gesture.moveBy(const Offset(60, 40));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 400));
    expect(windows, isEmpty);
    // Off it, the plot moves.
    final pan = await tester.startGesture(
      const Offset(250, 100),
      kind: PointerDeviceKind.mouse,
    );
    await pan.moveBy(const Offset(60, 40));
    await pan.moveBy(const Offset(60, 40));
    await pan.up();
    await tester.pump(const Duration(milliseconds: 400));
    expect(windows, isNotEmpty);
  });
}
