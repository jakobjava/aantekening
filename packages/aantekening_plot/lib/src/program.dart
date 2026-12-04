/// A formula worked out at many points at once.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'expression.dart';

/// An [Expr] made into steps over arrays of values: each step works out one
/// operation at every point before the next, in a loop of its own, so a
/// formula worked out at thousands of points costs a few passes over flat
/// arrays rather than a walk of its tree for each point.
///
/// Numbers are folded in where they are used — `2·x` is one pass, not a
/// pass filling an array with 2s and another multiplying — and the arrays
/// steps leave are used again by later steps.
final class Program {
  Program._(
    this._code,
    this._numbers,
    this._temporaries,
    this._result,
    this._folds,
  );

  /// [expr] made into steps.
  factory Program.of(Expr expr) {
    final emitter = _Emitter();
    final result = emitter.emit(expr);
    return Program._(
      Int32List.fromList(emitter.code),
      Float64List.fromList(emitter.numbers),
      emitter.temporaries,
      result,
      emitter.folds,
    );
  }

  /// Six numbers a step: what it is, which operation, where its value
  /// goes, and where its operands are.
  final Int32List _code;
  final Float64List _numbers;
  final int _temporaries;

  /// Where the value ends: a register, or a number (`-1 - index`).
  final int _result;

  /// The sums, products and integrals it works out, each by a program of
  /// its own.
  final List<_FoldStep> _folds;

  static const int _width = 6;

  List<Float64List> _registers = const <Float64List>[];
  int _capacity = 0;

  static const int _fill = 0;
  static const int _one = 1;
  static const int _two = 2;
  static const int _twoNumberFirst = 3;
  static const int _twoNumberSecond = 4;
  static const int _select = 5;
  static const int _fold = 6;

  /// Where the arrays steps work in are numbered from; below it are the
  /// variables' slots.
  static const int _firstTemporary = 1 << 16;

  /// Works the formula out at [count] points into [out], the values of its
  /// variables there in [inputs], by slot: an array as long as [count] at
  /// least for each it uses.
  void run(int count, List<Float64List> inputs, Float64List out) {
    if (_result < 0) {
      out.fillRange(0, count, _numbers[-1 - _result]);
      return;
    }
    if (count > _capacity) {
      _capacity = count;
      _registers = <Float64List>[
        for (var i = 0; i < _temporaries; i++) Float64List(count),
      ];
    }
    Float64List register(int index) => index < _firstTemporary
        ? inputs[index]
        : _registers[index - _firstTemporary];

    final code = _code;
    for (var at = 0; at < code.length; at += _width) {
      final kind = code[at];
      final op = code[at + 1];
      final to = register(code[at + 2]);
      switch (kind) {
        case _fill:
          to.fillRange(0, count, _numbers[code[at + 3]]);
        case _one:
          _runOne(Fn1.values[op], register(code[at + 3]), to, count);
        case _two:
          _runTwo(
            Fn2.values[op],
            register(code[at + 3]),
            register(code[at + 4]),
            to,
            count,
          );
        case _twoNumberFirst:
          _runNumberFirst(
            Fn2.values[op],
            _numbers[code[at + 3]],
            register(code[at + 4]),
            to,
            count,
          );
        case _twoNumberSecond:
          _runNumberSecond(
            Fn2.values[op],
            register(code[at + 3]),
            _numbers[code[at + 4]],
            to,
            count,
          );
        case _select:
          final condition = register(code[at + 3]);
          final then = register(code[at + 4]);
          final otherwise = register(code[at + 5]);
          for (var i = 0; i < count; i++) {
            final c = condition[i];
            to[i] = c.isNaN ? c : (c != 0 ? then[i] : otherwise[i]);
          }
        case _fold:
          _folds[op].run(
            count,
            inputs,
            register(code[at + 3]),
            register(code[at + 4]),
            to,
          );
      }
    }
    final result = register(_result);
    out.setRange(0, count, result);
  }

