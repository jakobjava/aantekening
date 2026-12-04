/// A formula as something to work out: numbers, the variables it is
/// plotted over, the sliders it depends on, and the operations on them.
library;

import 'dart:math' as math;

/// A function of one value.
enum Fn1 {
  neg,
  square,
  cube,
  recip,
  sqrt,
  cbrt,
  abs,
  sign,
  floor,
  ceil,
  round,
  sin,
  cos,
  tan,
  cot,
  sec,
  csc,
  asin,
  acos,
  atan,
  acot,
  sinh,
  cosh,
  tanh,
  coth,
  asinh,
  acosh,
  atanh,
  exp,
  ln,
  log10,
  log2,
  factorial,
  gamma,
  erf;

  /// [x] put through it.
  double of(double x) => switch (this) {
    neg => -x,
    square => x * x,
    cube => x * x * x,
    recip => 1 / x,
    sqrt => math.sqrt(x),
    cbrt =>
      x < 0 ? -math.pow(-x, 1 / 3).toDouble() : math.pow(x, 1 / 3).toDouble(),
    abs => x.abs(),
    sign => x.isNaN ? x : x.sign,
    floor => x.floorToDouble(),
    ceil => x.ceilToDouble(),
    round => x.roundToDouble(),
    sin => math.sin(x),
    cos => math.cos(x),
    tan => math.tan(x),
    cot => 1 / math.tan(x),
    sec => 1 / math.cos(x),
    csc => 1 / math.sin(x),
    asin => math.asin(x),
    acos => math.acos(x),
    atan => math.atan(x),
    acot => math.pi / 2 - math.atan(x),
    sinh => (math.exp(x) - math.exp(-x)) / 2,
    cosh => (math.exp(x) + math.exp(-x)) / 2,
    tanh => _tanh(x),
    coth => 1 / _tanh(x),
    asinh => math.log(x + math.sqrt(x * x + 1)),
    acosh => math.log(x + math.sqrt(x * x - 1)),
    atanh => 0.5 * math.log((1 + x) / (1 - x)),
    exp => math.exp(x),
    ln => math.log(x),
    log10 => math.log(x) / math.ln10,
    log2 => math.log(x) / math.ln2,
    factorial => gammaOf(x + 1),
    Fn1.gamma => gammaOf(x),
    erf => _erf(x),
  };

  static double _tanh(double x) {
    if (x > 20) return 1;
    if (x < -20) return -1;
    final e2 = math.exp(2 * x);
    return (e2 - 1) / (e2 + 1);
  }

  /// The error function, to within 1.5·10⁻⁷ (Abramowitz and Stegun 7.1.26).
  static double _erf(double x) {
    final sign = x < 0 ? -1.0 : 1.0;
    final a = x.abs();
    final t = 1 / (1 + 0.3275911 * a);
    final y =
        1 -
        (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t -
                        0.284496736) *
                    t +
                0.254829592) *
            t *
            math.exp(-a * a);
    return sign * y;
  }

  /// Γ([x]), by Lanczos' approximation; x! is Γ(x + 1).
  static double gammaOf(double x) {
    if (x.isNaN) return x;
    if (x == x.floorToDouble() && x <= 0) return double.nan;
    if (x < 0.5) {
      return math.pi / (math.sin(math.pi * x) * gammaOf(1 - x));
    }
    if (x > 171.7) return double.infinity;
    const g = 7.0;
    const c = <double>[
      0.99999999999980993,
      676.5203681218851,
      -1259.1392167224028,
      771.32342877765313,
      -176.61502916214059,
      12.507343278686905,
      -0.13857109526572012,
      9.9843695780195716e-6,
      1.5056327351493116e-7,
    ];
    final z = x - 1;
    var sum = c[0];
    for (var i = 1; i < c.length; i++) {
      sum += c[i] / (z + i);
    }
    final t = z + g + 0.5;
    return math.sqrt(2 * math.pi) * math.pow(t, z + 0.5) * math.exp(-t) * sum;
  }
}

/// A function of two values.
enum Fn2 {
  add,
  sub,
  mul,
  div,
  pow,
  min,
  max,
  mod,

  /// The logarithm of the second to the base of the first.
  log,

  /// The root of the second whose degree is the first: odd roots of
  /// negative numbers are real.
  root,
  atan2,

  /// Comparisons: 1 where they hold, 0 where they do not.
  lt,
  le,
  gt,
  ge,
  eq,
  ne,
  gcd,
  lcm,

  /// Choices of the second number of things from the first, unordered and
  /// ordered.
  nCr,
  nPr;

