import 'dart:math' as math;

import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/plotter/plotter.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_math/aantekening_math.dart';
import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// The plotter opened in a window large enough for it, over [saved]
  /// preferences.
  Future<ProviderContainer> openPlotter(
    WidgetTester tester, [
    Map<String, Object?> saved = const <String, Object?>{},
  ]) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final preferences = Preferences.inMemory(Map<String, Object?>.of(saved));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [preferencesProvider.overrideWith((_) => preferences)],
        child: MaterialApp(
          theme: AppTheme.chalk(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPlotter(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(Plotter)));
  }

  testWidgets('a formula typed is kept as LaTeX and drawn', (tester) async {
    final container = await openPlotter(tester);
    expect(find.byType(PlotView), findsOneWidget);
    // The first row has the keys as the plotter opens.
    await tester.enterText(find.byType(TextField).first, 'y = x^2');
    await tester.pump();
    final data = container.read(plotterProvider);
    expect(data.entries.single.latex, LinearMath.translate('y = x^2').latex);
    final view = tester.widget<PlotView>(find.byType(PlotView));
    expect(view.graph.items.single.kind, PlotKind.graphOfX);
  });

  testWidgets('Enter adds a row, which has the keys', (tester) async {
    final container = await openPlotter(tester);
    await tester.enterText(find.byType(TextField).first, 'sin x');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(container.read(plotterProvider).entries, hasLength(2));
    // The first typeset again, the second typed in.
    final fields = find.byType(TextField, skipOffstage: false);
    expect(fields, findsNWidgets(2));
    final second = tester.widget<TextField>(fields.at(1));
    expect(second.focusNode!.hasFocus, isTrue);
  });

  testWidgets('a name nothing sets is offered as a slider, which moves the '
      'plot', (tester) async {
    final container = await openPlotter(tester);
    await tester.enterText(find.byType(TextField).first, 'y = a x');
    await tester.pump();
    expect(find.text('Sliders:'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'a'));
    await tester.pumpAndSettle();
    final entries = container.read(plotterProvider).entries;
    expect(entries.map((entry) => entry.latex).last, 'a=1');
    expect(entries, hasLength(2));
    expect(find.text('Sliders:'), findsNothing);
    // Its colour is another.
    expect(entries[1].color, isNot(entries[0].color));
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('the plot is there again the next time', (tester) async {
    await openPlotter(tester, <String, Object?>{
      'plotter.plot': const PlotData(
        entries: <PlotEntry>[PlotEntry(latex: r'\cos x', color: 0xFFC0392B)],
      ).toJson(),
    });
    expect(
      tester
          .widget<TextField>(find.byType(TextField, skipOffstage: false).first)
          .controller!
          .text,
      'cos x',
    );
  });

  testWidgets('a formula that is a number shows what it is', (tester) async {
    await openPlotter(tester, <String, Object?>{
      'plotter.plot': const PlotData(
        entries: <PlotEntry>[
          PlotEntry(latex: 'f(x)=x^2', color: 0xFF2D70B3),
          PlotEntry(latex: r'\int_3^6 f(x) d x', color: 0xFFC0392B),
        ],
      ).toJson(),
    });
    expect(find.text('= 63'), findsOneWidget);
  });

  testWidgets('a formula is typeset until it is clicked, and again once '
      'it is left', (tester) async {
    await openPlotter(tester, <String, Object?>{
      'plotter.plot': const PlotData(
        entries: <PlotEntry>[PlotEntry(latex: 'y=x^{2}', color: 0xFF2D70B3)],
      ).toJson(),
    });
    // Typeset, large and in full, as a formula set apart is; nothing to
    // type in.
    final view = tester.widget<MathView>(find.byType(MathView));
    expect(view.textStyle!.fontSize, greaterThanOrEqualTo(20));
    expect(view.displayStyle, isTrue);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byType(MathView));
    await tester.pump();
    expect(find.byType(MathView), findsNothing);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'y = x^2');
    expect(field.decoration!.hintText, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byType(MathView), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('3D is a plot of its own, and 2D is as it was left', (
    tester,
  ) async {
    final container = await openPlotter(tester, <String, Object?>{
      'plotter.plot': const PlotData(
        entries: <PlotEntry>[PlotEntry(latex: 'y=x', color: 0xFF2D70B3)],
      ).toJson(),
    });
    expect(find.byType(PlotView), findsOneWidget);
    await tester.tap(find.text('3D'));
    await tester.pumpAndSettle();
    expect(find.byType(SpaceView), findsOneWidget);
    expect(find.byType(PlotView), findsNothing);
    // An empty plot in space, its formula typed at once.
    expect(container.read(plotterProvider).inSpace, isTrue);
    await tester.enterText(find.byType(TextField).first, 'z = x y');
    await tester.pump();
    final view = tester.widget<SpaceView>(find.byType(SpaceView));
    expect(view.graph.items.single.kind, PlotKind.surface);
    await tester.tap(find.text('2D'));
    await tester.pumpAndSettle();
    expect(container.read(plotterProvider).entries.single.latex, 'y=x');
    // Drawn as soon as it is shown again, not once the plotter is opened
    // again.
    expect(
      tester.widget<PlotView>(find.byType(PlotView)).graph.items.single.kind,
      PlotKind.graphOfX,
    );
    await tester.tap(find.text('3D'));
    await tester.pumpAndSettle();
    expect(
      container.read(plotterProvider).entries.single.latex,
      LinearMath.translate('z = x y').latex,
    );
    expect(
      tester.widget<SpaceView>(find.byType(SpaceView)).graph.items.single.kind,
      PlotKind.surface,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a matrix worked out is shown typeset, one written out is '
      'not', (tester) async {
    String latex(String simple) => LinearMath.translate(simple).latex;
    await openPlotter(tester, <String, Object?>{
      'plotter.plot': PlotData(
        entries: <PlotEntry>[
          PlotEntry(latex: latex('A = mat(1, 2; 3, 4)'), color: 0xFF2D70B3),
          PlotEntry(latex: latex('A^(-1)'), color: 0xFFC0392B),
          PlotEntry(latex: latex('eig(mat(2, 1; 1, 2))'), color: 0xFF2E8B57),
        ],
      ).toJson(),
    });
    final view = tester.widget<PlotView>(find.byType(PlotView));
    expect(view.graph.items.map((item) => item.kind), <PlotKind>[
      PlotKind.matrix,
      PlotKind.matrix,
      PlotKind.eigen,
    ]);
    final shown = <String>[
      for (final math in tester.widgetList<MathView>(find.byType(MathView)))
        math.source,
    ];
    expect(shown.where((source) => source.startsWith('= ')), <String>[
      r'= \begin{pmatrix} -2 & 1 \\ 1.5 & -0.5 \end{pmatrix}',
      r'= \lambda = 3,\ 1',
    ]);
    expect(tester.takeException(), isNull);
  });

  test('numbers are written as LaTeX as they are shown', () {
    expect(plotLatexNumber(-0.25), '-0.25');
    expect(plotLatexNumber(6.02e23), r'6.02 \cdot 10^{23}');
    expect(
      plotMatrixLatex(<List<double>>[
        <double>[1],
        <double>[2],
      ]),
      r'\begin{pmatrix} 1 \\ 2 \end{pmatrix}',
    );
  });

  test('results are written to seven digits', () {
    expect(plotResult(62.99999999999987), '63');
    expect(plotResult(math.pi), '3.141593');
    expect(plotResult(-0.25), '−0.25');
    expect(plotResult(6.02e23), '6.02·10^23');
    expect(plotResult(double.nan), 'undefined');
  });

  test('numbers are written short', () {
    expect(plotNumber(2), '2');
    expect(plotNumber(-0.5), '-0.5');
    expect(plotNumber(1.239), '1.24');
    expect(plotNumber(-0.001), '0');
  });
}
