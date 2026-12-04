import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const start = PlotWindow(xMin: -5, xMax: 5, yMin: -5, yMax: 5);

  /// A plot 400 pixels square, 40 to a unit, telling [windows] where it
  /// is moved to.
  Future<void> show(WidgetTester tester, List<PlotWindow> windows) async {
    const data = PlotData(window: start);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            height: 400,
            child: PlotView(
              data: data,
              graph: PlotGraph.of(data),
              onWindow: windows.add,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('the wheel scrolls it, and it says where once it rests', (
    tester,
  ) async {
    final windows = <PlotWindow>[];
    await show(tester, windows);
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(const Offset(200, 200)));
    // Two small scrolls down, as a touchpad's or a free wheel's: followed
    // at once, and told once.
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 8)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 12)));
    await tester.pump();
    expect(windows, isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    expect(windows, hasLength(1));
    final moved = windows.single;
    // 20 pixels down the plane is half a unit, and nothing zoomed.
    expect(moved.yMin, closeTo(-5.5, 1e-9));
    expect(moved.yMax, closeTo(4.5, 1e-9));
    expect(moved.xMin, -5);
    expect(moved.width, 10);
  });

  testWidgets('Ctrl and the wheel zoom about the pointer, gliding', (
    tester,
  ) async {
    final windows = <PlotWindow>[];
    await show(tester, windows);
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    const at = Offset(100, 300);
    await tester.sendEventToBinding(mouse.hover(at));
    await simulateKeyDownEvent(LogicalKeyboardKey.controlLeft);
    // A notch towards the page: in.
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -50)));
    await tester.pumpAndSettle();
    await simulateKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 300));
    final zoomed = windows.last;
    expect(zoomed.width, lessThan(10));
    // What was under the pointer is still under it: x −2.5, y −2.5.
    final frame = PlotFrame(zoomed, 400, 400);
    expect(frame.planeX(at.dx), closeTo(-2.5, 1e-9));
    expect(frame.planeY(at.dy), closeTo(-2.5, 1e-9));
  });

  testWidgets('two fingers on a touchpad move it as far as they go, once', (
    tester,
  ) async {
    final windows = <PlotWindow>[];
    await show(tester, windows);
    final pad = TestPointer(2, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pad.panZoomStart(const Offset(200, 200)));
    // The platform's running totals.
    await tester.sendEventToBinding(
      pad.panZoomUpdate(const Offset(200, 200), pan: const Offset(0, 20)),
    );
    await tester.sendEventToBinding(
      pad.panZoomUpdate(const Offset(200, 200), pan: const Offset(0, 40)),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.sendEventToBinding(pad.panZoomEnd());
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    // 40 pixels with the fingers: a unit, the plane brought down with them.
    expect(windows.last.yMin, closeTo(-4, 1e-9));
    expect(windows.last.width, 10);
  });
}