  /// [a] and [b] put through it.
  double of(double a, double b) => switch (this) {
    add => a + b,
    sub => a - b,
    mul => a * b,
    div => a / b,
    pow => power(a, b),
    min => a < b ? a : (b.isNaN ? b : (a.isNaN ? a : b)),
    max => a > b ? a : (b.isNaN ? b : (a.isNaN ? a : b)),
    mod => b == 0 ? double.nan : a - b * (a / b).floorToDouble(),
    log => math.log(b) / math.log(a),
    root => nthRoot(b, a),
    atan2 => math.atan2(a, b),
    lt => _truth(a, b, a < b),
    le => _truth(a, b, a <= b),
    gt => _truth(a, b, a > b),
    ge => _truth(a, b, a >= b),
    eq => _truth(a, b, a == b),
    ne => _truth(a, b, a != b),
    gcd => _gcd(a, b),
    lcm => _lcm(a, b),
    nCr => choose(a, b),
    nPr => arrange(a, b),
  };

  static double _truth(double a, double b, bool holds) =>
      a.isNaN || b.isNaN ? double.nan : (holds ? 1 : 0);

  static double _gcd(double a, double b) {
    if (!a.isFinite || !b.isFinite) return double.nan;
    var x = a.round().abs();
    var y = b.round().abs();
    while (y != 0) {
      final r = x % y;
      x = y;
      y = r;
    }
    return x.toDouble();
  }

  static double _lcm(double a, double b) {
    final d = _gcd(a, b);
    if (d.isNaN) return d;
    if (d == 0) return 0;
    return (a.round().abs() ~/ d.toInt() * b.round().abs()).toDouble();
  }

  static bool _whole(double v) => v == v.roundToDouble() && v.abs() < 1e15;

  /// n choose k: counted for whole numbers, by Γ otherwise.
  static double choose(double n, double k) {
    if (n.isNaN || k.isNaN) return double.nan;
    if (_whole(n) && _whole(k)) {
      if (k < 0 || (n >= 0 && k > n)) return 0;
      final m = n >= 0 && n - k < k ? n - k : k;
      var result = 1.0;
      for (var i = 1; i <= m; i++) {
        result = result * (n - m + i) / i;
      }
      return result.roundToDouble();
    }
    return Fn1.gammaOf(n + 1) / (Fn1.gammaOf(k + 1) * Fn1.gammaOf(n - k + 1));
  }

  /// The ordered choices of k things from n.
  static double arrange(double n, double k) {
    if (n.isNaN || k.isNaN) return double.nan;
    if (_whole(n) && _whole(k)) {
      if (k < 0 || (n >= 0 && k > n)) return 0;
      var result = 1.0;
      for (var i = 0; i < k; i++) {
        result *= n - i;
      }
      return result;
    }
    return Fn1.gammaOf(n + 1) / Fn1.gammaOf(n - k + 1);
  }

  /// [base] to the [exponent], real where it can be: a negative number to
  /// the power of a fraction with an odd denominator, ⅓ say, is.
  static double power(double base, double exponent) {
    if (base < 0 && exponent != exponent.truncateToDouble()) {
      // 1/3, 2/5…: odd denominators found within a small tolerance.
      for (var q = 3; q <= 15; q += 2) {
        final p = exponent * q;
        final rounded = p.roundToDouble();
        if ((p - rounded).abs() < 1e-9) {
          final magnitude = math.pow(-base, exponent).toDouble();
          return rounded.toInt().isOdd ? -magnitude : magnitude;
        }
      }
      return double.nan;
    }
    return math.pow(base, exponent).toDouble();
  }

  /// The [degree]th root of [x].
  static double nthRoot(double x, double degree) {
    if (degree == 2) return math.sqrt(x);
    if (x < 0 && degree == degree.roundToDouble() && degree.toInt().isOdd) {
      return -math.pow(-x, 1 / degree).toDouble();
    }
    return math.pow(x, 1 / degree).toDouble();
  }
}

/// A formula compiled: a tree of these.
sealed class Expr {
  const Expr();

  /// Whether it depends on no variable: it is a number.
  bool get isConstant => !mentions((_) => true);

  /// Whether it depends on a variable whose slot passes [test]: one a sum
  /// or an integral runs over is its own, not a variable of what it is in.
  bool mentions(bool Function(int slot) test);

  /// Its value where the variables have [values], by their slots.
  double evaluate(List<double> values);
}

/// A number.
final class Const extends Expr {
  const Const(this.value);

  final double value;

  @override
  bool get isConstant => true;

  @override
  bool mentions(bool Function(int slot) test) => false;

  @override
  double evaluate(List<double> values) => value;

  @override
  String toString() => '$value';
}

/// A variable, or a slider, by its slot among the values a formula is
/// worked out with.
final class Var extends Expr {
  const Var(this.slot, this.name);