  static void _runOne(Fn1 fn, Float64List a, Float64List to, int n) {
    switch (fn) {
      case Fn1.neg:
        for (var i = 0; i < n; i++) {
          to[i] = -a[i];
        }
      case Fn1.square:
        for (var i = 0; i < n; i++) {
          final v = a[i];
          to[i] = v * v;
        }
      case Fn1.cube:
        for (var i = 0; i < n; i++) {
          final v = a[i];
          to[i] = v * v * v;
        }
      case Fn1.recip:
        for (var i = 0; i < n; i++) {
          to[i] = 1 / a[i];
        }
      case Fn1.abs:
        for (var i = 0; i < n; i++) {
          to[i] = a[i].abs();
        }
      default:
        for (var i = 0; i < n; i++) {
          to[i] = fn.of(a[i]);
        }
    }
  }

  static void _runTwo(
    Fn2 fn,
    Float64List a,
    Float64List b,
    Float64List to,
    int n,
  ) {
    switch (fn) {
      case Fn2.add:
        for (var i = 0; i < n; i++) {
          to[i] = a[i] + b[i];
        }
      case Fn2.sub:
        for (var i = 0; i < n; i++) {
          to[i] = a[i] - b[i];
        }
      case Fn2.mul:
        for (var i = 0; i < n; i++) {
          to[i] = a[i] * b[i];
        }
      case Fn2.div:
        for (var i = 0; i < n; i++) {
          to[i] = a[i] / b[i];
        }
      default:
        for (var i = 0; i < n; i++) {
          to[i] = fn.of(a[i], b[i]);
        }
    }
  }

  static void _runNumberFirst(
    Fn2 fn,
    double a,
    Float64List b,
    Float64List to,
    int n,
  ) {
    switch (fn) {
      case Fn2.add:
        for (var i = 0; i < n; i++) {
          to[i] = a + b[i];
        }
      case Fn2.sub:
        for (var i = 0; i < n; i++) {
          to[i] = a - b[i];
        }
      case Fn2.mul:
        for (var i = 0; i < n; i++) {
          to[i] = a * b[i];
        }
      case Fn2.div:
        for (var i = 0; i < n; i++) {
          to[i] = a / b[i];
        }
      default:
        for (var i = 0; i < n; i++) {
          to[i] = fn.of(a, b[i]);
        }
    }
  }

  static void _runNumberSecond(
    Fn2 fn,
    Float64List a,
    double b,
    Float64List to,
    int n,
  ) {
    switch (fn) {
      case Fn2.add:
        for (var i = 0; i < n; i++) {
          to[i] = a[i] + b;
        }
      case Fn2.sub:
        for (var i = 0; i < n; i++) {
          to[i] = a[i] - b;
        }
      case Fn2.mul:
        for (var i = 0; i < n; i++) {
          to[i] = a[i] * b;
        }
      default:
        for (var i = 0; i < n; i++) {
          to[i] = fn.of(a[i], b);
        }
    }
  }
}

/// Lays an [Expr] out as steps, using again the arrays steps are done with.
final class _Emitter {
  final List<int> code = <int>[];
  final List<double> numbers = <double>[];
  final List<_FoldStep> folds = <_FoldStep>[];
  final List<int> _free = <int>[];
  int temporaries = 0;

  int _number(double value) {
    numbers.add(value);
    return numbers.length - 1;
  }

  int _take() {
    if (_free.isNotEmpty) return _free.removeLast();
    return Program._firstTemporary + temporaries++;
  }

  void _give(int register) {
    if (register >= Program._firstTemporary) _free.add(register);
  }

  /// [expr]'s steps; where its value ends: a register, or for a number
  /// alone, `-1 - index` of it among the numbers.
  int emit(Expr expr) => switch (expr) {
    Const(:final value) => -1 - _number(value),
    Var(:final slot) => slot,
    Op1(:final fn, :final a) => () {
      final from = _inRegister(emit(a));
      _give(from);
      final to = _take();
      code.addAll(<int>[Program._one, fn.index, to, from, 0, 0]);
      return to;
    }(),
    Op2(:final fn, :final a, :final b) => _emitTwo(fn, a, b),
    Select(:final condition, :final then, :final otherwise) => () {
      final c = _inRegister(emit(condition));
      final t = _inRegister(emit(then));
      final e = _inRegister(emit(otherwise));
      _give(c);
      _give(t);
      _give(e);
      final to = _take();
      code.addAll(<int>[Program._select, 0, to, c, t, e]);
      return to;
    }(),
    Fold(:final kind, :final lower, :final upper, :final body, :final bound) =>
      () {
        final from = _inRegister(emit(lower));
        final until = _inRegister(emit(upper));
        // Its own array: its bounds are read after it is first written.
        final to = _take();
        _give(from);
        _give(until);
        folds.add(_FoldStep(kind, Program.of(body), bound));
        code.addAll(<int>[Program._fold, folds.length - 1, to, from, until, 0]);
        return to;
      }(),
  };

