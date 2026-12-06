/// Vectors and matrices in a plot's formulas: compiled into a formula for
/// each of their numbers, so that they are worked out — with sliders, with
/// t — as every other formula is, and their determinants, inverses and
/// products are formulas too.
library;

import 'dart:math' as math;

import 'package:aantekening_math/aantekening_math.dart';

import 'compiler.dart';
import 'derivative.dart';
import 'expression.dart';

/// What a formula with vectors or matrices in it works out to.
sealed class LinearValue {
  const LinearValue();

  /// Its numbers where the variables have [values]: a number is one row
  /// of one, a vector one column.
  List<List<double>> evaluate(List<double> values);

  /// Whether any of its numbers depends on the variable in [slot].
  bool mentions(int slot);
}

/// A number.
final class ScalarValue extends LinearValue {
  const ScalarValue(this.expr);

  final Expr expr;

  @override
  List<List<double>> evaluate(List<double> values) => <List<double>>[
    <double>[expr.evaluate(values)],
  ];

  @override
  bool mentions(int slot) => expr.mentions((s) => s == slot);
}

/// A vector: its parts, top to bottom.
final class VectorValue extends LinearValue {
  const VectorValue(this.parts);

  final List<Expr> parts;

  int get length => parts.length;

  @override
  List<List<double>> evaluate(List<double> values) => <List<double>>[
    for (final part in parts) <double>[part.evaluate(values)],
  ];

  @override
  bool mentions(int slot) =>
      parts.any((part) => part.mentions((s) => s == slot));
}

/// A matrix: its rows, each as long.
final class MatrixValue extends LinearValue {
  const MatrixValue(this.rows);

  final List<List<Expr>> rows;

  int get height => rows.length;
  int get width => rows.first.length;
  bool get isSquare => height == width;

  /// Its column [j].
  List<Expr> column(int j) => <Expr>[for (final row in rows) row[j]];

  @override
  List<List<double>> evaluate(List<double> values) => <List<double>>[
    for (final row in rows)
      <double>[for (final cell in row) cell.evaluate(values)],
  ];

  @override
  bool mentions(int slot) =>
      rows.any((row) => row.any((cell) => cell.mentions((s) => s == slot)));
}

/// The operators that take a matrix: `\det`, `\operatorname{tr}`, and
/// `\operatorname{eig}`, whose values are found by number, not by formula.
const String detLatex = r'\det';
const String traceLatex = r'\operatorname{tr}';
const String eigLatex = r'\operatorname{eig}';

/// Whether [node] is a matrix — not cases, nor an aligned list, which
/// are written as one.
bool isMatrix(MathNode node) =>
    node is MatrixNode &&
    _matrixEnvironments.contains(node.environment.replaceAll('*', ''));

const Set<String> _matrixEnvironments = <String>{
  'matrix',
  'pmatrix',
  'bmatrix',
  'Bmatrix',
  'vmatrix',
  'Vmatrix',
  'smallmatrix',
};

bool _isOperator(MathNode node, String latex) =>
    node is SymbolNode && node.latex == latex;

bool _isLinearOperator(MathNode node) =>
    _isOperator(node, detLatex) ||
    _isOperator(node, traceLatex) ||
    _isOperator(node, eigLatex);

/// What a fenced list is when it follows [before]: the arguments of a
/// function — `\gcd(a, b)`, `f(1, 2)` — rather than a vector.
bool _takesArguments(MathNode before, bool Function(String name) isFunction) {
  if (before is SymbolNode || before is CommandNode) {
    return !_isLinearOperator(before);
  }
  if (before is ScriptNode && before.base is SymbolNode) return true;
  final name = nameOf(before);
  return name != null && isFunction(name);
}

