/// Formulas, as the maths typing parses them, made into [Expr]s to work
/// out.
library;

import 'dart:math' as math;

import 'package:aantekening_math/aantekening_math.dart';

import 'derivative.dart';
import 'expression.dart';

/// Why a formula cannot be plotted, said to the person who typed it.
final class PlotError implements Exception {
  const PlotError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A function the person defined, `f(x) = x²`: its parameters' names and
/// its body, worked out where it is used.
final class UserFunction {
  const UserFunction(this.name, this.parameters, this.body);

  final String name;
  final List<String> parameters;
  final MathNode body;
}

/// What the names in a formula stand for.
final class Scope {
  Scope({
    this.slots = const <String, int>{},
    this.bound = const <String, Expr>{},
    this.functions = const <String, UserFunction>{},
    this.unknown,
    this.linear,
  });

  /// Variables and sliders, worked out at each point: by name, their slot.
  final Map<String, int> slots;

  /// Names standing for a formula already compiled: a function's
  /// parameters where it is used, a number defined from others.
  final Map<String, Expr> bound;

  /// Functions the person defined, by name.
  final Map<String, UserFunction> functions;

  /// Called with a name nothing defines, giving its slot — a slider made
  /// for it — or null, for it to be an error.
  final int? Function(String name)? unknown;

  /// Called with each part of a formula before it is compiled: what it
  /// works out to, in this scope, if it has vectors or matrices in it,
  /// and null if it is numbers alone.
  final Expr? Function(MathNode node, Scope scope)? linear;