  int _emitTwo(Fn2 fn, Expr a, Expr b) {
    final first = emit(a);
    final second = emit(b);
    if (first < 0) {
      _give(second);
      final to = _take();
      code.addAll(<int>[
        Program._twoNumberFirst,
        fn.index,
        to,
        -1 - first,
        second,
        0,
      ]);
      return to;
    }
    if (second < 0) {
      _give(first);
      final to = _take();
      code.addAll(<int>[
        Program._twoNumberSecond,
        fn.index,
        to,
        first,
        -1 - second,
        0,
      ]);
      return to;
    }
    _give(first);
    _give(second);
    final to = _take();
    code.addAll(<int>[Program._two, fn.index, to, first, second, 0]);
    return to;
  }

  /// [at] in a register: a number is filled into one.
  int _inRegister(int at) {
    if (at >= 0) return at;
    final to = _take();
    code.addAll(<int>[Program._fill, 0, to, -1 - at, 0, 0]);
    return to;
  }
}

/// A sum, a product or an integral, worked out at every point at once: its
/// body run over all the points for each term, or each point of the
/// quadrature, the variable it runs over set for each point.
final class _FoldStep {
  _FoldStep(this.kind, this.body, this.bound);

  final FoldKind kind;
  final Program body;
  final int bound;

  Float64List _over = Float64List(0);
  Float64List _values = Float64List(0);
  List<Float64List> _inputs = const <Float64List>[];

  void run(
    int count,
    List<Float64List> inputs,
    Float64List lower,
    Float64List upper,
    Float64List to,
  ) {
    if (_over.length < count) {
      _over = Float64List(count);
      _values = Float64List(count);
    }
    final over = _over;
    final values = _values;
    // What is worked out outside it, and what it runs over.
    final size = math.max(bound + 1, inputs.length);
    if (_inputs.length < size) {
      _inputs = List<Float64List>.filled(size, Float64List(0));
    }
    final inner = _inputs..setRange(0, inputs.length, inputs);
    inner[bound] = over;
    switch (kind) {
      case FoldKind.sum || FoldKind.product:
        _terms(count, inner, lower, upper, to);
      case FoldKind.integral:
        for (var i = 0; i < count; i++) {
          to[i] = 0;
        }
        final nodes = Quadrature.nodes;
        final weights = Quadrature.weights;
        for (var j = 0; j < nodes.length; j++) {
          final node = nodes[j];
          for (var i = 0; i < count; i++) {
            over[i] = lower[i] + (upper[i] - lower[i]) * node;
          }
          body.run(count, inner, values);
          final weight = weights[j];
          for (var i = 0; i < count; i++) {
            to[i] += weight * values[i];
          }
        }
        for (var i = 0; i < count; i++) {
          to[i] *= upper[i] - lower[i];
        }
    }
  }

  void _terms(
    int count,
    List<Float64List> inner,
    Float64List lower,
    Float64List upper,
    Float64List to,
  ) {
    final sum = kind == FoldKind.sum;
    var first = 1 << 40;
    var last = -(1 << 40);
    for (var i = 0; i < count; i++) {
      final from = lower[i];
      final until = upper[i];
      if (!from.isFinite || !until.isFinite) {
        to[i] = double.nan;
        continue;
      }
      final (a, b) = Fold.termsOf(from, until);
      if (b - a >= Fold.mostTerms) {
        to[i] = double.nan;
        continue;
      }
      to[i] = sum ? 0 : 1;
      if (a < first) first = a;
      if (b > last) last = b;
    }
    if (last - first >= Fold.mostTerms) last = first + Fold.mostTerms - 1;
    final over = _over;
    final values = _values;
    for (var k = first; k <= last; k++) {
      over.fillRange(0, count, k.toDouble());
      body.run(count, inner, values);
      for (var i = 0; i < count; i++) {
        final from = lower[i];
        // Only where k is within the point's own bounds.
        if (from.isNaN || k < from - 1e-9 || k > upper[i] + 1e-9) continue;
        final term = values[i];
        to[i] = sum ? to[i] + term : to[i] * term;
      }
    }
  }
}