/// Whether [node] has vectors or matrices in it: a matrix, a vector
/// written `(1, 2)` among other things, a name that stands for one, or an
/// operator of matrices.
bool involvesLinear(
  MathNode node, {
  required bool Function(String name) isLinear,
  required bool Function(String name) isFunction,
}) {
  bool walk(MathNode node) {
    switch (node) {
      case MatrixNode() when isMatrix(node):
        return true;
      case MatrixNode(:final rows):
        return rows.any((row) => row.any(walk));
      case SymbolNode() when _isLinearOperator(node):
        return true;
      case VariableNode() || SymbolNode():
        final name = nameOf(node);
        return name != null && isLinear(name);
      case FencedNode(left: '(', child: ListNode()):
        return true;
      case ApplicationNode(:final function, :final argument):
        if (_isLinearOperator(function)) return true;
        if (walk(function)) return true;
        if (argument case FencedNode(child: ListNode(:final items))
            when _takesArguments(function, isFunction)) {
          return items.any(walk);
        }
        return walk(argument);
      case SequenceNode(:final children):
        for (var i = 0; i < children.length; i++) {
          final child = children[i];
          if (child case FencedNode(child: ListNode(:final items))
              when i > 0 && _takesArguments(children[i - 1], isFunction)) {
            if (items.any(walk)) return true;
            continue;
          }
          if (walk(child)) return true;
        }
        return false;
      case ScriptNode(:final base, :final subscript, :final superscript):
        final name = nameOf(node);
        if (name != null && isLinear(name)) return true;
        return walk(base) ||
            (subscript != null && nameOf(node) == null && walk(subscript)) ||
            (superscript != null && walk(superscript));
      case BinaryNode(:final left, :final right):
        return walk(left) || walk(right);
      case UnaryNode(:final operand):
        return walk(operand);
      case FractionNode(:final numerator, :final denominator):
        return walk(numerator) || walk(denominator);
      case FencedNode(:final child):
        return walk(child);
      case GroupNode(:final child):
        return walk(child);
      case AccentNode(:final operand):
        return walk(operand);
      case ListNode(:final items):
        return items.any(walk);
      default:
        return false;
    }
  }

  return walk(node);
}

/// Compiles formulas with vectors and matrices in them, their numbers
/// compiled in [scope].
final class LinearCompiler {
  LinearCompiler(this.scope, {required this.lookup});

  final Scope scope;

  /// The vector, matrix or number a name stands for, if it stands for one.
  final LinearValue? Function(String name) lookup;

  /// The largest matrix whose determinant and inverse are worked out.
  static const int largest = 4;

  /// [node] compiled, or a [PlotError] thrown.
  LinearValue compile(MathNode node) {
    // Numbers alone, as the scalar compiler reads them.
    if (!_linearIn(node)) {
      return ScalarValue(Compiler(scope).compileParts(node));
    }
    switch (node) {
      case MatrixNode(:final rows, :final environment) when isMatrix(node):
        if (rows.isEmpty || rows.first.isEmpty) {
          throw const PlotError('A matrix has numbers in it.');
        }
        final width = rows.first.length;
        if (rows.any((row) => row.length != width)) {
          throw const PlotError('Each row of a matrix is as long.');
        }
        final cells = <List<Expr>>[
          for (final row in rows) <Expr>[for (final cell in row) _number(cell)],
        ];
        // Between bars, its determinant.
        if (environment.startsWith('vmatrix')) {
          if (cells.length != width) {
            throw const PlotError('Only a square matrix has a determinant.');
          }
          return ScalarValue(_det(MatrixValue(cells)));
        }
        if (width == 1) return VectorValue(<Expr>[for (final c in cells) c[0]]);
        if (cells.length == 1) return VectorValue(cells.single);
        return MatrixValue(cells);
      case FencedNode(left: '(', child: ListNode(:final items)):
        return VectorValue(<Expr>[for (final item in items) _number(item)]);
      case FencedNode(left: '(' || '[', :final child):
        return compile(child);
      case FencedNode(:final left, :final child)
          when left.contains('lvert') || left == '|':
        return switch (compile(child)) {
          final ScalarValue s => ScalarValue(op1(Fn1.abs, s.expr)),
          final VectorValue v => ScalarValue(_norm(v.parts)),
          final MatrixValue m => ScalarValue(_det(m)),
        };
      case FencedNode(:final left, :final child) when left.contains('lVert'):
        return switch (compile(child)) {
          final ScalarValue s => ScalarValue(op1(Fn1.abs, s.expr)),
          final VectorValue v => ScalarValue(_norm(v.parts)),
          final MatrixValue m => ScalarValue(
            _norm(<Expr>[for (final row in m.rows) ...row]),
          ),
        };
      case GroupNode(:final child):
        return compile(child);
      case AccentNode(command: r'\vec' || r'\overrightarrow', :final operand):
        return compile(operand);
      case UnaryNode(operatorLatex: '-', :final operand):
        return _scale(compile(operand), const Const(-1));
      case UnaryNode(operatorLatex: '+', :final operand):
        return compile(operand);
      case FractionNode(:final numerator, :final denominator):
        final below = compile(denominator);
        if (below is! ScalarValue) {
          throw const PlotError('A vector or matrix is divided by a number.');
        }
        return _map(compile(numerator), (e) => op2(Fn2.div, e, below.expr));
      case BinaryNode(:final operatorLatex, :final left, :final right):
        return _binary(operatorLatex, left, right);
      case ApplicationNode(:final function, :final argument)
          when _isLinearOperator(function):
        return _operator(function, compile(argument));
      case SequenceNode(:final children):
        return _sequence(children);
      case ScriptNode(:final base, :final superscript?)
          when _named(node) == null:
        return _power(base, superscript, node.subscript);
      default:
        final name = _named(node);
        if (name != null) {
          if (lookup(name) case final value?) return value;
        }
        return ScalarValue(Compiler(scope).compileParts(node));
    }
  }

