/// Formulas differentiated as written: by the rules of the calculus, into
/// formulas of their own, worked out as fast as any other — not by
/// differences of values, which lose their digits.
library;

import 'dart:math' as math;

import 'expression.dart';

/// [expr] with [by] wherever the variable in [slot] is.
Expr substitute(Expr expr, int slot, Expr by) => switch (expr) {
  Const() => expr,
  Var(slot: final at) => at == slot ? by : expr,
  Op1(:final fn, :final a) => op1(fn, substitute(a, slot, by)),
  Op2(:final fn, :final a, :final b) => op2(
    fn,
    substitute(a, slot, by),
    substitute(b, slot, by),
  ),
  Select(:final condition, :final then, :final otherwise) => select(
    substitute(condition, slot, by),
    substitute(then, slot, by),
    substitute(otherwise, slot, by),
  ),
  Fold(:final kind, :final lower, :final upper, :final body, :final bound) =>
    fold(
      kind,
      substitute(lower, slot, by),
      substitute(upper, slot, by),
      // Its own variable of the same slot hides the one outside.
      bound == slot ? body : substitute(body, slot, by),
      bound,
    ),
};

/// The derivative of [expr] by the variable in [slot].
Expr derive(Expr expr, int slot) {
  if (!expr.mentions((at) => at == slot)) return _zero;
  return switch (expr) {
    Const() => _zero,
    Var(slot: final at) => at == slot ? _one : _zero,
    Op1(:final fn, :final a) => _times(_outer(fn, a), derive(a, slot)),
    Op2(:final fn, :final a, :final b) => _two(fn, a, b, slot),
    Select(:final condition, :final then, :final otherwise) => select(
      condition,
      derive(then, slot),
      derive(otherwise, slot),
    ),
    Fold() => _fold(expr, slot),
  };
}

const Expr _zero = Const(0);
const Expr _one = Const(1);

bool _isZero(Expr e) => e is Const && e.value == 0;

Expr _plus(Expr a, Expr b) => op2(Fn2.add, a, b);
Expr _minus(Expr a, Expr b) => op2(Fn2.sub, a, b);

/// a·b, nothing where either is 0: a derivative's terms that vanish go.
Expr _times(Expr a, Expr b) {
  if (_isZero(a) || _isZero(b)) return _zero;
  return op2(Fn2.mul, a, b);
}

Expr _over(Expr a, Expr b) => _isZero(a) ? _zero : op2(Fn2.div, a, b);
Expr _c(double value) => Const(value);
Expr _f(Fn1 fn, Expr a) => op1(fn, a);

/// What [fn] of [a] changes by as [a] does: its derivative at [a].
Expr _outer(Fn1 fn, Expr a) => switch (fn) {
  Fn1.neg => _c(-1),
  Fn1.square => _times(_c(2), a),
  Fn1.cube => _times(_c(3), _f(Fn1.square, a)),
  Fn1.recip => _f(Fn1.neg, _f(Fn1.recip, _f(Fn1.square, a))),
  Fn1.sqrt => _over(_c(0.5), _f(Fn1.sqrt, a)),
  Fn1.cbrt => _over(_c(1 / 3), _f(Fn1.square, _f(Fn1.cbrt, a))),
  Fn1.abs => _f(Fn1.sign, a),
  // Flat between their steps.
  Fn1.sign || Fn1.floor || Fn1.ceil || Fn1.round => _zero,
  Fn1.sin => _f(Fn1.cos, a),
  Fn1.cos => _f(Fn1.neg, _f(Fn1.sin, a)),
  Fn1.tan => _f(Fn1.square, _f(Fn1.sec, a)),
  Fn1.cot => _f(Fn1.neg, _f(Fn1.square, _f(Fn1.csc, a))),
  Fn1.sec => _times(_f(Fn1.sec, a), _f(Fn1.tan, a)),
  Fn1.csc => _f(Fn1.neg, _times(_f(Fn1.csc, a), _f(Fn1.cot, a))),
  Fn1.asin => _f(Fn1.recip, _f(Fn1.sqrt, _minus(_one, _f(Fn1.square, a)))),
  Fn1.acos => _f(
    Fn1.neg,
    _f(Fn1.recip, _f(Fn1.sqrt, _minus(_one, _f(Fn1.square, a)))),
  ),
  Fn1.atan => _f(Fn1.recip, _plus(_one, _f(Fn1.square, a))),
  Fn1.acot => _f(Fn1.neg, _f(Fn1.recip, _plus(_one, _f(Fn1.square, a)))),
  Fn1.sinh => _f(Fn1.cosh, a),
  Fn1.cosh => _f(Fn1.sinh, a),
  Fn1.tanh => _minus(_one, _f(Fn1.square, _f(Fn1.tanh, a))),
  Fn1.coth => _minus(_one, _f(Fn1.square, _f(Fn1.coth, a))),
  Fn1.asinh => _f(Fn1.recip, _f(Fn1.sqrt, _plus(_f(Fn1.square, a), _one))),
  Fn1.acosh => _f(Fn1.recip, _f(Fn1.sqrt, _minus(_f(Fn1.square, a), _one))),
  Fn1.atanh => _f(Fn1.recip, _minus(_one, _f(Fn1.square, a))),
  Fn1.exp => _f(Fn1.exp, a),
  Fn1.ln => _f(Fn1.recip, a),
  Fn1.log10 => _over(_c(1 / math.ln10), a),
  Fn1.log2 => _over(_c(1 / math.ln2), a),
  Fn1.erf => _times(
    _c(2 / math.sqrt(math.pi)),
    _f(Fn1.exp, _f(Fn1.neg, _f(Fn1.square, a))),
  ),
  // Γ's derivative wants the digamma function: a central difference, small
  // for where it is taken.
  Fn1.factorial || Fn1.gamma => _difference((v) => _f(fn, v), a),
};

