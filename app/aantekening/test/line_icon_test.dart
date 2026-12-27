/// The icons drawn in lines: each can be read, and is drawn where it says.
library;

import 'package:aantekening/src/look/line_icon.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a path goes where it is written to, from the corner or from where '
      'the last part ended', () {
    expect(
      linePath('M2 3L10 3V9H2Z').getBounds(),
      const Rect.fromLTRB(2, 3, 10, 9),
    );
    expect(
      linePath('m2 3l8 0v6h-8z').getBounds(),
      const Rect.fromLTRB(2, 3, 10, 9),
    );
    // More points after the first of a move are lines.
    expect(
      linePath('M1 1 5 1 5 7').getBounds(),
      const Rect.fromLTRB(1, 1, 5, 7),
    );
    // Written close together, as icons are.
    expect(
      linePath('M.5.5l4-.25').getBounds(),
      const Rect.fromLTRB(0.5, 0.25, 4.5, 0.5),
    );
    // After closing, a small letter counts from where the shape began.
    expect(
      linePath('M4 4h4v4zm2 0h6').getBounds(),
      const Rect.fromLTRB(4, 4, 12, 8),
    );
    expect(() => linePath('M0 0A1 1 0 0 1 2 2'), throwsFormatException);
  });

  testWidgets('every icon can be drawn', (tester) async {
    for (final icon in LineIcon.values) {
      await tester.pumpWidget(Center(child: LineIconView(icon)));
      expect(tester.takeException(), isNull, reason: icon.name);
    }
  });
}