  /// The name [node] is, if it stands for a vector, matrix or number of
  /// its own.
  String? _named(MathNode node) {
    final name = nameOf(node);
    return name != null && lookup(name) != null ? name : null;
  }

  Expr _number(MathNode node) => switch (compile(node)) {
    ScalarValue(:final expr) => expr,
    _ => throw const PlotError(
      'A vector or matrix has numbers in it, not vectors.',
    ),
  };

  LinearValue _binary(String operator, MathNode left, MathNode right) {
    switch (operator) {
      case '+' || '-':
        final a = compile(left);
        final b = compile(right);
        final fn = operator == '+' ? Fn2.add : Fn2.sub;
        return _elementwise(a, b, fn);
      case r'\cdot' || '.' || '*':
        return _multiply(compile(left), compile(right), dot: true);
      case r'\times':
        return _cross(compile(left), compile(right));
      case '/' || r'\div':
        final below = compile(right);
        if (below is! ScalarValue) {
          throw const PlotError('A vector or matrix is divided by a number.');
        }
        return _map(compile(left), (e) => op2(Fn2.div, e, below.expr));
      default:
        throw PlotError('$operator has no meaning for vectors and matrices.');
    }
  }

  /// The factors of a product: those of numbers alone taken together, so
  /// that `2\sin x` is read as it is anywhere; an operator of matrices
  /// taking what follows it.
  LinearValue _sequence(List<MathNode> children) {
    for (var i = 0; i < children.length; i++) {
      if (_isLinearOperator(children[i])) {
        final after = children.sublist(i + 1);
        if (after.isEmpty) {
          throw const PlotError('det, tr and eig take a matrix.');
        }
        final applied = _operator(
          children[i],
          after.length == 1 ? compile(after.single) : _sequence(after),
        );
        if (i == 0) return applied;
        return _multiply(_sequence(children.sublist(0, i)), applied);
      }
    }
    LinearValue? product;
    final numbers = <MathNode>[];
    void take(LinearValue value) =>
        product = product == null ? value : _multiply(product!, value);
    void flush() {
      if (numbers.isEmpty) return;
      final node = numbers.length == 1
          ? numbers.single
          : SequenceNode(List<MathNode>.of(numbers));
      take(ScalarValue(Compiler(scope).compile(node)));
      numbers.clear();
    }

    for (var i = 0; i < children.length; i++) {
      final child = children[i];
      final arguments =
          child is FencedNode &&
          child.child is ListNode &&
          i > 0 &&
          _takesArguments(children[i - 1], _isFunction);
      if (arguments || !_linearIn(child)) {
        numbers.add(child);
        continue;
      }
      flush();
      take(compile(child));
    }
    flush();
    return product ?? const ScalarValue(Const(1));
  }

  bool _isFunction(String name) => scope.functions.containsKey(name);

  bool _linearIn(MathNode node) => involvesLinear(
    node,
    isLinear: (name) => lookup(name) != null,
    isFunction: _isFunction,
  );