  Scope binding(Map<String, Expr> names) => Scope(
    slots: slots,
    bound: <String, Expr>{...bound, ...names},
    functions: functions,
    unknown: unknown,
    linear: linear,
  );
}

/// The name a variable is known by: its letter, Greek letters as typed
/// in either syntax (`θ`, `\theta`), and a subscript after an underscore
/// (`a_1`).
String? nameOf(MathNode node) => switch (node) {
  VariableNode(:final name) => name,
  SymbolNode(:final latex) => greek[latex],
  ScriptNode(:final base, :final subscript?, superscript: null) => switch ((
    nameOf(base),
    subscript,
  )) {
    (final base?, NumberNode(:final text)) => '${base}_$text',
    (final base?, final sub) when nameOf(sub) != null =>
      '${base}_${nameOf(sub)}',
    _ => null,
  },
  _ => null,
};

/// Greek letters in LaTeX, as they are typed.
const Map<String, String> greek = <String, String>{
  r'\alpha': 'α',
  r'\beta': 'β',
  r'\gamma': 'γ',
  r'\delta': 'δ',
  r'\epsilon': 'ε',
  r'\varepsilon': 'ε',
  r'\zeta': 'ζ',
  r'\eta': 'η',
  r'\theta': 'θ',
  r'\vartheta': 'θ',
  r'\iota': 'ι',
  r'\kappa': 'κ',
  r'\lambda': 'λ',
  r'\mu': 'μ',
  r'\nu': 'ν',
  r'\xi': 'ξ',
  r'\rho': 'ρ',
  r'\sigma': 'σ',
  r'\tau': 'τ',
  r'\upsilon': 'υ',
  r'\phi': 'φ',
  r'\varphi': 'φ',
  r'\chi': 'χ',
  r'\psi': 'ψ',
  r'\omega': 'ω',
  r'\Gamma': 'Γ',
  r'\Delta': 'Δ',
  r'\Theta': 'Θ',
  r'\Lambda': 'Λ',
  r'\Phi': 'Φ',
  r'\Psi': 'Ψ',
  r'\Omega': 'Ω',
};

/// The functions of one value the maths typing knows, by their LaTeX.
const Map<String, Fn1> _functions = <String, Fn1>{
  r'\sin': Fn1.sin,
  r'\cos': Fn1.cos,
  r'\tan': Fn1.tan,
  r'\cot': Fn1.cot,
  r'\sec': Fn1.sec,
  r'\csc': Fn1.csc,
  r'\arcsin': Fn1.asin,
  r'\arccos': Fn1.acos,
  r'\arctan': Fn1.atan,
  r'\sinh': Fn1.sinh,
  r'\cosh': Fn1.cosh,
  r'\tanh': Fn1.tanh,
  r'\coth': Fn1.coth,
  r'\exp': Fn1.exp,
  r'\ln': Fn1.ln,
  r'\lg': Fn1.log10,
  r'\log': Fn1.log10,
  r'\operatorname{sgn}': Fn1.sign,
  r'\operatorname{sign}': Fn1.sign,
  r'\operatorname{round}': Fn1.round,
  r'\operatorname{erf}': Fn1.erf,
};

/// The functions of two values the maths typing knows, by their LaTeX.
const Map<String, Fn2> _functions2 = <String, Fn2>{
  r'\gcd': Fn2.gcd,
  r'\operatorname{gcd}': Fn2.gcd,
  r'\operatorname{lcm}': Fn2.lcm,
  r'\operatorname{nCr}': Fn2.nCr,
  r'\operatorname{nPr}': Fn2.nPr,
  r'\bmod': Fn2.mod,
  r'\operatorname{mod}': Fn2.mod,
};

/// Comparisons, by their LaTeX, as conditions use them.
const Map<String, Fn2> _comparisons = <String, Fn2>{
  '<': Fn2.lt,
  '>': Fn2.gt,
  r'\le': Fn2.le,
  r'\leq': Fn2.le,
  r'\ge': Fn2.ge,
  r'\geq': Fn2.ge,
  '=': Fn2.eq,
  r'\ne': Fn2.ne,
  r'\neq': Fn2.ne,
};

/// Whether [node] compares two values: `x < 0`, `-1 < x < 1`.
bool isComparison(MathNode node) =>
    node is BinaryNode && _comparisons.containsKey(node.operatorLatex);

bool _isD(MathNode node) => node is VariableNode && node.name == 'd';

/// `d/dx`, `d²/dx²`, bracketed or not: the variable it differentiates by,
/// and how often.
(MathNode, int)? derivativeOperatorOf(MathNode node) {
  if (node case FencedNode(left: '(', :final child)) {
    return derivativeOperatorOf(child);
  }
  if (node case GroupNode(:final child)) return derivativeOperatorOf(child);
  if (node is! FractionNode) return null;
  final int order;
  switch (node.numerator) {
    case final top when _isD(top):
      order = 1;
    case ScriptNode(:final base, subscript: null, :final superscript?)
        when _isD(base):
      final value = _wholeOf(superscript);
      if (value == null) return null;
      order = value;
    default:
      return null;
  }
  final bottom = node.denominator;
  if (bottom case SequenceNode(:final children)
      when children.length == 2 && _isD(children[0])) {
    final variable = children[1];
    if (order == 1 && nameOf(variable) != null) return (variable, 1);
    if (variable
        case ScriptNode(:final base, subscript: null, :final superscript?)
        when nameOf(base) != null && _wholeOf(superscript) == order) {
      return (base, order);
    }
  }
  return null;
}

int? _wholeOf(MathNode node) => switch (node) {
  NumberNode(:final text) => int.tryParse(text),
  GroupNode(:final child) => _wholeOf(child),
  _ => null,
};

/// What `\int`, `\sum` or `\prod` with its bounds is, if [node] is one.
(FoldKind, MathNode?, MathNode?)? bigOperatorOf(MathNode node) {
  final (base, lower, upper) = switch (node) {
    ScriptNode(:final base, :final subscript, :final superscript) => (
      base,
      subscript,
      superscript,
    ),
    _ => (node, null, null),
  };
  final kind = switch (base) {
    SymbolNode(latex: r'\int') => FoldKind.integral,
    SymbolNode(latex: r'\sum') => FoldKind.sum,
    SymbolNode(latex: r'\prod') => FoldKind.product,
    _ => null,
  };
  return kind == null ? null : (kind, lower, upper);
}

/// Where the `d t` that ends an integral begun at [start] among [children]
/// is: the index of its d.
int? integralEnd(List<MathNode> children, int start) {
  for (var j = start + 1; j + 1 < children.length; j++) {
    if (_isD(children[j]) && nameOf(children[j + 1]) != null) return j;
  }
  return null;
}

/// Each function's inverse, as `sin^-1` asks for it.
const Map<Fn1, Fn1> _inverses = <Fn1, Fn1>{
  Fn1.sin: Fn1.asin,
  Fn1.cos: Fn1.acos,
  Fn1.tan: Fn1.atan,
  Fn1.cot: Fn1.acot,
  Fn1.sinh: Fn1.asinh,
  Fn1.cosh: Fn1.acosh,
  Fn1.tanh: Fn1.atanh,
};

/// Makes parsed formulas into [Expr]s.
final class Compiler {
  Compiler(this.scope, {this.depth = 0});

