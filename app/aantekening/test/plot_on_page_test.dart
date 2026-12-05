import 'package:aantekening/src/commands/app_command.dart';
import 'package:aantekening/src/commands/shortcuts.dart';
import 'package:aantekening/src/plotter/plotter.dart';
import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_math/aantekening_math.dart';
import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_harness.dart';

void main() {
  late AantekeningStore store;
  late String pageId;
  useTestPage((s, id) {
    store = s;
    pageId = id;
  });

  CanvasController controllerOf(WidgetTester tester) =>
      tester.widget<InfiniteCanvas>(find.byType(InfiniteCanvas)).controller;

  List<PlotElement> plotsOn(WidgetTester tester) => <PlotElement>[
    for (final element in controllerOf(tester).document.elements)
      if (element is PlotElement) element,
  ];

  /// The plotter's first formula, to be typed in.
  final plotterField = find
      .descendant(of: find.byType(Plotter), matching: find.byType(TextField))
      .first;

  Future<void> openPlotter(WidgetTester tester) async {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(InfiniteCanvas)),
    );
    expect(
      container.read(commandHandlersProvider).run(AppCommand.plotter),
      isTrue,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a plot is put on the page, drawn from its formulas', (
    tester,
  ) async {
    await openEditor(tester, store, pageId, size: const Size(1600, 1000));
    await openPlotter(tester);
    await tester.enterText(plotterField, 'y = x^2');
    await tester.pump();
    await tester.tap(find.text('Put on page'));
    await tester.pumpAndSettle();
    // The plotter gone, the plot on the page, picked.
    expect(find.byType(Plotter), findsNothing);
    final plot = plotsOn(tester).single;
    expect(
      plot.plot.entries.single.latex,
      LinearMath.translate('y = x^2').latex,
    );
    expect(controllerOf(tester).selection, <String>{plot.id});
    expect(find.byType(PlotPicture), findsOneWidget);
    // Kept, and read back.
    expect(NoteElement.fromJson(plot.toJson()), isA<PlotElement>());
    expect(
      (NoteElement.fromJson(plot.toJson())! as PlotElement).plot,
      plot.plot,
    );
  });

  testWidgets('a double click opens it in the plotter, which changes it '
      'there, one undo step for it all', (tester) async {
    await openEditor(tester, store, pageId, size: const Size(1600, 1000));
    await openPlotter(tester);
    await tester.enterText(plotterField, 'y = x');
    await tester.pump();
    await tester.tap(find.text('Put on page'));
    await tester.pumpAndSettle();
    final at = tester.getCenter(find.byType(PlotPicture));
    controllerOf(tester).clearSelection();
    await tester.pump();
    await tester.tapAt(at, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(at, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('PLOT ON THE PAGE'), findsOneWidget);
    // Its formula, typeset; clicked, typed in. The click lands on what
    // holds the formula, which takes it, not on the formula's own box.
    final formula = find.descendant(
      of: find.byType(Plotter),
      matching: find.byType(MathView),
    );
    await tester.tap(formula.first, warnIfMissed: false);
    await tester.pump();
    expect(formula, findsNothing);
    await tester.enterText(plotterField, 'y = 2x');
    await tester.pump();
    await tester.enterText(plotterField, 'y = 3x');
    await tester.pump();
    expect(
      plotsOn(tester).single.plot.entries.single.latex,
      LinearMath.translate('y = 3x').latex,
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('PLOT ON THE PAGE'), findsNothing);
    controllerOf(tester).undo();
    await tester.pump();
    expect(
      plotsOn(tester).single.plot.entries.single.latex,
      LinearMath.translate('y = x').latex,
    );
  });

  testWidgets('a plot is put on the page as a picture', (tester) async {
    await openEditor(tester, store, pageId, size: const Size(1600, 1000));
    await openPlotter(tester);
    await tester.enterText(plotterField, 'y = sin x');
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('As picture'));
      // Drawn, encoded and stored off the test's clock.
      for (
        var i = 0;
        i < 50 && find.byType(Plotter).evaluate().isNotEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    final pictures = <ImageElement>[
      for (final element in controllerOf(tester).document.elements)
        if (element is ImageElement) element,
    ];
    expect(pictures, hasLength(1));
    expect(plotsOn(tester), isEmpty);
  });
}