  LinearValue _operator(MathNode operator, LinearValue of) {
    if (_isOperator(operator, eigLatex)) {
      throw const PlotError(
        'eig(A) is a formula of its own: its values are shown beside it.',
      );
    }
    if (of is ScalarValue) return of;
    if (of is! MatrixValue || !of.isSquare) {
      throw const PlotError('det and tr take a square matrix.');
    }
    if (_isOperator(operator, traceLatex)) {
      var sum = of.rows[0][0];
      for (var i = 1; i < of.height; i++) {
        sum = op2(Fn2.add, sum, of.rows[i][i]);
      }
      return ScalarValue(sum);
    }
    return ScalarValue(_det(of));
  }

  /// `A^T`, `A^{-1}`, `A^2`; a number's power as anywhere.
  LinearValue _power(MathNode base, MathNode power, MathNode? subscript) {
    final lowered = subscript == null
        ? base
        : ScriptNode(base, subscript: subscript);
    final value = compile(lowered);
    final transposed =
        (power is VariableNode && power.name == 'T') ||
        (power is SymbolNode && power.latex == r'\top');
    if (value is ScalarValue) {
      if (transposed) return value;
      return ScalarValue(
        op2(Fn2.pow, value.expr, Compiler(scope).compile(power)),
      );
    }
    if (transposed) {
      return switch (value) {
        final MatrixValue m => MatrixValue(<List<Expr>>[
          for (var j = 0; j < m.width; j++) m.column(j),
        ]),
        _ => value,
      };
    }
    final exponent = Compiler(scope).compile(power);
    if (value is! MatrixValue ||
        exponent is! Const ||
        exponent.value != exponent.value.roundToDouble()) {
      throw const PlotError(
        'A matrix is raised to a whole number, T, or −1 for its inverse.',
      );
    }
    if (!value.isSquare) {
      throw const PlotError('Only a square matrix has powers.');
    }
    var n = exponent.value.toInt();
    var matrix = value;
    if (n < 0) {
      matrix = _inverse(value);
      n = -n;
    }
    LinearValue result = _identity(matrix.height);
    for (var k = 0; k < n; k++) {
      result = _multiply(result, matrix);
    }
    return result;
  }

  static MatrixValue _identity(int n) => MatrixValue(<List<Expr>>[
    for (var i = 0; i < n; i++)
      <Expr>[for (var j = 0; j < n; j++) Const(i == j ? 1 : 0)],
  ]);

  static LinearValue _map(LinearValue value, Expr Function(Expr e) f) =>
      switch (value) {
        ScalarValue(:final expr) => ScalarValue(f(expr)),
        VectorValue(:final parts) => VectorValue(<Expr>[
          for (final part in parts) f(part),
        ]),
        MatrixValue(:final rows) => MatrixValue(<List<Expr>>[
          for (final row in rows) <Expr>[for (final cell in row) f(cell)],
        ]),
      };

  static LinearValue _scale(LinearValue value, Expr by) =>
      _map(value, (e) => op2(Fn2.mul, by, e));

  static LinearValue _elementwise(LinearValue a, LinearValue b, Fn2 fn) {
    switch ((a, b)) {
      case (ScalarValue(expr: final x), ScalarValue(expr: final y)):
        return ScalarValue(op2(fn, x, y));
      case (VectorValue(parts: final x), VectorValue(parts: final y)):
        if (x.length != y.length) {
          throw const PlotError('Vectors added are as long.');
        }
        return VectorValue(<Expr>[
          for (var i = 0; i < x.length; i++) op2(fn, x[i], y[i]),
        ]);
      case (final MatrixValue x, final MatrixValue y):
        if (x.height != y.height || x.width != y.width) {
          throw const PlotError('Matrices added are as large.');
        }
        return MatrixValue(<List<Expr>>[
          for (var i = 0; i < x.height; i++)
            <Expr>[
              for (var j = 0; j < x.width; j++)
                op2(fn, x.rows[i][j], y.rows[i][j]),
            ],
        ]);
      default:
        throw const PlotError(
          'Only numbers, vectors or matrices alike are added.',
        );
    }
  }