  final Scope scope;

  /// How deep in functions using functions it is, which stops a function
  /// defined by itself.
  final int depth;

  static const int _deepest = 32;

  /// The slots of variables of its own — what a sum or an integral runs
  /// over, what a derivative is taken by — above any slot of the plot's.
  static const int firstOwnSlot = 4096;
  static const int _ownSlots = 4096;
  static int _nextOwn = 0;

  /// A slot no other of a formula's own variables has.
  static int freshSlot() => firstOwnSlot + (_nextOwn++ % _ownSlots);

  /// A compiler of [body] with [name] standing for [value].
  Compiler _with(String name, Expr value) =>
      Compiler(scope.binding(<String, Expr>{name: value}), depth: depth);

  /// [node] compiled, or a [PlotError] thrown.
  Expr compile(MathNode node) {
    if (scope.linear?.call(node, scope) case final worked?) return worked;
    return compileParts(node);
  }

  /// [node] compiled by its parts, which may have vectors and matrices in
  /// them, though it is a number: `\sin(\det A)`.
  Expr compileParts(MathNode node) {
    switch (node) {
      case ScriptNode() || SymbolNode() when bigOperatorOf(node) != null:
        return _product(<MathNode>[node]);
      case NumberNode(:final text):
        final value = double.tryParse(text.replaceAll(',', '.'));
        if (value == null) throw PlotError('$text is not a number.');
        return Const(value);
      case VariableNode() || SymbolNode() || ScriptNode()
          when _constantOrName(node) != null:
        return _constantOrName(node)!;
      case ScriptNode(:final base, :final superscript?):
        final sub = node.subscript;
        final lowered = sub == null ? base : ScriptNode(base, subscript: sub);
        return op2(Fn2.pow, compile(lowered), compile(superscript));
      case SequenceNode(:final children):
        return _product(children);
      case BinaryNode(:final operatorLatex, :final left, :final right):
        final fn = switch (operatorLatex) {
          '+' => Fn2.add,
          '-' => Fn2.sub,
          r'\cdot' || r'\times' || '*' => Fn2.mul,
          '/' || r'\div' => Fn2.div,
          r'\bmod' || r'\operatorname{mod}' => Fn2.mod,
          _ => null,
        };
        if (fn == null) {
          throw PlotError(switch (operatorLatex) {
            '=' => 'Only one = is plotted.',
            '<' ||
            '>' ||
            r'\le' ||
            r'\ge' ||
            r'\leq' ||
            r'\geq' => 'A comparison is a condition: {x < 0: −x, x}.',
            ':' => 'A piece is in braces: {x < 0: −x, x}.',
            _ => 'Nothing is plotted with $operatorLatex.',
          });
        }
        return op2(fn, compile(left), compile(right));
      case UnaryNode(:final operatorLatex, :final operand):
        return switch (operatorLatex) {
          '-' => op1(Fn1.neg, compile(operand)),
          '+' => compile(operand),
          _ => throw PlotError('Nothing is plotted with $operatorLatex.'),
        };
      case FractionNode(:final numerator, :final denominator):
        if (derivativeOperatorOf(node) != null) {
          throw const PlotError('d/dx needs what it differentiates: d/dx x².');
        }
        return op2(Fn2.div, compile(numerator), compile(denominator));
      case RootNode(:final radicand, :final index):
        final under = compile(radicand);
        return index == null
            ? op1(Fn1.sqrt, under)
            : op2(Fn2.root, compile(index), under);
      case FencedNode(:final left, :final child)
          when left == r'\{' || left == r'\lbrace':
        return _piecesIn(child);
      case FencedNode(:final left, :final child):
        if (child is ListNode) {
          throw const PlotError('A point is plotted on its own, not in a sum.');
        }
        final inner = compile(child);
        return switch (left) {
          r'\lvert' || '|' || r'\vert' => op1(Fn1.abs, inner),
          r'\lfloor' => op1(Fn1.floor, inner),
          r'\lceil' => op1(Fn1.ceil, inner),
          _ => inner,
        };
      case GroupNode(:final child) when _isPieces(child):
        return _piecesIn(child);
      case GroupNode(:final child):
        return compile(child);
      case MatrixNode(:final environment, :final rows)
          when environment == 'cases':
        return _cases(rows);
      case BinaryConstructNode(:final command, :final first, :final second)
          when command == r'\binom':
        return op2(Fn2.nCr, compile(first), compile(second));
      case ApplicationNode(:final function, :final argument):
        return _apply(function, argument) ??
            (throw PlotError('${function.toLatex()} is not a function.'));
      case PostfixNode(:final operand, :final operatorLatex)
          when operatorLatex == '!':
        return op1(Fn1.factorial, compile(operand));
      case EmptyNode():
        throw const PlotError('Something is missing.');
      case SymbolNode(:final latex) when latex == r'\square':
        throw const PlotError('Something is missing.');
      case ListNode():
        throw const PlotError('A list is plotted as points: (1, 2).');
      default:
        throw PlotError('${node.toLatex()} is not plotted.');
    }
  }

