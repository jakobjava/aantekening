/// The icons of what the app can do — draw, search, open the graph — drawn in
/// lines on a square of 16, as those of things are (grondwet 7).
library;

import 'package:flutter/widgets.dart';

import 'palette.dart';

/// An icon: the path it is drawn along, as SVG writes one, and the circles in
/// it, each its middle and how far round.
enum LineIcon {
  pages('M2 3h3.5v10H2zM6.5 3H10v10H6.5zM11 3h3v10h-3z'),
  recent('M8 4.5V8l2.5 1.5', <(double, double, double)>[(8, 8, 6)]),
  find('M10.5 10.5L14 14', <(double, double, double)>[(7, 7, 4.5)]),
  tabs('M2 5h12v8H2zM4 5V3h4v2'),
  before('M6 4L2.5 7.5 6 11M2.5 7.5H10q3.5 0 3.5 3.5'),
  text('M3 4V3h10v1M8 3v10M6 13h4'),
  draw('M3 13l.8-3L11 2.8l2.2 2.2L6 12.2z'),
  highlighter('M4 10l5.5-7L13.5 6 8 13H4zM2.5 15h10.5'),
  eraser('M5.5 13L2.5 9.8 9 3.3l4.8 4.8L9 13zM5.8 6.5l4.8 4.8'),
  shapes('M2 7h7.5v7H2z', <(double, double, double)>[(10.2, 5.8, 3.8)]),
  lasso(
    'M8 2.5c4 0 5.8 1.7 5.8 4c0 2.3-1.8 4-5.8 4c-4 0-5.8-1.7-5.8-4c0-2.3 1.8-4 5.8-4z'
    'M5.2 10.3c-1 1.4.1 2.2-1.4 3.7',
  ),
  math('M12.5 3H4l4 5-4 5h8.5'),
  insert('M2.5 3h11v10h-11zM8 5.5v5M5.5 8h5'),
  sheets('M5 2.5h8v9H5zM3 5v9h8'),
  tags('M2.5 2.5H8l5.5 5.5L8 13.5 2.5 8zM5.3 5.3v.01'),
  view(
    'M1.5 8C4 3.5 12 3.5 14.5 8 12 12.5 4 12.5 1.5 8z',
    <(double, double, double)>[(8, 8, 2)],
  ),
  graph('M6 4.5l4 1M4.6 6l1.4 4.6M10.8 7.6L8 11', <(double, double, double)>[
    (4, 4, 2),
    (12, 6, 2),
    (6.5, 12.5, 2),
  ]),
  chat('M2.5 3h11v7.5H8L5 13v-2.5H2.5z'),
  window('M2 3h12v10H2zM8 3v10'),
  add('M3.5 1.5h6l3 3v10h-9zM8 6v5M5.5 8.5h5'),
  bin('M3 4.5h10M6 4.5V3h4v1.5M4.5 4.5l.6 8.5h5.8l.6-8.5'),
  settings('M2 5h7M12 5h2M2 11h2M7 11h7', <(double, double, double)>[
    (10.5, 5, 1.5),
    (5.5, 11, 1.5),
  ]),
  keys('M1.5 4h13v8h-13zM4 6.5v.01M6.7 6.5v.01M9.3 6.5v.01M12 6.5v.01M5 9.5h6'),
  spelling('M2 10.5L4.6 3.5h.8L8 10.5M3 8h4M8.5 11.5l2 2 4-4.5'),
  about('M8 7.5v3.7M8 5v.01', <(double, double, double)>[(8, 8, 6)]),
  changes('M3 4h7M3 8h4M3 12h3M9 12.5l.5-2 4-4 1.5 1.5-4 4z'),
  contents('M5.5 4h8M7.5 8h6M7.5 12h6M2.5 4v.01M4.5 8v.01M4.5 12v.01'),
  on('M6 3.5L10.5 8 6 12.5'),
  down('M3.5 6L8 10.5 12.5 6');

  const LineIcon(
    this.path, [
    this.circles = const <(double, double, double)>[],
  ]);

  final String path;
  final List<(double, double, double)> circles;

  /// What each is drawn along, worked out once.
  static final Map<LineIcon, Path> _drawn = <LineIcon, Path>{};

  Path get _path => _drawn[this] ??= circles.fold(
    linePath(path),
    (path, circle) => path
      ..addOval(
        Rect.fromCircle(
          center: Offset(circle.$1, circle.$2),
          radius: circle.$3,
        ),
      ),
  );
}

/// [icon], in [colour], [size] across.
class LineIconView extends StatelessWidget {
  const LineIconView(
    this.icon, {
    this.colour = Palette.text,
    this.size = Sizes.icon,
    super.key,
  });

  final LineIcon icon;
  final Color colour;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: LinePainter(icon._path, colour, square: 16, width: 1.3),
  );
}

/// [path], drawn on a square [square] across, as a line [width] of it wide.
class LinePainter extends CustomPainter {
  const LinePainter(
    this.path,
    this.colour, {
    required this.square,
    required this.width,
  });

  final Path path;
  final Color colour;
  final double square;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.shortestSide / square)
      ..drawPath(
        path,
        Paint()
          ..color = colour
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(LinePainter old) =>
      old.path != path || old.colour != colour || old.width != width;
}

final RegExp _part = RegExp(r'[a-zA-Z]|-?(?:\d+\.?\d*|\.\d+)');

/// The path [written] describes, as SVG writes one: lines, curves and closing,
/// a small letter counting from where the last ended.
Path linePath(String written) {
  final parts = <String>[
    for (final match in _part.allMatches(written)) match.group(0)!,
  ];
  final path = Path();
  var x = 0.0;
  var y = 0.0;
  var startX = 0.0;
  var startY = 0.0;
  var command = 'M';
  var i = 0;
  double next() => double.parse(parts[i++]);
  while (i < parts.length) {
    final letter = parts[i].codeUnitAt(0) >= 0x41;
    if (letter) command = parts[i++];
    final near = command == command.toLowerCase();
    final (fromX, fromY) = near ? (x, y) : (0.0, 0.0);
    switch (command.toUpperCase()) {
      case 'M':
        x = startX = fromX + next();
        y = startY = fromY + next();
        path.moveTo(x, y);
        // More points after the first are lines.
        command = near ? 'l' : 'L';
      case 'L':
        x = fromX + next();
        y = fromY + next();
        path.lineTo(x, y);
      case 'H':
        x = fromX + next();
        path.lineTo(x, y);
      case 'V':
        y = fromY + next();
        path.lineTo(x, y);
      case 'Q':
        final (a, b) = (fromX + next(), fromY + next());
        x = fromX + next();
        y = fromY + next();
        path.quadraticBezierTo(a, b, x, y);
      case 'C':
        final (a, b) = (fromX + next(), fromY + next());
        final (c, d) = (fromX + next(), fromY + next());
        x = fromX + next();
        y = fromY + next();
        path.cubicTo(a, b, c, d, x, y);
      case 'Z':
        path.close();
        x = startX;
        y = startY;
      case _:
        throw FormatException('No line is drawn by $command', written);
    }
  }
  return path;
}