  /// [a] times [b]: a number times anything, a matrix times a vector or a
  /// matrix, and two vectors' dot product.
  static LinearValue _multiply(
    LinearValue a,
    LinearValue b, {
    bool dot = false,
  }) {
    switch ((a, b)) {
      case (ScalarValue(expr: final x), _):
        return _scale(b, x);
      case (_, ScalarValue(expr: final y)):
        return _map(a, (e) => op2(Fn2.mul, e, y));
      case (VectorValue(parts: final x), VectorValue(parts: final y)):
        if (x.length != y.length) {
          throw const PlotError(
            'The dot product is of vectors as long as each other.',
          );
        }
        return ScalarValue(
          _sum(<Expr>[
            for (var i = 0; i < x.length; i++) op2(Fn2.mul, x[i], y[i]),
          ]),
        );
      case (final MatrixValue m, VectorValue(parts: final v)):
        if (m.width != v.length) {
          throw PlotError(
            'A ${m.height}×${m.width} matrix takes a vector of ${m.width}.',
          );
        }
        return VectorValue(<Expr>[
          for (final row in m.rows)
            _sum(<Expr>[
              for (var j = 0; j < v.length; j++) op2(Fn2.mul, row[j], v[j]),
            ]),
        ]);
      case (VectorValue(parts: final v), final MatrixValue m):
        // The vector as a row.
        if (m.height != v.length) {
          throw PlotError(
            'A vector of ${v.length} times a matrix of ${m.height} rows.',
          );
        }
        return VectorValue(<Expr>[
          for (var j = 0; j < m.width; j++)
            _sum(<Expr>[
              for (var i = 0; i < v.length; i++)
                op2(Fn2.mul, v[i], m.rows[i][j]),
            ]),
        ]);
      case (final MatrixValue x, final MatrixValue y):
        if (x.width != y.height) {
          throw PlotError(
            'A ${x.height}×${x.width} matrix times a ${y.height}×${y.width}: '
            'the first is as wide as the second is tall.',
          );
        }
        return MatrixValue(<List<Expr>>[
          for (var i = 0; i < x.height; i++)
            <Expr>[
              for (var j = 0; j < y.width; j++)
                _sum(<Expr>[
                  for (var k = 0; k < x.width; k++)
                    op2(Fn2.mul, x.rows[i][k], y.rows[k][j]),
                ]),
            ],
        ]);
    }
  }

  /// [a] × [b]: of two vectors in space, the vector at right angles to
  /// both; of two in the plane, the number it would be along z.
  static LinearValue _cross(LinearValue a, LinearValue b) {
    if (a is ScalarValue || b is ScalarValue) return _multiply(a, b);
    if (a case VectorValue(parts: final u)) {
      if (b case VectorValue(parts: final v)) {
        Expr times(Expr p, Expr q) => op2(Fn2.mul, p, q);
        Expr minus(Expr p, Expr q) => op2(Fn2.sub, p, q);
        if (u.length == 3 && v.length == 3) {
          return VectorValue(<Expr>[
            minus(times(u[1], v[2]), times(u[2], v[1])),
            minus(times(u[2], v[0]), times(u[0], v[2])),
            minus(times(u[0], v[1]), times(u[1], v[0])),
          ]);
        }
        if (u.length == 2 && v.length == 2) {
          return ScalarValue(minus(times(u[0], v[1]), times(u[1], v[0])));
        }
      }
    }
    if (a is MatrixValue || b is MatrixValue) return _multiply(a, b);
    throw const PlotError('The cross product is of two vectors of 3.');
  }

  static Expr _sum(List<Expr> terms) {
    var sum = terms.first;
    for (final term in terms.skip(1)) {
      sum = op2(Fn2.add, sum, term);
    }
    return sum;
  }

  static Expr _norm(List<Expr> parts) => op1(
    Fn1.sqrt,
    _sum(<Expr>[for (final part in parts) op1(Fn1.square, part)]),
  );

  static Expr _det(MatrixValue m) {
    if (!m.isSquare) {
      throw const PlotError('Only a square matrix has a determinant.');
    }
    if (m.height > largest) {
      throw const PlotError('Matrices up to 4×4 are worked out.');
    }
    return _determinant(m.rows);
  }

