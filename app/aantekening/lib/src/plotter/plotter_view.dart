part of 'plotter.dart';

/// Zoom in, zoom out and the whole view, over the plot's corner.
class _ZoomControls extends StatelessWidget {
  const _ZoomControls({
    required this.inSpace,
    required this.onIn,
    required this.onOut,
    required this.onWhole,
  });

  /// Whether they zoom a plot in space, whose whole view is its box and
  /// the way it is looked at as they start.
  final bool inSpace;
  final VoidCallback onIn;
  final VoidCallback onOut;
  final VoidCallback onWhole;

  @override
  Widget build(BuildContext context) {
    Widget button(String sign, String tooltip, VoidCallback onPressed) =>
        withTooltip(
          tooltip,
          IconButton(
            onPressed: onPressed,
            style: IconButton.styleFrom(
              minimumSize: const Size.square(34),
              fixedSize: const Size.square(34),
            ),
            icon: Text(
              sign,
              style: const TextStyle(
                fontFamily: Lettering.sans,
                fontSize: Lettering.body,
                height: Lettering.bodyHeight,
                leadingDistribution: Lettering.even,
              ),
            ),
          ),
        );
    return Panel(
      child: ClipRect(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            button('+', 'Zoom in  (Ctrl and scroll)', onIn),
            const SizedBox(width: 34, child: Divider(height: 1)),
            button('−', 'Zoom out', onOut),
            const SizedBox(width: 34, child: Divider(height: 1)),
            button(
              'all',
              inSpace
                  ? 'Whole view: −5 to 5 each way, from the front'
                  : 'Whole view: −10 to 10 across',
              onWhole,
            ),
          ],
        ),
      ),
    );
  }
}

/// What can be typed, as it is typed in Simple: shown over the plot.
class _Notation extends StatelessWidget {
  const _Notation({required this.inSpace});

  final bool inSpace;

  static const List<(String, String)> _space = <(String, String)>[
    ('z = x^2 - y^2', 'a surface over x and y'),
    ('x = y z,  y = sin(x) z', 'over the other two'),
    ('f(x, y) = e^(-x^2-y^2)', 'a function, drawn'),
    ('(cos u sin v, sin u sin v, cos v)', 'a surface in u, v: 0 to 2π'),
    ('(cos t, sin t, t/4)', 'a curve in t: 0 to 2π'),
    ('x^2 + y^2 + z^2 = 4', 'an equation: its surface'),
    ('5cos(x) + 3cos(y) + cos(z) > 7', 'a volume'),
    ('z <= 1 - x^2 - y^2', 'the solid below a surface'),
    ('(1, 2, 3), (0, 0, 0)', 'points'),
    ('v = vec(1, 2, 3)', 'a vector: an arrow'),
    ('u times v,  u * v', 'cross and dot products'),
    ('(1, 0, 0) + t (1, 1, 1)', 'a line'),
    ('vec(1, 1, 1) * (x, y, z) = 1', 'a plane'),
    ('M = mat(1, 0, 0; 0, 2, 0; 0, 0, 1)', 'a matrix: the cube it maps'),
    ('a = 2', 'a slider'),
    ('d/dx, int_a^b, sum_(n=1)^N, {x<0: …}', 'as in the plane'),
  ];

  static const List<(String, String)> _rows = <(String, String)>[
    ('y = x^2 sin x', 'a curve of x'),
    ('x = y^2,  r = 1 + cos θ', 'of y; polar'),
    ('(cos t, sin t)', 'a curve in t'),
    ('x^2 + y^2 = 4', 'an equation'),
    ('y < x^2,  x^2 + y^2 <= 4', 'a region'),
    ('(1, 2), (3, 4)', 'points'),
    ('a = 2', 'a slider'),
    ('f(x) = e^(-x^2)', 'a function'),
    ('v = vec(1, 2),  (1, 2) + t (3, 1)', 'a vector; a line'),
    ('A = mat(1, 2; 3, 4),  A v', 'a matrix: the grid it maps'),
    ('det(A),  A^T,  A^(-1),  A^2,  tr(A)', 'of a matrix'),
    ('eig(A)', 'eigenvalues, and their lines'),
    ('u * v,  u times v,  norm(v)', 'dot, cross, length'),
    ("d/dx x^3,  d^2/dx^2 f(x),  f'(x)", 'derivatives'),
    ('int_0^x t^2 dt,  int_0^oo e^(-t) dt', 'integrals'),
    ('sum_(n=1)^10 n^2,  prod_(n=1)^5 n', 'sums, products'),
    ('{x < 0: -x, x},  x^2 {x > 0}', 'pieces'),
    ('x mod 3,  gcd(a, b),  lcm(a, b)', 'whole numbers'),
    ('nCr(n, k),  nPr(n, k),  n!', 'counting'),
    ('|x|,  floor(x),  round(x),  sign(x)', ''),
    ('ln x,  log_2(x),  exp(x),  sqrt(x),  root(3, x)', ''),
    ('sin, arcsin, sinh, …,  Gamma(x),  erf(x)', ''),
  ];

  @override
  Widget build(BuildContext context) {
    final mono = Lettering.mono;
    return Panel(
      child: Padding(
        padding: const EdgeInsets.all(Sizes.panelPadding),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontSize: Lettering.small),
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            children: <TableRow>[
              for (final (typed, what) in inSpace ? _space : _rows)
                TableRow(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 18, bottom: 4),
                      child: Text(typed, style: TextStyle(fontFamily: mono)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(what, style: Lettering.aside),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
