/// A plot's formulas read: what each one is — a curve, a slider, a
/// function, points — and compiled to be worked out.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_math/aantekening_math.dart';

import 'compiler.dart';
import 'expression.dart';
import 'program.dart';

/// What a formula of a plot is.
enum PlotKind {
  /// Nothing typed yet.
  empty,

  /// Something that cannot be plotted: [PlotItem.error] says why.
  error,

  /// `y = f(x)`, or `f(x)` alone, or `f(x) = …` defined.
  graphOfX,

  /// `x = f(y)`.
  graphOfY,

  /// `r = f(θ)`.
  polar,

  /// An equation in x and y: `x² + y² = 4`.
  implicit,

  /// `(x(t), y(t))`.
  parametric,

  /// `(1, 2)`, or several.
  points,

  /// `a = 2`: a slider.
  slider,

  /// `b = 2a`, or a sum of numbers: a value worked out.
  value,

  /// `f(x, y) = …` of more than one variable: defined, not drawn.
  function,

  /// `y < x²`, `x ≥ 1`, `x² + y² ≤ 4`: the region where it holds, shaded
  /// within its edge, which is dashed where the edge is not in it.
  inequality,
}

/// How an inequality is drawn: as a curve of x with the region above or
/// below it, a curve of y with the region right or left of it, or traced
/// where its two sides are equal, the region where their difference is
/// below 0.
final class PlotInequality {
  const PlotInequality({
    required this.along,
    required this.below,
    required this.strict,
  });

  /// [PlotKind.graphOfX], [PlotKind.graphOfY] or [PlotKind.implicit].
  final PlotKind along;

  /// For a curve, whether the region is below it — or left of it, of y.
  final bool below;

  /// Whether the edge is not in the region: < or >, not ≤ or ≥.
  final bool strict;
}

/// A formula of a plot, read.
final class PlotItem {
  PlotItem({
    required this.index,
    required this.kind,
    this.name,
    this.program,
    this.second,
    this.points = const <(Expr, Expr)>[],
    this.value,
    this.error,
    this.inequality,
  });

  /// Its place among the plot's entries.
  final int index;
  final PlotKind kind;

  /// What it defines, for a slider, a value or a function.
  final String? name;

  /// What is worked out at each point: y of x, x of y, r of θ, the
  /// equation's two sides taken one from the other, or x of t.
  final Program? program;

  /// y of t, for a parametric curve.
  final Program? second;

  /// Its points, or the slider's or value's [value] as one number.
  final List<(Expr, Expr)> points;

  /// The value of a slider or a value, as the sliders stand.
  final Expr? value;

  final String? error;

  /// How it is drawn, for an inequality.
  final PlotInequality? inequality;

  bool get draws =>
      program != null || (kind == PlotKind.points && points.isNotEmpty);
}

/// The slots of the variables a plot is worked out over, before its
/// sliders'.
abstract final class PlotSlots {
  static const int x = 0;
  static const int y = 1;
  static const int t = 2;
  static const int theta = 3;

  /// The first slider's.
  static const int sliders = 4;
}

/// A plot's formulas, read and compiled, and the sliders' values to work
/// them out with — which change, as a slider is dragged, without anything
/// being compiled again.
final class PlotGraph {
  PlotGraph._(this.items, this.sliderNames, this.sliderValues, this.missing);

  /// [data]'s formulas, read.
  factory PlotGraph.of(PlotData data) => _Reader(data).read();

  final List<PlotItem> items;

  /// The sliders, by slot from [PlotSlots.sliders].
  final List<String> sliderNames;

  /// Each slider's value, by slot from [PlotSlots.sliders]: changed as one
  /// is dragged.
  final List<double> sliderValues;

  /// Names the formulas use that nothing defines, which want sliders:
  /// worked out meanwhile as 1.
  final List<String> missing;

  int get slots => PlotSlots.sliders + sliderValues.length;