  final int slot;

  /// Its name, for messages: `x`, `a`.
  final String name;

  @override
  bool mentions(bool Function(int slot) test) => test(slot);

  @override
  double evaluate(List<double> values) => values[slot];

  @override
  String toString() => name;
}

/// A function of one value, applied.
final class Op1 extends Expr {
  const Op1(this.fn, this.a);

  final Fn1 fn;
  final Expr a;

  @override
  bool mentions(bool Function(int slot) test) => a.mentions(test);

  @override
  double evaluate(List<double> values) => fn.of(a.evaluate(values));

  @override
  String toString() => '${fn.name}($a)';
}

/// A function of two values, applied.
final class Op2 extends Expr {
  const Op2(this.fn, this.a, this.b);

  final Fn2 fn;
  final Expr a;
  final Expr b;

  @override
  bool mentions(bool Function(int slot) test) =>
      a.mentions(test) || b.mentions(test);

  @override
  double evaluate(List<double> values) =>
      fn.of(a.evaluate(values), b.evaluate(values));

  @override
  String toString() => '${fn.name}($a, $b)';
}

/// [then] where [condition] holds — is neither 0 nor undefined — and
/// [otherwise] where it is 0: a formula of pieces.
final class Select extends Expr {
  const Select(this.condition, this.then, this.otherwise);

  final Expr condition;
  final Expr then;
  final Expr otherwise;

  @override
  bool mentions(bool Function(int slot) test) =>
      condition.mentions(test) ||
      then.mentions(test) ||
      otherwise.mentions(test);

  @override
  double evaluate(List<double> values) =>
      choose(condition.evaluate(values), then, otherwise, values);

  static double choose(
    double condition,
    Expr then,
    Expr otherwise,
    List<double> values,
  ) {
    if (condition.isNaN) return condition;
    return condition != 0 ? then.evaluate(values) : otherwise.evaluate(values);
  }

  @override
  String toString() => '{$condition: $then, $otherwise}';
}

/// What a [Fold] does with its body over what it runs over.
enum FoldKind {
  /// Adds its values at each whole number from the lower bound to the
  /// upper.
  sum,

  /// Multiplies them.
  product,

  /// Integrates it from the lower bound to the upper.
  integral,
}

/// A sum, a product or an integral of [body] over the variable in slot
/// [bound], from [lower] to [upper].
final class Fold extends Expr {
  const Fold(this.kind, this.lower, this.upper, this.body, this.bound);

  final FoldKind kind;
  final Expr lower;
  final Expr upper;
  final Expr body;
  final int bound;

  /// The most terms a sum or a product is worked out with.
  static const int mostTerms = 10000;

  @override
  bool mentions(bool Function(int slot) test) =>
      lower.mentions(test) ||
      upper.mentions(test) ||
      body.mentions((slot) => slot != bound && test(slot));

  @override
  double evaluate(List<double> values) {
    final from = lower.evaluate(values);
    final to = upper.evaluate(values);
    if (!from.isFinite || !to.isFinite) return double.nan;
    final inner = List<double>.filled(
      bound >= values.length ? bound + 1 : values.length,
      0,
    )..setRange(0, values.length, values);
    switch (kind) {
      case FoldKind.sum || FoldKind.product:
        final (first, last) = termsOf(from, to);
        if (last - first >= mostTerms) return double.nan;
        var result = kind == FoldKind.sum ? 0.0 : 1.0;
        for (var k = first; k <= last; k++) {
          inner[bound] = k.toDouble();
          final term = body.evaluate(inner);
          result = kind == FoldKind.sum ? result + term : result * term;
        }
        return result;
      case FoldKind.integral:
        var result = 0.0;
        final span = to - from;
        for (var j = 0; j < Quadrature.nodes.length; j++) {
          inner[bound] = from + span * Quadrature.nodes[j];
          result += Quadrature.weights[j] * body.evaluate(inner);
        }
        return result * span;
    }
  }

  /// The whole numbers a sum from [from] to [to] runs over.
  static (int, int) termsOf(double from, double to) =>
      ((from - 1e-9).ceil(), (to + 1e-9).floor());

  @override
  String toString() => '${kind.name}[$bound]($lower, $upper, $body)';
}

/// Where an integral over 0 to 1 is worked out, and how much each value
/// there counts: Gauss–Legendre's sixteen points in each of four panels,
/// exact for polynomials of degree 31 in each panel.
abstract final class Quadrature {
  static const int _panels = 4;
  static const int _points = 16;

  static final (List<double>, List<double>) _rule = _make();
  static List<double> get nodes => _rule.$1;
  static List<double> get weights => _rule.$2;

