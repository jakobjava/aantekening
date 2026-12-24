import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A page only read (ADR 65), as on a phone: fingers move the page, never
/// what is on it.
void main() {
  late CanvasController controller;
  late List<Offset> taps;
  late List<Offset> doubles;
  late List<Offset> held;
  late List<bool> zooming;

  ImageElement picture(double y) => ImageElement(
    id: 'picture $y',
    frame: Frame(x: 0, y: y, width: 1600, height: 300),
    createdAt: 0,
    updatedAt: 0,
    assetId: 'asset',
  );

  setUp(() {
    taps = <Offset>[];
    doubles = <Offset>[];
    held = <Offset>[];
    zooming = <bool>[];
    controller = CanvasController()
      ..loadDocument(
        PageDocument.empty(id: 'p')
            .withElementAdded(picture(0))
            .withElementAdded(picture(3000)),
      )
      ..confinedTo = const Aabb(0, 0, 1600, 3300);
    addTearDown(controller.dispose);
  });

  Future<void> show(WidgetTester tester, {double minZoom = 0.25}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InfiniteCanvas(
              controller: controller,
              elementBuilder: (_, _) => const ColoredBox(color: Colors.blue),
              reading: CanvasReading(
                onTap: (page, _) => taps.add(page),
                onDoubleTap: doubles.add,
                onLongPress: held.add,
                onZooming: zooming.add,
                minZoom: minZoom,
              ),
            ),
          ),
        ),
      );

  testWidgets('a finger on a picture scrolls the page, and moves nothing', (
    tester,
  ) async {
    await show(tester);
    final before = controller.document;
    await tester.timedDragFrom(
      const Offset(300, 200),
      const Offset(0, -150),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(controller.viewport.origin.dy, greaterThan(100));
    expect(controller.document, same(before));
    expect(controller.selection, isEmpty);
    expect(taps, isEmpty);
    expect(zooming, isEmpty);
  });

  testWidgets('a scroll nearly straight keeps straight, one aslant does not', (
    tester,
  ) async {
    await show(tester);
    await tester.dragFrom(const Offset(300, 400), const Offset(-40, -200));
    await tester.pumpAndSettle();
    expect(controller.viewport.origin.dx, 0);
    expect(controller.viewport.origin.dy, greaterThan(150));

    await tester.dragFrom(const Offset(400, 400), const Offset(-150, -150));
    await tester.pumpAndSettle();
    expect(controller.viewport.origin.dx, greaterThan(100));
  });

  testWidgets('taps, double taps and long presses are told apart', (
    tester,
  ) async {
    await show(tester);
    await tester.tapAt(const Offset(600, 520));
    expect(taps, <Offset>[const Offset(600, 520)]);
    await tester.pump(const Duration(seconds: 1));

    await tester.tapAt(const Offset(200, 120));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(const Offset(203, 121));
    expect(doubles, <Offset>[const Offset(203, 121)]);
    expect(held, isEmpty);
    await tester.pump(const Duration(seconds: 1));

    taps.clear();
    await tester.longPressAt(const Offset(500, 450));
    expect(held, <Offset>[const Offset(500, 450)]);
    expect(taps, isEmpty);
  });

  testWidgets('a press that stops the page coasting is no tap', (tester) async {
    await show(tester);
    await tester.flingFrom(const Offset(300, 500), const Offset(0, -200), 2000);
    await tester.pump(const Duration(milliseconds: 50));
    final moving = controller.viewport.origin.dy;
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.viewport.origin.dy, greaterThan(moving));
    await tester.tapAt(const Offset(300, 300));
    final stopped = controller.viewport.origin.dy;
    await tester.pumpAndSettle();
    expect(controller.viewport.origin.dy, closeTo(stopped, 1));
    expect(taps, isEmpty);
  });

  testWidgets('two fingers zoom, no further out than allowed', (tester) async {
    await show(tester, minZoom: 0.5);
    final one = await tester.startGesture(const Offset(100, 300));
    final two = await tester.startGesture(const Offset(700, 300), pointer: 90);
    for (var i = 0; i < 28; i++) {
      await one.moveBy(const Offset(10, 0));
      await two.moveBy(const Offset(-10, 0));
    }
    await one.up();
    await two.up();
    await tester.pumpAndSettle();
    expect(controller.viewport.zoom, closeTo(0.5, 0.001));
    expect(taps, isEmpty);
    expect(held, isEmpty);
    expect(zooming, <bool>[true, false]);
  });

  testWidgets('the view ends where the page does', (tester) async {
    await show(tester);
    controller.viewport = const CanvasViewport(origin: Offset(9000, 9000));
    expect(controller.viewport.origin, const Offset(1600 - 800, 3300 - 600));
    // Narrower than the view, it lies in the middle of it.
    controller.viewport = const CanvasViewport(zoom: 0.25);
    expect(controller.viewport.origin.dx, -800);
  });

  testWidgets('a mouse held down scrolls it too', (tester) async {
    await show(tester);
    await tester.dragFrom(
      const Offset(300, 300),
      const Offset(0, -120),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(controller.viewport.origin.dy, greaterThan(80));
    expect(controller.selection, isEmpty);
  });
}