  /// [node] as a constant or a name, if it is one.
  Expr? _constantOrName(MathNode node) {
    if (node case SymbolNode(:final latex)) {
      switch (latex) {
        case r'\pi':
          return const Const(math.pi);
        case r'\infty':
          return const Const(double.infinity);
      }
    }
    final name = nameOf(node);
    if (name == null) return null;
    if (scope.bound[name] case final bound?) return bound;
    if (scope.slots[name] case final slot?) return Var(slot, name);
    if (scope.functions.containsKey(name)) {
      throw PlotError('$name is a function: $name(x).');
    }
    if (name == 'e') return const Const(math.e);
    if (name == 'π') return const Const(math.pi);
    if (scope.unknown?.call(name) case final slot?) return Var(slot, name);
    throw PlotError('$name is not defined.');
  }

  /// Juxtaposed [children], multiplied: a function there is applied to
  /// what follows it — the bracket after it, or else everything up to the
  /// next function, as `sin 2x` is sin(2x) and `sin x cos x` is
  /// sin(x)·cos(x).
  Expr _product(List<MathNode> children) {
    Expr? product;
    void times(Expr factor) =>
        product = product == null ? factor : op2(Fn2.mul, product!, factor);
    var i = 0;
    while (i < children.length) {
      final child = children[i];
      final rest = children.sublist(i + 1);
      // `-\sin x`: the sign is read as the function's, which takes what
      // follows it as it would without the sign.
      if (child case UnaryNode(:final operatorLatex, :final operand)
          when (operatorLatex == '-' || operatorLatex == '+') &&
              rest.isNotEmpty &&
              (_isFunction(operand) ||
                  bigOperatorOf(operand) != null ||
                  derivativeOperatorOf(operand) != null)) {
        final applied = _product(<MathNode>[operand, ...rest]);
        times(operatorLatex == '-' ? op1(Fn1.neg, applied) : applied);
        break;
      }
      // d/dx works on all that follows it in the term.
      if (derivativeOperatorOf(child) case (final variable, final order)?) {
        times(_derivative(variable, order, rest));
        break;
      }
      if (bigOperatorOf(child) case (final kind, final lower, final upper)?) {
        if (kind == FoldKind.integral) {
          final end = integralEnd(children, i);
          if (end == null) {
            throw const PlotError(
              'An integral ends with d and what it runs over: '
              'int_0^x t^2 dt.',
            );
          }
          times(
            _integral(
              lower,
              upper,
              children[end + 1],
              children.sublist(i + 1, end),
            ),
          );
          i = end + 2;
          continue;
        }
        // A sum works on all that follows it in the term.
        times(_fold(kind, lower, upper, rest));
        break;
      }
      if (child
          case ScriptNode(:final base, subscript: null, :final superscript?)
          when _primes(superscript) > 0) {
        final name = nameOf(base);
        final function = name == null ? null : scope.functions[name];
        final next = rest.isEmpty ? null : rest.first;
        if (function != null && next is FencedNode && _isRound(next)) {
          times(_primeCall(function, _primes(superscript), next));
          i += 2;
          continue;
        }
      }
      if (child case SymbolNode(latex: r'\Gamma')
          when rest.isNotEmpty &&
              rest.first is FencedNode &&
              _isRound(rest.first as FencedNode) &&
              !scope.bound.containsKey('Γ') &&
              !scope.slots.containsKey('Γ')) {
        times(op1(Fn1.gamma, compile(rest.first)));
        i += 2;
        continue;
      }
      if (_isFunction(child)) {
        if (i + 1 >= children.length) {
          throw PlotError('${child.toLatex()} needs something to work on.');
        }
        final next = children[i + 1];
        if (next is FencedNode && _isRound(next)) {
          times(_apply(child, next)!);
          i += 2;
          continue;
        }
        var end = i + 1;
        while (end < children.length && !_isFunction(children[end])) {
          end++;
        }
        final rest = children.sublist(i + 1, end);
        times(
          _apply(child, rest.length == 1 ? rest.single : SequenceNode(rest))!,
        );
        i = end;
        continue;
      }
      times(compile(child));
      i++;
    }
    return product ?? (throw const PlotError('Something is missing.'));
  }