  /// Every variable's value: 0 for those plotted over, the sliders'.
  List<double> get values => <double>[0, 0, 0, 0, ...sliderValues];

  /// Sets the slider [name] to [value], saying whether there is one.
  bool setSlider(String name, double value) {
    final at = sliderNames.indexOf(name);
    if (at < 0) return false;
    sliderValues[at] = value;
    return true;
  }
}

/// The formula [latex], parsed as the maths typing parses it.
MathNode parsePlotFormula(String latex) {
  final linear = LinearMath.fromLatex(latex);
  final lexer = MathLexer(linear);
  final tokens = lexer.tokenize();
  return MathParser(tokens, List<MathDiagnostic>.of(lexer.diagnostics)).parse();
}

/// The number [node] is written as, if it is one: `2`, `-1,5`.
double? literalOf(MathNode node) => switch (node) {
  NumberNode(:final text) => double.tryParse(text.replaceAll(',', '.')),
  UnaryNode(:final operatorLatex, :final operand) when operatorLatex == '-' =>
    switch (literalOf(operand)) {
      final value? => -value,
      null => null,
    },
  GroupNode(:final child) => literalOf(child),
  _ => null,
};

final class _Reader {
  _Reader(this.data);

  final PlotData data;
  final List<MathNode?> _trees = <MathNode?>[];
  final List<String?> _parseErrors = <String?>[];

  final Map<String, UserFunction> _functions = <String, UserFunction>{};
  final List<String> _sliderNames = <String>[];
  final List<double> _sliderValues = <double>[];
  final List<String> _missing = <String>[];

  /// Values defined by formulas, `b = 2a`: their right sides, by name, and
  /// those compiled, and those being compiled, which catches a value
  /// defined by itself.
  final Map<String, MathNode> _defined = <String, MathNode>{};
  final Map<String, Expr> _compiled = <String, Expr>{};
  final Set<String> _compiling = <String>{};

  static const Set<String> _plotted = <String>{'x', 'y', 'r', 't', 'θ'};

  PlotGraph read() {
    for (final entry in data.entries) {
      if (entry.latex.trim().isEmpty) {
        _trees.add(null);
        _parseErrors.add(null);
        continue;
      }
      try {
        _trees.add(parsePlotFormula(entry.latex));
        _parseErrors.add(null);
      } on Object catch (error) {
        _trees.add(null);
        _parseErrors.add('$error');
      }
    }
    // What the formulas define comes first, as it may be used above where
    // it is defined.
    for (final tree in _trees) {
      if (tree == null) continue;
      _define(tree);
    }
    final items = <PlotItem>[for (var i = 0; i < _trees.length; i++) _item(i)];
    return PlotGraph._(items, _sliderNames, _sliderValues, _missing);
  }

  void _define(MathNode tree) {
    if (tree case BinaryNode(operatorLatex: '=', :final left, :final right)) {
      if (_functionHead(left) case (final name, final parameters)?) {
        _functions[name] = UserFunction(name, parameters, right);
        return;
      }
      final name = nameOf(left);
      if (name == null || _plotted.contains(name)) return;
      if (_mentionsPlotted(right) || isPoints(right)) return;
      final literal = literalOf(right);
      if (literal != null && !_sliderNames.contains(name)) {
        _sliderNames.add(name);
        _sliderValues.add(literal);
      } else {
        _defined[name] = right;
      }
    }
  }

  /// `f(x)` or `f(x, y)` on the left of a definition: its name and its
  /// parameters.
  (String, List<String>)? _functionHead(MathNode node) {
    if (node case SequenceNode(:final children) when children.length == 2) {
      final name = nameOf(children[0]);
      final fenced = children[1];
      if (name == null ||
          _plotted.contains(name) ||
          fenced is! FencedNode ||
          fenced.left != '(') {
        return null;
      }
      final inner = fenced.child;
      final names = <String>[
        for (final part in inner is ListNode ? inner.items : <MathNode>[inner])
          ?nameOf(part),
      ];
      final count = inner is ListNode ? inner.items.length : 1;
      return names.length == count && names.isNotEmpty ? (name, names) : null;
    }
    return null;
  }

