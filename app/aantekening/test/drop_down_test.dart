// A drop-down: what is chosen on a button, the rest in a panel at it, gone
// through with the pointer and with the keys.

import 'package:aantekening/src/look/controls.dart';
import 'package:aantekening/src/look/marks.dart';
import 'package:aantekening/src/look/panel.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Shows a drop-down of [choices] at [at] of the window, and what is chosen
  /// on it.
  Future<ValueNotifier<String>> show(
    WidgetTester tester,
    List<String> choices, {
    Alignment at = Alignment.center,
    String Function(String choice)? foundBy,
  }) async {
    final chosen = ValueNotifier<String>(choices[1]);
    addTearDown(chosen.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.desk(),
        home: Scaffold(
          body: Align(
            alignment: at,
            child: ValueListenableBuilder<String>(
              valueListenable: chosen,
              builder: (context, selected, _) => DropDown<String>(
                name: 'Colour',
                choices: choices,
                selected: selected,
                foundBy: foundBy,
                onSelected: (choice) => chosen.value = choice,
              ),
            ),
          ),
        ),
      ),
    );
    return chosen;
  }

  const few = <String>['Red', 'Green', 'Ultramarine blue'];
  final many = <String>[for (var i = 0; i < 40; i++) 'Shade $i'];

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
  }

  testWidgets('shows what is chosen, and the rest once pressed, a tick at '
      'the one chosen', (tester) async {
    final chosen = await show(tester, few);
    expect(find.text('Green'), findsOneWidget);
    expect(find.text('Red'), findsNothing);

    await open(tester);
    expect(find.text('Red'), findsOneWidget);
    expect(find.text('Ultramarine blue'), findsOneWidget);
    final panel = find.byType(Panel);
    final tick = find.descendant(
      of: panel,
      matching: find.byWidgetPredicate(
        (widget) => widget is Mark && widget.shape == MarkShape.check,
      ),
    );
    final row = find.descendant(of: panel, matching: find.text('Green'));
    expect(tester.getCenter(tick).dy, tester.getCenter(row).dy);
    // At the right end of its row, whatever is written in it.
    expect(tester.getRect(panel).right - tester.getRect(tick).right, 16);

    await tester.tap(find.text('Red'));
    await tester.pumpAndSettle();
    expect(chosen.value, 'Red');
    expect(find.byType(Panel), findsNothing);
  });

  testWidgets('is as wide whatever is chosen', (tester) async {
    final chosen = await show(tester, few);
    final width = tester.getSize(find.byType(TextButton)).width;
    for (final choice in few) {
      chosen.value = choice;
      await tester.pump();
      expect(tester.getSize(find.byType(TextButton)).width, width);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('opens with its words under those on the button, and above it '
      'where there is no room beneath', (tester) async {
    await show(tester, few);
    await open(tester);
    final words = find.text('Green');
    expect(
      tester.getTopLeft(words.last).dx,
      closeTo(tester.getTopLeft(words.first).dx, 0.5),
    );
    expect(
      tester.getRect(find.byType(Panel)).top,
      greaterThan(tester.getRect(find.byType(TextButton)).bottom),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Panel), findsNothing, reason: 'Esc');

    await show(tester, few, at: Alignment.bottomRight);
    await open(tester);
    final panel = tester.getRect(find.byType(Panel));
    expect(panel.bottom, lessThan(tester.getRect(find.byType(TextButton)).top));
    expect(panel.right, lessThanOrEqualTo(800), reason: 'within the window');
  });

  testWidgets('is gone through with the keys, and left by a press beside it', (
    tester,
  ) async {
    final chosen = await show(tester, few);
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(chosen.value, 'Ultramarine blue', reason: 'no further than its end');

    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(Panel), findsNothing);
    expect(chosen.value, 'Ultramarine blue', reason: 'nothing was taken');
  });

  testWidgets('many are found by typing, the one chosen in view', (
    tester,
  ) async {
    final chosen = await show(
      tester,
      many,
      foundBy: (choice) => choice == 'Shade 7' ? 'seven' : '',
    );
    chosen.value = 'Shade 33';
    await tester.pump();
    await open(tester);
    expect(find.text('Shade 33'), findsNWidgets(2));

    await tester.enterText(find.byType(TextField), 'seven');
    await tester.pumpAndSettle();
    expect(find.text('Shade 33'), findsOneWidget, reason: 'on the button');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(chosen.value, 'Shade 7');
  });
}