  static (List<double>, List<double>) _make() {
    // The roots of the Legendre polynomial of degree [_points], by
    // Newton's method from Chebyshev's guesses, and their weights.
    const n = _points;
    final roots = <double>[];
    final rootWeights = <double>[];
    for (var i = 1; i <= n; i++) {
      var x = math.cos(math.pi * (i - 0.25) / (n + 0.5));
      var derivative = 0.0;
      for (var step = 0; step < 100; step++) {
        var p0 = 1.0;
        var p1 = x;
        for (var k = 2; k <= n; k++) {
          final p2 = ((2 * k - 1) * x * p1 - (k - 1) * p0) / k;
          p0 = p1;
          p1 = p2;
        }
        derivative = n * (x * p1 - p0) / (x * x - 1);
        final next = x - p1 / derivative;
        final done = (next - x).abs() < 1e-15;
        x = next;
        if (done) break;
      }
      roots.add(x);
      rootWeights.add(2 / ((1 - x * x) * derivative * derivative));
    }
    final nodes = <double>[];
    final weights = <double>[];
    for (var panel = 0; panel < _panels; panel++) {
      for (var i = 0; i < n; i++) {
        // From −1…1 to the panel's part of 0…1.
        nodes.add((panel + (roots[i] + 1) / 2) / _panels);
        weights.add(rootWeights[i] / 2 / _panels);
      }
    }
    return (nodes, weights);
  }
}

/// [fn] of [a], worked out now if it is a number, and the cheaper
/// operation where there is one.
Expr op1(Fn1 fn, Expr a) {
  if (a is Const) return Const(fn.of(a.value));
  if (fn == Fn1.neg && a is Op1 && a.fn == Fn1.neg) return a.a;
  return Op1(fn, a);
}

/// [fn] of [a] and [b], worked out now if both are numbers, and the
/// cheaper operation where there is one: x² as x·x, x^0.5 as √x.
Expr op2(Fn2 fn, Expr a, Expr b) {
  if (a is Const && b is Const) return Const(fn.of(a.value, b.value));
  switch (fn) {
    case Fn2.add:
      if (a is Const && a.value == 0) return b;
      if (b is Const && b.value == 0) return a;
    case Fn2.sub:
      if (b is Const && b.value == 0) return a;
      if (a is Const && a.value == 0) return op1(Fn1.neg, b);
    case Fn2.mul:
      if (a is Const && a.value == 1) return b;
      if (b is Const && b.value == 1) return a;
      if (a is Const && a.value == -1) return op1(Fn1.neg, b);
    case Fn2.div:
      if (b is Const && b.value == 1) return a;
      if (a is Const && a.value == 1) return op1(Fn1.recip, b);
      if (b is Const && b.value != 0) {
        return op2(Fn2.mul, a, Const(1 / b.value));
      }
    case Fn2.pow:
      if (b is Const) {
        final e = b.value;
        if (e == 1) return a;
        if (e == 2) return op1(Fn1.square, a);
        if (e == 3) return op1(Fn1.cube, a);
        if (e == -1) return op1(Fn1.recip, a);
        if (e == 0.5) return op1(Fn1.sqrt, a);
        if ((e - 1 / 3).abs() < 1e-12) return op1(Fn1.cbrt, a);
      }
      if (a is Const && (a.value - math.e).abs() < 1e-15) {
        return op1(Fn1.exp, b);
      }
    case Fn2.root:
      if (a is Const && a.value == 2) return op1(Fn1.sqrt, b);
      if (a is Const && a.value == 3) return op1(Fn1.cbrt, b);
    case Fn2.min:
    case Fn2.max:
    case Fn2.mod:
    case Fn2.log:
    case Fn2.atan2:
    case Fn2.lt:
    case Fn2.le:
    case Fn2.gt:
    case Fn2.ge:
    case Fn2.eq:
    case Fn2.ne:
    case Fn2.gcd:
    case Fn2.lcm:
    case Fn2.nCr:
    case Fn2.nPr:
      break;
  }
  return Op2(fn, a, b);
}

/// [then] where [condition] holds and [otherwise] where it does not,
/// chosen now if the condition is a number.
Expr select(Expr condition, Expr then, Expr otherwise) {
  if (condition is Const) {
    final value = condition.value;
    if (value.isNaN) return condition;
    return value != 0 ? then : otherwise;
  }
  return Select(condition, then, otherwise);
}

/// A [Fold], worked out now if it depends on nothing but what it runs over.
Expr fold(FoldKind kind, Expr lower, Expr upper, Expr body, int bound) {
  final folded = Fold(kind, lower, upper, body, bound);
  return folded.isConstant ? Const(folded.evaluate(const <double>[])) : folded;
}