  bool _mentionsPlotted(MathNode node) =>
      namesIn(node).any((name) => name == 'x' || name == 'y');

  int _sliderSlot(String name) {
    final at = _sliderNames.indexOf(name);
    if (at >= 0) return PlotSlots.sliders + at;
    _sliderNames.add(name);
    _sliderValues.add(1);
    _missing.add(name);
    return PlotSlots.sliders + _sliderNames.length - 1;
  }

  /// A scope with [plotted] as the variables, and the plot's sliders,
  /// values and functions.
  Scope _scope(Map<String, int> plotted) {
    final slots = <String, int>{
      for (var i = 0; i < _sliderNames.length; i++)
        _sliderNames[i]: PlotSlots.sliders + i,
      ...plotted,
    };
    return Scope(
      slots: slots,
      bound: _values(),
      functions: _functions,
      unknown: (name) {
        if (_plotted.contains(name)) return null;
        if (_defined.containsKey(name)) return null;
        return _sliderSlot(name);
      },
    );
  }

  /// The values defined by formulas, compiled.
  Map<String, Expr> _values() {
    for (final name in _defined.keys) {
      _value(name);
    }
    return _compiled;
  }

  Expr? _value(String name) {
    if (_compiled[name] case final done?) return done;
    if (!_compiling.add(name)) {
      throw PlotError('$name is defined by itself.');
    }
    try {
      final scope = Scope(
        slots: <String, int>{
          for (var i = 0; i < _sliderNames.length; i++)
            _sliderNames[i]: PlotSlots.sliders + i,
        },
        bound: <String, Expr>{
          for (final other in _defined.keys)
            if (other != name && !_compiling.contains(other))
              other: ?_value(other),
        },
        functions: _functions,
        unknown: (unknown) =>
            _plotted.contains(unknown) || _defined.containsKey(unknown)
            ? null
            : _sliderSlot(unknown),
      );
      return _compiled[name] = Compiler(scope).compile(_defined[name]!);
    } on PlotError {
      return null;
    } finally {
      _compiling.remove(name);
    }
  }

  Program _program(Expr expr) => Program.of(expr);

  PlotItem _item(int index) {
    final tree = _trees[index];
    if (tree == null || _isBlank(tree)) {
      final error = _parseErrors[index];
      return PlotItem(
        index: index,
        kind: error == null ? PlotKind.empty : PlotKind.error,
        error: error,
      );
    }
    try {
      return _read(index, tree);
    } on PlotError catch (error) {
      return PlotItem(index: index, kind: PlotKind.error, error: error.message);
    }
  }