  static bool _isRound(FencedNode node) => node.left == '(';

  /// Whether [node] is a function waiting for what it works on.
  bool _isFunction(MathNode node) => switch (node) {
    SymbolNode(:final latex) =>
      _functions.containsKey(latex) ||
          _functions2.containsKey(latex) ||
          latex == r'\max' ||
          latex == r'\min',
    ScriptNode(:final base, superscript: _?) ||
    ScriptNode(
      :final base,
      subscript: _?,
    ) => base is SymbolNode && _isFunction(base),
    VariableNode(:final name) => scope.functions.containsKey(name),
    _ => false,
  };

  /// [function] applied to [argument], or null if it is no function.
  Expr? _apply(MathNode function, MathNode argument) {
    final arguments = switch (argument) {
      FencedNode(:final child, :final left) when left == '(' =>
        child is ListNode ? child.items : <MathNode>[child],
      _ => <MathNode>[argument],
    };
    switch (function) {
      case VariableNode(:final name) when scope.functions.containsKey(name):
        return _call(scope.functions[name]!, arguments);
      case SymbolNode(:final latex) when latex == r'\max' || latex == r'\min':
        final values = arguments.map(compile).toList();
        final fn = latex == r'\max' ? Fn2.max : Fn2.min;
        return values.reduce((a, b) => op2(fn, a, b));
      case SymbolNode(:final latex) when _functions.containsKey(latex):
        return op1(_functions[latex]!, _single(latex, arguments));
      case SymbolNode(:final latex) when _functions2.containsKey(latex):
        if (arguments.length != 2) {
          throw PlotError('$latex takes two values: (a, b).');
        }
        return op2(
          _functions2[latex]!,
          compile(arguments[0]),
          compile(arguments[1]),
        );
      case ScriptNode(
            base: SymbolNode(:final latex),
            :final subscript,
            :final superscript,
          )
          when _functions.containsKey(latex):
        final fn = _functions[latex]!;
        final value = _single(latex, arguments);
        Expr applied;
        if (subscript != null && latex == r'\log') {
          applied = op2(Fn2.log, compile(subscript), value);
        } else if (_isMinusOne(superscript) && _inverses.containsKey(fn)) {
          return op1(_inverses[fn]!, value);
        } else {
          applied = op1(fn, value);
        }
        return superscript == null
            ? applied
            : op2(Fn2.pow, applied, compile(superscript));
      default:
        return null;
    }
  }

  Expr _single(String latex, List<MathNode> arguments) {
    if (arguments.length != 1) {
      throw PlotError('$latex takes one value.');
    }
    return compile(arguments.single);
  }

  static bool _isMinusOne(MathNode? node) =>
      node is UnaryNode &&
      node.operatorLatex == '-' &&
      node.operand is NumberNode &&
      (node.operand as NumberNode).text == '1';

  /// How many primes [node] is: `'` or `''`.
  static int _primes(MathNode node) => switch (node) {
    SymbolNode(latex: r'\prime') => 1,
    SequenceNode(:final children)
        when children.every(
          (child) => child is SymbolNode && child.latex == r'\prime',
        ) =>
      children.length,
    GroupNode(:final child) => _primes(child),
    _ => 0,
  };

  /// The most times a formula is differentiated.
  static const int _mostOrder = 8;