/// The derivative of [of] at [a] by a central difference, its step a
/// millionth of [a]'s size.
Expr _difference(Expr Function(Expr at) of, Expr a) {
  final step = _times(_c(1e-6), op2(Fn2.max, _one, _f(Fn1.abs, a)));
  return _over(
    _minus(of(_plus(a, step)), of(_minus(a, step))),
    _times(_c(2), step),
  );
}

Expr _two(Fn2 fn, Expr a, Expr b, int slot) {
  final da = derive(a, slot);
  final db = derive(b, slot);
  switch (fn) {
    case Fn2.add:
      return _plus(da, db);
    case Fn2.sub:
      return _minus(da, db);
    case Fn2.mul:
      return _plus(_times(da, b), _times(a, db));
    case Fn2.div:
      if (_isZero(db)) return _over(da, b);
      return _over(_minus(_times(da, b), _times(a, db)), _f(Fn1.square, b));
    case Fn2.pow:
      final power = op2(Fn2.pow, a, b);
      if (_isZero(db)) {
        // a^c: c·a^(c−1)·a'.
        return _times(_times(b, op2(Fn2.pow, a, _minus(b, _one))), da);
      }
      if (_isZero(da)) return _times(_times(power, _f(Fn1.ln, a)), db);
      return _times(
        power,
        _plus(_times(db, _f(Fn1.ln, a)), _over(_times(b, da), a)),
      );
    case Fn2.min:
    case Fn2.max:
      final first = op2(fn == Fn2.min ? Fn2.le : Fn2.ge, a, b);
      return select(first, da, db);
    case Fn2.mod:
      // a − b·⌊a/b⌋, the floor flat.
      return _minus(da, _times(db, _f(Fn1.floor, _over(a, b))));
    case Fn2.log:
      // ln b / ln a.
      return derive(op2(Fn2.div, _f(Fn1.ln, b), _f(Fn1.ln, a)), slot);
    case Fn2.root:
      if (_isZero(da)) {
        // ⁿ√b' = ⁿ√b / (n·b) · b', for negative b with odd n as well.
        return _times(_over(op2(Fn2.root, a, b), _times(a, b)), db);
      }
      return derive(op2(Fn2.pow, b, _over(_one, a)), slot);
    case Fn2.atan2:
      return _over(
        _minus(_times(b, da), _times(a, db)),
        _plus(_f(Fn1.square, a), _f(Fn1.square, b)),
      );
    case Fn2.lt:
    case Fn2.le:
    case Fn2.gt:
    case Fn2.ge:
    case Fn2.eq:
    case Fn2.ne:
    case Fn2.gcd:
    case Fn2.lcm:
      return _zero;
    case Fn2.nCr:
    case Fn2.nPr:
      return _plus(
        _times(_difference((v) => op2(fn, v, b), a), da),
        _times(_difference((v) => op2(fn, a, v), b), db),
      );
  }
}

/// A sum's derivative is the sum of its terms'; a product's, the product
/// times the sum of each term's over the term; an integral's, by Leibniz's
/// rule: what it gains at its ends as they move, and the integral of its
/// body's.
Expr _fold(Fold f, int slot) {
  final inner = derive(f.body, slot);
  switch (f.kind) {
    case FoldKind.sum:
      return fold(FoldKind.sum, f.lower, f.upper, inner, f.bound);
    case FoldKind.product:
      return _times(
        f,
        fold(FoldKind.sum, f.lower, f.upper, _over(inner, f.body), f.bound),
      );
    case FoldKind.integral:
      final atUpper = _times(
        substitute(f.body, f.bound, f.upper),
        derive(f.upper, slot),
      );
      final atLower = _times(
        substitute(f.body, f.bound, f.lower),
        derive(f.lower, slot),
      );
      final within = _isZero(inner)
          ? _zero
          : fold(FoldKind.integral, f.lower, f.upper, inner, f.bound);
      return _plus(_minus(atUpper, atLower), within);
  }
}