  PlotItem _read(int index, MathNode tree) {
    tree = pointsIn(tree);
    Expr compile(MathNode node, Map<String, int> plotted) =>
        Compiler(_scope(plotted)).compile(node);
    const ofX = <String, int>{'x': PlotSlots.x};
    const ofY = <String, int>{'y': PlotSlots.y};
    const ofXY = <String, int>{'x': PlotSlots.x, 'y': PlotSlots.y};

    switch (tree) {
      case BinaryNode(operatorLatex: '=', :final left, :final right):
        if (_functionHead(left) case (final name, final parameters)?) {
          if (parameters.length != 1) {
            return PlotItem(index: index, kind: PlotKind.function, name: name);
          }
          // Plotted over x, whatever its parameter is called.
          final body = Compiler(
            _scope(ofX).binding(<String, Expr>{
              parameters.single: const Var(PlotSlots.x, 'x'),
            }),
          ).compile(right);
          return PlotItem(
            index: index,
            kind: PlotKind.graphOfX,
            name: name,
            program: _program(body),
          );
        }
        final leftName = nameOf(left);
        // A point given a name: `A = (1, 2)`.
        if (leftName != null &&
            !_plotted.contains(leftName) &&
            isPoints(right)) {
          final points = _read(index, right);
          return PlotItem(
            index: index,
            kind: points.kind,
            name: leftName,
            program: points.program,
            second: points.second,
            points: points.points,
          );
        }
        final rightName = nameOf(right);
        final leftNames = namesIn(left);
        final rightNames = namesIn(right);
        if (leftName != null && !_plotted.contains(leftName)) {
          if (!_mentionsPlotted(right)) {
            if (_sliderNames.contains(leftName) && literalOf(right) != null) {
              return PlotItem(
                index: index,
                kind: PlotKind.slider,
                name: leftName,
                value: Var(
                  PlotSlots.sliders + _sliderNames.indexOf(leftName),
                  leftName,
                ),
              );
            }
            final value = _value(leftName);
            if (value == null) {
              // Compiled again for its error.
              compile(right, const <String, int>{});
            }
            return PlotItem(
              index: index,
              kind: PlotKind.value,
              name: leftName,
              value: value,
            );
          }
        }
        if (leftName == 'y' && !rightNames.contains('y')) {
          return _graph(index, PlotKind.graphOfX, compile(right, ofX));
        }
        if (rightName == 'y' && !leftNames.contains('y')) {
          return _graph(index, PlotKind.graphOfX, compile(left, ofX));
        }
        if (leftName == 'x' && !rightNames.contains('x')) {
          return _graph(index, PlotKind.graphOfY, compile(right, ofY));
        }
        if (rightName == 'x' && !leftNames.contains('x')) {
          return _graph(index, PlotKind.graphOfY, compile(left, ofY));
        }
        if (leftName == 'r' &&
            !rightNames.any(const <String>{'r', 'x', 'y'}.contains)) {
          return _graph(
            index,
            PlotKind.polar,
            compile(right, const <String, int>{'θ': PlotSlots.theta}),
          );
        }
        final difference = op2(
          Fn2.sub,
          compile(left, ofXY),
          compile(right, ofXY),
        );
        return _graph(index, PlotKind.implicit, difference);
      case BinaryNode(:final operatorLatex, :final left, :final right)
          when _inequalities.containsKey(operatorLatex):
        return _inequality(index, operatorLatex, left, right);
      case FencedNode(left: '(', child: ListNode(:final items)):
        return _pairs(index, <MathNode>[tree], items.length);
      case ListNode(:final items)
          when items.every(
            (item) => item is FencedNode && item.child is ListNode,
          ):
        return _pairs(index, items, 2);
      default:
        final names = namesIn(tree);
        if (names.contains('y')) {
          throw const PlotError('An equation is plotted: put = in it.');
        }
        if (names.contains('x')) {
          return _graph(index, PlotKind.graphOfX, compile(tree, ofX));
        }
        final value = compile(tree, const <String, int>{});
        return PlotItem(index: index, kind: PlotKind.value, value: value);
    }
  }

  /// The inequalities, by their LaTeX: whether each is strict, and whether
  /// its left side is the smaller.
  static const Map<String, (bool, bool)> _inequalities = <String, (bool, bool)>{
    '<': (true, true),
    r'\le': (false, true),
    r'\leq': (false, true),
    '>': (true, false),
    r'\ge': (false, false),
    r'\geq': (false, false),
  };