  static Expr _determinant(List<List<Expr>> rows) {
    final n = rows.length;
    if (n == 1) return rows[0][0];
    if (n == 2) {
      return op2(
        Fn2.sub,
        op2(Fn2.mul, rows[0][0], rows[1][1]),
        op2(Fn2.mul, rows[0][1], rows[1][0]),
      );
    }
    final terms = <Expr>[];
    for (var j = 0; j < n; j++) {
      final term = op2(Fn2.mul, rows[0][j], _determinant(_minor(rows, 0, j)));
      terms.add(j.isEven ? term : op1(Fn1.neg, term));
    }
    return _sum(terms);
  }

  static List<List<Expr>> _minor(List<List<Expr>> rows, int i, int j) =>
      <List<Expr>>[
        for (var r = 0; r < rows.length; r++)
          if (r != i)
            <Expr>[
              for (var c = 0; c < rows.length; c++)
                if (c != j) rows[r][c],
            ],
      ];

  /// The inverse: the adjugate over the determinant.
  static MatrixValue _inverse(MatrixValue m) {
    final det = _det(m);
    if (det is Const && det.value == 0) {
      throw const PlotError('The matrix has no inverse: its determinant is 0.');
    }
    final n = m.height;
    if (n == 1) {
      return MatrixValue(<List<Expr>>[
        <Expr>[op1(Fn1.recip, m.rows[0][0])],
      ]);
    }
    return MatrixValue(<List<Expr>>[
      for (var i = 0; i < n; i++)
        <Expr>[
          for (var j = 0; j < n; j++)
            op2(
              Fn2.div,
              (i + j).isEven
                  ? _determinant(_minor(m.rows, j, i))
                  : op1(Fn1.neg, _determinant(_minor(m.rows, j, i))),
              det,
            ),
        ],
    ]);
  }
}

/// A line `p + t d`: where it is at t = 0, and which way it goes, if
/// [vector] is one — of the first power of the variable in [slot] alone.
(List<Expr>, List<Expr>)? lineOf(VectorValue vector, int slot) {
  final point = <Expr>[];
  final direction = <Expr>[];
  for (final part in vector.parts) {
    final d = derive(part, slot);
    if (d.mentions((s) => s == slot)) return null;
    point.add(substitute(part, slot, const Const(0)));
    direction.add(d);
  }
  return (point, direction);
}

/// The eigenvalues of [matrix], each as a real part and an imaginary one:
/// the roots of its characteristic polynomial, found by number.
List<(double, double)> eigenvalues(List<List<double>> matrix) {
  final n = matrix.length;
  if (n == 0 || matrix.any((row) => row.length != n)) {
    return const <(double, double)>[];
  }
  if (n == 1) return <(double, double)>[(matrix[0][0], 0)];
  if (n == 2) {
    final a = matrix[0][0];
    final b = matrix[0][1];
    final c = matrix[1][0];
    final d = matrix[1][1];
    final half = (a + d) / 2;
    final discriminant = half * half - (a * d - b * c);
    if (discriminant >= 0) {
      final root = math.sqrt(discriminant);
      return <(double, double)>[(half + root, 0), (half - root, 0)];
    }
    final root = math.sqrt(-discriminant);
    return <(double, double)>[(half, root), (half, -root)];
  }
  // The characteristic polynomial, by Faddeev and LeVerrier: λⁿ + c₁λⁿ⁻¹ …
  var m = List<List<double>>.generate(n, (_) => List<double>.filled(n, 0));
  final coefficients = <double>[1];
  for (var k = 1; k <= n; k++) {
    // M = A·M + c_{k−1}·I
    final next = List<List<double>>.generate(n, (i) {
      return List<double>.generate(n, (j) {
        var sum = 0.0;
        for (var l = 0; l < n; l++) {
          sum += matrix[i][l] * m[l][j];
        }
        return sum + (i == j ? coefficients[k - 1] : 0);
      });
    });
    m = next;
    var trace = 0.0;
    for (var i = 0; i < n; i++) {
      for (var l = 0; l < n; l++) {
        trace += matrix[i][l] * m[l][i];
      }
    }
    coefficients.add(-trace / k);
  }
  return _roots(coefficients);
}