  /// [rest] differentiated [order] times by [variable], where [variable]
  /// is: worked out by its own variable, which is then given its value.
  Expr _derivative(MathNode variable, int order, List<MathNode> rest) {
    if (rest.isEmpty) {
      throw const PlotError('d/dx needs what it differentiates: d/dx x².');
    }
    if (order > _mostOrder) {
      throw const PlotError('A formula is differentiated eight times at most.');
    }
    final name = nameOf(variable)!;
    final slot = freshSlot();
    var body = _with(
      name,
      Var(slot, name),
    ).compile(rest.length == 1 ? rest.single : SequenceNode(rest));
    for (var k = 0; k < order; k++) {
      body = derive(body, slot);
    }
    return substitute(body, slot, compile(variable));
  }

  /// [function] differentiated [order] times, `f'(x)`, at [argument].
  Expr _primeCall(UserFunction function, int order, FencedNode argument) {
    if (function.parameters.length != 1) {
      throw PlotError(
        "${function.name}' is the derivative of a function of one value.",
      );
    }
    if (order > _mostOrder) {
      throw const PlotError('A formula is differentiated eight times at most.');
    }
    if (depth >= _deepest) {
      throw PlotError('${function.name} is defined by itself.');
    }
    final parameter = function.parameters.single;
    final slot = freshSlot();
    var body = Compiler(
      Scope(
        slots: scope.slots,
        bound: <String, Expr>{...scope.bound, parameter: Var(slot, parameter)},
        functions: scope.functions,
        unknown: scope.unknown,
        linear: scope.linear,
      ),
      depth: depth + 1,
    ).compile(function.body);
    for (var k = 0; k < order; k++) {
      body = derive(body, slot);
    }
    return substitute(body, slot, compile(argument));
  }

  /// `int_a^b body d t`.
  Expr _integral(
    MathNode? lower,
    MathNode? upper,
    MathNode variable,
    List<MathNode> body,
  ) {
    if (lower == null || upper == null) {
      throw const PlotError(
        'An integral is worked out between its bounds: int_0^x t^2 dt.',
      );
    }
    final name = nameOf(variable)!;
    final slot = freshSlot();
    final integrand = body.isEmpty
        ? const Const(1)
        : _with(
            name,
            Var(slot, name),
          ).compile(body.length == 1 ? body.single : SequenceNode(body));
    return integral(compile(lower), compile(upper), integrand, slot);
  }

  /// `sum_(n=1)^10 body`, or a product.
  Expr _fold(
    FoldKind kind,
    MathNode? lower,
    MathNode? upper,
    List<MathNode> body,
  ) {
    final what = kind == FoldKind.sum ? 'sum' : 'prod';
    if (lower case BinaryNode(operatorLatex: '=', :final left, :final right)
        when nameOf(left) != null && upper != null) {
      if (body.isEmpty) {
        throw PlotError('A $what needs what it works out: ${what}_(n=1)^10 n.');
      }
      final name = nameOf(left)!;
      final from = compile(right);
      final until = compile(upper);
      if (from is Const && until is Const) {
        if (!from.value.isFinite || !until.value.isFinite) {
          throw PlotError('A $what runs between numbers, not to ∞.');
        }
        final (first, last) = Fold.termsOf(from.value, until.value);
        if (last - first >= Fold.mostTerms) {
          throw PlotError(
            'A $what of more than ${Fold.mostTerms} terms is not worked out.',
          );
        }
      }
      final slot = freshSlot();
      final term = _with(
        name,
        Var(slot, name),
      ).compile(body.length == 1 ? body.single : SequenceNode(body));
      return fold(kind, from, until, term, slot);
    }
    throw PlotError(
      'A $what runs from where it starts to where it ends: '
      '${what}_(n=1)^10 n^2.',
    );
  }

  /// Whether [node], in braces, is a formula of pieces or a restriction.
  static bool _isPieces(MathNode node) =>
      isComparison(node) ||
      (node is BinaryNode && node.operatorLatex == ':') ||
      (node is ListNode &&
          node.items.any(
            (item) => item is BinaryNode && item.operatorLatex == ':',
          ));