  PlotItem _inequality(
    int index,
    String operatorLatex,
    MathNode left,
    MathNode right,
  ) {
    if (isComparison(left) || isComparison(right)) {
      throw const PlotError(
        'An inequality has two sides: y < x², not 0 < y < x².',
      );
    }
    final (strict, leftSmaller) = _inequalities[operatorLatex]!;
    // The smaller side, and the larger.
    final (small, large) = leftSmaller ? (left, right) : (right, left);
    final smallName = nameOf(small);
    final largeName = nameOf(large);
    final smallNames = namesIn(small);
    final largeNames = namesIn(large);
    if (!smallNames.contains('x') &&
        !smallNames.contains('y') &&
        !largeNames.contains('x') &&
        !largeNames.contains('y')) {
      throw const PlotError('An inequality is drawn in x and y: y < x².');
    }
    Expr compile(MathNode node, Map<String, int> plotted) =>
        Compiler(_scope(plotted)).compile(node);
    const ofX = <String, int>{'x': PlotSlots.x};
    const ofY = <String, int>{'y': PlotSlots.y};
    PlotItem curve(
      PlotKind along,
      MathNode other, {
      required bool below,
    }) => PlotItem(
      index: index,
      kind: PlotKind.inequality,
      program: _program(compile(other, along == PlotKind.graphOfX ? ofX : ofY)),
      inequality: PlotInequality(along: along, below: below, strict: strict),
    );
    // y < f(x): below the curve; f(x) < y: above it.
    if (smallName == 'y' && !largeNames.contains('y')) {
      return curve(PlotKind.graphOfX, large, below: true);
    }
    if (largeName == 'y' && !smallNames.contains('y')) {
      return curve(PlotKind.graphOfX, small, below: false);
    }
    if (smallName == 'x' && !largeNames.contains('x')) {
      return curve(PlotKind.graphOfY, large, below: true);
    }
    if (largeName == 'x' && !smallNames.contains('x')) {
      return curve(PlotKind.graphOfY, small, below: false);
    }
    const ofXY = <String, int>{'x': PlotSlots.x, 'y': PlotSlots.y};
    return PlotItem(
      index: index,
      kind: PlotKind.inequality,
      program: _program(
        op2(Fn2.sub, compile(small, ofXY), compile(large, ofXY)),
      ),
      inequality: PlotInequality(
        along: PlotKind.implicit,
        below: true,
        strict: strict,
      ),
    );
  }

  /// Whether [tree] is nothing typed: the empty formula is `\square`.
  static bool _isBlank(MathNode tree) =>
      tree is EmptyNode || (tree is SymbolNode && tree.latex == r'\square');

  PlotItem _graph(int index, PlotKind kind, Expr expr) =>
      PlotItem(index: index, kind: kind, program: _program(expr));

  /// `(x(t), y(t))`, or points: [pairs] of [size] each.
  PlotItem _pairs(int index, List<MathNode> pairs, int size) {
    final items = <List<MathNode>>[
      for (final pair in pairs)
        switch (pair) {
          FencedNode(child: ListNode(:final items)) => items,
          _ => const <MathNode>[],
        },
    ];
    if (items.any((pair) => pair.length != 2)) {
      throw const PlotError('A point has two coordinates: (x, y).');
    }
    final usesT = items.any(
      (pair) => pair.any((part) => namesIn(part).contains('t')),
    );
    if (usesT) {
      if (items.length != 1) {
        throw const PlotError('A curve is one pair: (cos t, sin t).');
      }
      const ofT = <String, int>{'t': PlotSlots.t};
      return PlotItem(
        index: index,
        kind: PlotKind.parametric,
        program: _program(Compiler(_scope(ofT)).compile(items.single[0])),
        second: _program(Compiler(_scope(ofT)).compile(items.single[1])),
      );
    }
    final scope = _scope(const <String, int>{});
    return PlotItem(
      index: index,
      kind: PlotKind.points,
      points: <(Expr, Expr)>[
        for (final pair in items)
          (Compiler(scope).compile(pair[0]), Compiler(scope).compile(pair[1])),
      ],
    );
  }
}

