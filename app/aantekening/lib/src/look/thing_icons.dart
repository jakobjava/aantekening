/// The icons beside things in lists — a notebook, a section, a page, a chat,
/// a file by its kind — to find them by, drawn in lines on a square of 16
/// (grondwet 7).
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/widgets.dart';

import 'palette.dart';
import 'thing.dart';
import 'tones.dart';

export 'thing.dart';

/// The colour a notebook is told apart by: its own, or one that stays the
/// same for it.
Color notebookColour(Notebook notebook) {
  if (notebook.color case final own?) return Color(own);
  final sum = notebook.id.codeUnits.fold(0, (sum, unit) => sum * 31 + unit);
  return Palette.things[(sum & 0xFFFFFF) % Palette.things.length];
}

/// The icon of [thing] in a column of its own, before its name in a list:
/// the name begins at the same place in every row of a level.
class ThingIcon extends StatelessWidget {
  const ThingIcon(this.thing, {this.colour, super.key}) : _empty = false;

  /// The column without an icon, for a row of something that has none among
  /// rows that have.
  const ThingIcon.none({super.key})
    : thing = Thing.page,
      colour = null,
      _empty = true;

  final Thing thing;

  /// In place of the one its kind has: a notebook's own.
  final Color? colour;
  final bool _empty;

  /// The colour of its kind: a PDF and a chat are found among pages by it.
  static Color _of(Thing thing) => switch (thing) {
    Thing.pdf => Palette.red,
    Thing.chat => Palette.blue,
    _ => Palette.quiet,
  };

  @override
  Widget build(BuildContext context) {
    final touched = context.tones.touched;
    final side = touched ? Sizes.touchIcon : Sizes.icon;
    return SizedBox(
      width: touched ? Sizes.touchIconRoom : Sizes.iconRoom,
      height: side,
      child: _empty
          ? null
          : Align(
              alignment: Alignment.centerLeft,
              child: CustomPaint(
                size: Size.square(side),
                painter: _Drawn(thing, colour ?? _of(thing)),
              ),
            ),
    );
  }
}

class _Drawn extends CustomPainter {
  const _Drawn(this.thing, this.colour);

  final Thing thing;
  final Color colour;

  /// Lines through points on the square of 16, for what is inside a sheet.
  static const Map<Thing, List<List<Offset>>> _within =
      <Thing, List<List<Offset>>>{
        Thing.page: <List<Offset>>[
          <Offset>[Offset(6.3, 8.2), Offset(10.7, 8.2)],
          <Offset>[Offset(6.3, 10.9), Offset(10.7, 10.9)],
        ],
        Thing.pdf: <List<Offset>>[
          <Offset>[Offset(6.2, 11.8), Offset(8.5, 7.4), Offset(10.8, 11.8)],
          <Offset>[Offset(7.2, 10.3), Offset(9.8, 10.3)],
        ],
        Thing.markdown: <List<Offset>>[
          <Offset>[
            Offset(6.2, 11.6),
            Offset(6.2, 8.2),
            Offset(8.5, 10.4),
            Offset(10.8, 8.2),
            Offset(10.8, 11.6),
          ],
        ],
        Thing.latex: <List<Offset>>[
          <Offset>[
            Offset(10.4, 8),
            Offset(6.6, 8),
            Offset(8.7, 9.9),
            Offset(6.6, 11.8),
            Offset(10.4, 11.8),
          ],
        ],
        Thing.web: <List<Offset>>[
          <Offset>[Offset(7.3, 8), Offset(5.9, 9.9), Offset(7.3, 11.8)],
          <Offset>[Offset(9.7, 8), Offset(11.1, 9.9), Offset(9.7, 11.8)],
        ],
        Thing.document: <List<Offset>>[
          <Offset>[Offset(6.3, 7.6), Offset(10.7, 7.6)],
          <Offset>[Offset(6.3, 9.7), Offset(10.7, 9.7)],
          <Offset>[Offset(6.3, 11.8), Offset(9, 11.8)],
        ],
        Thing.spreadsheet: <List<Offset>>[
          <Offset>[Offset(6, 9.7), Offset(11, 9.7)],
          <Offset>[Offset(8.5, 7.4), Offset(8.5, 12)],
        ],
        Thing.archive: <List<Offset>>[
          <Offset>[Offset(8.5, 7), Offset(8.5, 7.1)],
          <Offset>[Offset(8.5, 9.4), Offset(8.5, 9.5)],
          <Offset>[Offset(8.5, 11.8), Offset(8.5, 11.9)],
        ],
        Thing.otherFile: <List<Offset>>[],
      };

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 16;
    final line = Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void draw(List<Offset> points, {bool close = false}) =>
        canvas.drawPath(Path()..addPolygon(points, close), line);
    canvas
      ..save()
      ..scale(scale);
    switch (thing) {
      case Thing.notebook:
        canvas.drawRRect(
          RRect.fromLTRBR(3, 3, 13, 13, const Radius.circular(3)),
          Paint()..color = colour,
        );
      case Thing.section:
        draw(const <Offset>[
          Offset(2, 12.8),
          Offset(2, 3.6),
          Offset(6.2, 3.6),
          Offset(7.8, 5.4),
          Offset(14, 5.4),
          Offset(14, 12.8),
        ], close: true);
      case Thing.chat:
        draw(const <Offset>[
          Offset(2.5, 3),
          Offset(13.5, 3),
          Offset(13.5, 10.5),
          Offset(7, 10.5),
          Offset(4, 13.3),
          Offset(4, 10.5),
          Offset(2.5, 10.5),
        ], close: true);
      case Thing.picture:
        _frame(canvas, line);
        draw(const <Offset>[
          Offset(2.5, 11),
          Offset(6, 7.6),
          Offset(9, 10.4),
          Offset(10.8, 8.8),
          Offset(13.5, 11.2),
        ]);
      case Thing.slides:
        _frame(canvas, line);
        draw(const <Offset>[Offset(5, 6.4), Offset(11, 6.4)]);
        draw(const <Offset>[Offset(5, 9.4), Offset(9, 9.4)]);
      case Thing.film:
        _frame(canvas, line);
        draw(const <Offset>[
          Offset(6.8, 5.8),
          Offset(10, 8),
          Offset(6.8, 10.2),
        ], close: true);
      case Thing.sound:
        for (final (x, half) in <(double, double)>[
          (3, 1.5),
          (6.3, 4),
          (9.6, 5.5),
          (12.9, 2.5),
        ]) {
          draw(<Offset>[Offset(x, 8 - half), Offset(x, 8 + half)]);
        }
      case _:
        draw(const <Offset>[
          Offset(3.8, 2),
          Offset(9.6, 2),
          Offset(13.2, 5.6),
          Offset(13.2, 14),
          Offset(3.8, 14),
        ], close: true);
        _within[thing]?.forEach(draw);
    }
    canvas.restore();
  }

  static void _frame(Canvas canvas, Paint line) => canvas.drawRRect(
    RRect.fromLTRBR(2, 3, 14, 13, const Radius.circular(1.5)),
    line,
  );

  @override
  bool shouldRepaint(_Drawn old) => old.thing != thing || old.colour != colour;
}