  /// `{x < 0: −x, x}`, `{x > 0: x²}` or `{x > 0}` — undefined where no
  /// piece holds and nothing is given otherwise, and 1 where a condition
  /// alone holds, so that `x² {x > 0}` is x² right of 0 only.
  Expr _piecesIn(MathNode node) {
    final items = node is ListNode ? node.items : <MathNode>[node];
    final pieces = <(MathNode?, MathNode?)>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item case BinaryNode(operatorLatex: ':', :final left, :final right)) {
        pieces.add((left, right));
      } else if (isComparison(item)) {
        pieces.add((item, null));
      } else if (i == items.length - 1 && i > 0) {
        pieces.add((null, item));
      } else {
        throw const PlotError('Each piece has its condition: {x < 0: −x, x}.');
      }
    }
    return _choose(pieces);
  }

  /// `\begin{cases} −x & x < 0 \\ x & \text{otherwise} \end{cases}`.
  Expr _cases(List<List<MathNode>> rows) {
    final pieces = <(MathNode?, MathNode?)>[];
    for (final row in rows) {
      if (row.isEmpty) continue;
      final condition = row.length > 1 ? row[1] : null;
      pieces.add((
        condition != null && isComparison(condition) ? condition : null,
        row[0],
      ));
    }
    return _choose(pieces);
  }

  /// The first of [pieces] whose condition holds; one without a condition
  /// is what holds otherwise.
  Expr _choose(List<(MathNode?, MathNode?)> pieces) {
    Expr result = const Const(double.nan);
    for (final (condition, value) in pieces.reversed) {
      final then = value == null ? const Const(1) : compile(value);
      result = condition == null
          ? then
          : select(_condition(condition), then, result);
    }
    return result;
  }

  /// A comparison as 1 where it holds and 0 where not; a chain of them,
  /// `−1 < x < 1`, holding where each does.
  Expr _condition(MathNode node) {
    if (node case BinaryNode(:final operatorLatex, :final left, :final right)
        when _comparisons.containsKey(operatorLatex)) {
      final fn = _comparisons[operatorLatex]!;
      if (left case BinaryNode(operatorLatex: final inner, right: final middle)
          when _comparisons.containsKey(inner)) {
        return op2(
          Fn2.mul,
          _condition(left),
          op2(fn, compile(middle), compile(right)),
        );
      }
      return op2(fn, compile(left), compile(right));
    }
    throw const PlotError('A condition compares two values: x < 0.');
  }

  /// [function] worked out with [arguments] for its parameters.
  Expr _call(UserFunction function, List<MathNode> arguments) {
    if (arguments.length != function.parameters.length) {
      throw PlotError(
        '${function.name} takes ${function.parameters.length} '
        '${function.parameters.length == 1 ? 'value' : 'values'}.',
      );
    }
    if (depth >= _deepest) {
      throw PlotError('${function.name} is defined by itself.');
    }
    final values = <String, Expr>{
      for (var i = 0; i < arguments.length; i++)
        function.parameters[i]: compile(arguments[i]),
    };
    // The body sees its parameters first, then what the plot defines.
    return Compiler(
      Scope(
        slots: scope.slots,
        bound: <String, Expr>{...scope.bound, ...values},
        functions: scope.functions,
        unknown: scope.unknown,
        linear: scope.linear,
      ),
      depth: depth + 1,
    ).compile(function.body);
  }
}

/// The integral of [body] over the variable in slot [bound] from [lower]
/// to [upper]; an end at ∞ brought within 0 to 1 by t = a + s/(1 − s).
Expr integral(Expr lower, Expr upper, Expr body, int bound) {
  bool at(Expr end, double infinity) => end is Const && end.value == infinity;
  const inf = double.infinity;
  if (at(lower, inf) || at(upper, -inf)) {
    return op1(Fn1.neg, integral(upper, lower, body, bound));
  }
  if (at(lower, -inf) && at(upper, inf)) {
    return op2(
      Fn2.add,
      integral(lower, const Const(0), body, bound),
      integral(const Const(0), upper, body, bound),
    );
  }
  if (at(upper, inf) || at(lower, -inf)) {
    final slot = Compiler.freshSlot();
    final s = Var(slot, 's');
    final rest = op2(Fn2.sub, const Const(1), s);
    // Up to ∞: t = a + s/(1 − s), dt = ds/(1 − s)²; down from −∞:
    // t = b − (1 − s)/s, dt = ds/s².
    final up = at(upper, inf);
    final t = up
        ? op2(Fn2.add, lower, op2(Fn2.div, s, rest))
        : op2(Fn2.sub, upper, op2(Fn2.div, rest, s));
    final stretch = op1(Fn1.square, up ? rest : s);
    return fold(
      FoldKind.integral,
      const Const(0),
      const Const(1),
      op2(Fn2.div, substitute(body, bound, t), stretch),
      slot,
    );
  }
  return fold(FoldKind.integral, lower, upper, body, bound);
}