/// The names [node] uses: its variables, not its functions.
Set<String> namesIn(MathNode node) {
  final names = <String>{};
  void walk(MathNode node) {
    if (nameOf(node) case final name?) {
      names.add(name);
      return;
    }
    switch (node) {
      case SequenceNode(:final children):
        _walkSequence(children, walk, names);
      case BinaryNode(:final left, :final right):
        walk(left);
        walk(right);
      case UnaryNode(:final operand):
        walk(operand);
      case FractionNode(:final numerator, :final denominator):
        walk(numerator);
        walk(denominator);
      case ScriptNode(:final base, :final subscript, :final superscript):
        walk(base);
        if (subscript != null) walk(subscript);
        if (superscript != null) walk(superscript);
      case RootNode(:final radicand, :final index):
        walk(radicand);
        if (index != null) walk(index);
      case FencedNode(:final child):
        walk(child);
      case GroupNode(:final child):
        walk(child);
      case ListNode(:final items):
        items.forEach(walk);
      case ApplicationNode(:final function, :final argument):
        walk(function);
        walk(argument);
      case PostfixNode(:final operand):
        walk(operand);
      case MatrixNode(:final rows):
        for (final row in rows) {
          row.forEach(walk);
        }
      case BinaryConstructNode(:final first, :final second):
        walk(first);
        walk(second);
      default:
        break;
    }
  }

  walk(node);
  return names;
}

/// The names of a term, [children], walked by [walk] into [names]: not the
/// d of a derivative, nor what a sum or an integral runs over, inside it.
void _walkSequence(
  List<MathNode> children,
  void Function(MathNode) walk,
  Set<String> names,
) {
  void walkWithout(List<MathNode> body, String? bound) {
    if (body.isEmpty) return;
    final inner = namesIn(body.length == 1 ? body.single : SequenceNode(body));
    if (bound != null) inner.remove(bound);
    names.addAll(inner);
  }

  for (var i = 0; i < children.length; i++) {
    final child = children[i];
    if (derivativeOperatorOf(child) != null) continue;
    if (bigOperatorOf(child) case (final kind, final lower, final upper)?) {
      if (upper != null) walk(upper);
      if (kind == FoldKind.integral) {
        if (lower != null) walk(lower);
        final end = integralEnd(children, i);
        if (end == null) continue;
        walkWithout(children.sublist(i + 1, end), nameOf(children[end + 1]));
        i = end + 1;
        continue;
      }
      String? bound;
      if (lower case BinaryNode(
        operatorLatex: '=',
        :final left,
        :final right,
      )) {
        bound = nameOf(left);
        walk(right);
      }
      walkWithout(children.sublist(i + 1), bound);
      return;
    }
    walk(child);
  }
}

/// [node] with a point typed with a comma and no space, `(1,2)`, read as a
/// point — where a point is what is typed: the whole formula, a list of
/// points, or what a name is set to. The maths typing reads `1,2` as the
/// number 1.2, as a decimal comma, which elsewhere it is.
MathNode pointsIn(MathNode node) {
  MathNode one(MathNode node) {
    if (node case FencedNode(
      left: '(',
      :final right,
      child: NumberNode(:final text),
    )) {
      final parts = text.split(',');
      if (parts.length == 2 &&
          parts.every((part) => double.tryParse(part) != null)) {
        return FencedNode(
          '(',
          right,
          ListNode(<MathNode>[NumberNode(parts[0]), NumberNode(parts[1])]),
        );
      }
    }
    return node;
  }

  return switch (node) {
    ListNode(:final items) => ListNode(items.map(one).toList()),
    _ => one(node),
  };
}

/// Whether [node] is a point or points: `(1, 2)`, `(a, b), (3, 4)`.
bool isPoints(MathNode node) {
  final points = pointsIn(node);
  return switch (points) {
    FencedNode(left: '(', child: ListNode(:final items)) => items.length == 2,
    ListNode(:final items) => items.every(
      (item) => item is FencedNode && item.child is ListNode,
    ),
    _ => false,
  };
}