/// The roots of the monic polynomial whose [coefficients] run from the
/// highest power down, by Durand and Kerner.
List<(double, double)> _roots(List<double> coefficients) {
  final n = coefficients.length - 1;
  var scale = 1.0;
  for (final c in coefficients.skip(1)) {
    scale = math.max(scale, c.abs());
  }
  final re = List<double>.generate(n, (k) => 0.4 + 0.9 * k);
  final im = List<double>.generate(n, (k) => 0.9 - 0.3 * k);
  // Started on a circle as large as the roots can be.
  for (var k = 0; k < n; k++) {
    final angle = 2 * math.pi * k / n + 0.4;
    re[k] = (1 + scale) * math.cos(angle) * 0.5;
    im[k] = (1 + scale) * math.sin(angle) * 0.5;
  }
  (double, double) at(double x, double y) {
    var pr = 1.0;
    var pi = 0.0;
    for (final c in coefficients.skip(1)) {
      final r = pr * x - pi * y + c;
      pi = pr * y + pi * x;
      pr = r;
    }
    return (pr, pi);
  }

  for (var iteration = 0; iteration < 500; iteration++) {
    var moved = 0.0;
    for (var k = 0; k < n; k++) {
      var (nr, ni) = at(re[k], im[k]);
      for (var j = 0; j < n; j++) {
        if (j == k) continue;
        final dr = re[k] - re[j];
        final di = im[k] - im[j];
        final size = dr * dr + di * di;
        if (size == 0) continue;
        // (nr + i ni) / (dr + i di)
        final r = (nr * dr + ni * di) / size;
        final i = (ni * dr - nr * di) / size;
        nr = r;
        ni = i;
      }
      re[k] -= nr;
      im[k] -= ni;
      moved = math.max(moved, nr.abs() + ni.abs());
    }
    if (moved < 1e-14 * (1 + scale)) break;
  }
  final roots = <(double, double)>[
    for (var k = 0; k < n; k++)
      (re[k], im[k].abs() < 1e-9 * (1 + scale) ? 0.0 : im[k]),
  ]..sort((a, b) => b.$1.compareTo(a.$1));
  return roots;
}

/// A vector [matrix] takes to [value] times itself — an eigenvector of
/// that eigenvalue — or null if there is none to be found.
List<double>? eigenvector(List<List<double>> matrix, double value) {
  final n = matrix.length;
  final m = <List<double>>[
    for (var i = 0; i < n; i++)
      <double>[for (var j = 0; j < n; j++) matrix[i][j] - (i == j ? value : 0)],
  ];
  // Row reduced, with the largest pivot each time; the column left
  // without a pivot is set to 1.
  var scale = 0.0;
  for (final row in matrix) {
    for (final cell in row) {
      scale = math.max(scale, cell.abs());
    }
  }
  final tolerance = 1e-9 * (1 + scale);
  final pivots = <int>[];
  var row = 0;
  for (var col = 0; col < n && row < n; col++) {
    var best = row;
    for (var r = row + 1; r < n; r++) {
      if (m[r][col].abs() > m[best][col].abs()) best = r;
    }
    if (m[best][col].abs() <= tolerance) continue;
    final swap = m[row];
    m[row] = m[best];
    m[best] = swap;
    final pivot = m[row][col];
    for (var c = 0; c < n; c++) {
      m[row][c] /= pivot;
    }
    for (var r = 0; r < n; r++) {
      if (r == row) continue;
      final factor = m[r][col];
      if (factor == 0) continue;
      for (var c = 0; c < n; c++) {
        m[r][c] -= factor * m[row][c];
      }
    }
    pivots.add(col);
    row++;
  }
  final free = <int>[
    for (var c = 0; c < n; c++)
      if (!pivots.contains(c)) c,
  ];
  if (free.isEmpty) return null;
  final vector = List<double>.filled(n, 0);
  vector[free.first] = 1;
  for (var r = 0; r < pivots.length; r++) {
    vector[pivots[r]] = -m[r][free.first];
  }
  var length = 0.0;
  for (final part in vector) {
    length += part * part;
  }
  length = math.sqrt(length);
  return <double>[for (final part in vector) part / length];
}
