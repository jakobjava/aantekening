/// A plot's formulas read: what each one is — a curve, a slider, a
/// function, points — and compiled to be worked out.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_math/aantekening_math.dart';

import 'compiler.dart';
import 'expression.dart';
import 'linear.dart';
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

  /// In space, `z = f(x, y)` — or x of y and z, or y of x and z, as
  /// [PlotItem.axis] says.
  surface,

  /// In space, `(x(u, v), y(u, v), z(u, v))`.
  surfaceOfUV,

  /// In space, `(x(t), y(t), z(t))`.
  curveInSpace,

  /// In space, `(1, 2, 3)`, or several.
  pointsInSpace,

  /// In space, an equation in x, y and z: `x² + y² + z² = 4`, drawn where
  /// its two sides are equal.
  surfaceOfEquation,

  /// In space, the solid where an inequality holds: `x² + y² + z² < 4`,
  /// within the surface where its sides are equal and the box's walls.
  volume,

  /// A vector, `vec(1, 2)` or `A v`: an arrow from the origin.
  vector,

  /// A matrix, `mat(1, 2; 3, 4)`: as large as the plot has dimensions, the
  /// grid as it maps it, and where it takes each axis's unit vector.
  matrix,

  /// `eig(A)`: the matrix's eigenvalues, and the lines its eigenvectors
  /// lie along.
  eigen,

  /// `(1, 2) + t(3, 1)`: a line, as far as it goes.
  line,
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
    this.third,
    this.axis = 2,
    this.pointsInSpace = const <(Expr, Expr, Expr)>[],
    this.linear,
    this.along = const <Expr>[],
    this.direction = const <Expr>[],
    this.worked = false,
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

  /// z of t, or of u and v, in space.
  final Program? third;

  /// Which coordinate a surface's formula gives — 0 for x, 1 for y, 2 for
  /// z — over the other two, in order.
  final int axis;

  /// Its points, in space.
  final List<(Expr, Expr, Expr)> pointsInSpace;

  /// What a vector, a matrix or a matrix's eigenvalues are of.
  final LinearValue? linear;

  /// A line's point at t = 0, and which way it goes.
  final List<Expr> along;
  final List<Expr> direction;

  /// Whether its [linear] value is worked out from what it is written as —
  /// `A v`, `A^{-1}`, `eig(A)` — rather than written out, and so is worth
  /// showing.
  final bool worked;

  bool get draws =>
      program != null ||
      (kind == PlotKind.points && points.isNotEmpty) ||
      (kind == PlotKind.pointsInSpace && pointsInSpace.isNotEmpty) ||
      (kind == PlotKind.line && along.isNotEmpty) ||
      ((kind == PlotKind.vector ||
              kind == PlotKind.matrix ||
              kind == PlotKind.eigen) &&
          linear != null);
}

/// The slots of the variables a plot is worked out over, before its
/// sliders'.
abstract final class PlotSlots {
  static const int x = 0;
  static const int y = 1;
  static const int t = 2;
  static const int theta = 3;

  /// In space: z, and what a surface's u and v are.
  static const int z = 4;
  static const int u = 5;
  static const int v = 6;

  /// The first slider's.
  static const int sliders = 7;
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
  List<double> get values => <double>[
    for (var slot = 0; slot < PlotSlots.sliders; slot++) 0,
    ...sliderValues,
  ];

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

  /// Names that stand for vectors or matrices — or numbers worked out
  /// from them — and what they stand for, compiled as they are needed.
  final Set<String> _linearNames = <String>{};
  final Map<String, MathNode> _linearDefs = <String, MathNode>{};
  final Map<String, LinearValue> _linearCompiled = <String, LinearValue>{};
  final Set<String> _linearCompiling = <String>{};

  /// The names of the functions the formulas define.
  final Set<String> _functionNames = <String>{};

  /// The names plotted over, which are never sliders.
  late final Set<String> _plotted = data.inSpace
      ? const <String>{'x', 'y', 'z', 't', 'u', 'v'}
      : const <String>{'x', 'y', 'r', 't', 'θ'};

  /// How many coordinates a point has.
  late final int _coordinates = data.inSpace ? 3 : 2;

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
    _findLinear();
    // What the formulas define comes first, as it may be used above where
    // it is defined.
    for (final tree in _trees) {
      if (tree == null) continue;
      _define(tree);
    }
    final items = <PlotItem>[for (var i = 0; i < _trees.length; i++) _item(i)];
    return PlotGraph._(items, _sliderNames, _sliderValues, _missing);
  }

  /// The names that stand for vectors and matrices: those defined by
  /// them, and by others that are.
  void _findLinear() {
    final definitions = <String, MathNode>{};
    for (final tree in _trees) {
      if (tree case BinaryNode(operatorLatex: '=', :final left, :final right)) {
        if (_functionHead(left) case (final name, _)?) {
          _functionNames.add(name);
          continue;
        }
        final name = nameOf(left);
        if (name == null || isPoints(right, coordinates: _coordinates)) {
          continue;
        }
        // u and v may be vectors, though surfaces are drawn over them.
        if (_plotted.contains(name) && name != 'u' && name != 'v') continue;
        definitions[name] = right;
      }
    }
    for (var changed = true; changed;) {
      changed = false;
      for (final MapEntry(key: name, value: right) in definitions.entries) {
        if (!_linearNames.contains(name) && _involves(right)) {
          _linearNames.add(name);
          _linearDefs[name] = right;
          changed = true;
        }
      }
    }
  }

  bool _involves(MathNode node) => involvesLinear(
    node,
    isLinear: _linearNames.contains,
    isFunction: _functionNames.contains,
  );

  /// Every name plotted over, by its slot.
  Map<String, int> get _allPlotted => data.inSpace
      ? const <String, int>{
          'x': PlotSlots.x,
          'y': PlotSlots.y,
          'z': PlotSlots.z,
          't': PlotSlots.t,
          'u': PlotSlots.u,
          'v': PlotSlots.v,
        }
      : const <String, int>{
          'x': PlotSlots.x,
          'y': PlotSlots.y,
          't': PlotSlots.t,
          'θ': PlotSlots.theta,
        };

  /// The vector, matrix or number [name] stands for, if it is one of
  /// those.
  LinearValue? _linearLookup(String name) {
    if (!_linearNames.contains(name)) return null;
    if (_linearCompiled[name] case final done?) return done;
    if (!_linearCompiling.add(name)) {
      throw PlotError('$name is defined by itself.');
    }
    try {
      final plotted = <String, int>{..._allPlotted}
        ..removeWhere((key, _) => _linearNames.contains(key));
      return _linearCompiled[name] = LinearCompiler(
        _scope(plotted),
        lookup: _linearLookup,
      ).compile(_linearDefs[name]!);
    } finally {
      _linearCompiling.remove(name);
    }
  }

  /// What a part of a formula with vectors or matrices in it works out to,
  /// where a number is wanted.
  Expr? _linearHook(MathNode node, Scope scope) {
    if (!_involves(node)) return null;
    final value = LinearCompiler(scope, lookup: _linearLookup).compile(node);
    if (value is ScalarValue) return value.expr;
    throw const PlotError(
      'A vector or matrix stands where a number is wanted.',
    );
  }

  void _define(MathNode tree) {
    if (tree case BinaryNode(operatorLatex: '=', :final left, :final right)) {
      if (_functionHead(left) case (final name, final parameters)?) {
        _functions[name] = UserFunction(name, parameters, right);
        return;
      }
      final name = nameOf(left);
      if (name != null && _linearNames.contains(name)) return;
      if (name == null || _plotted.contains(name)) return;
      if (_mentionsPlotted(right) ||
          isPoints(right, coordinates: _coordinates)) {
        return;
      }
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
      linear: _linearHook,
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
        linear: _linearHook,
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
    tree = pointsIn(tree, coordinates: _coordinates);
    if (_linearItem(index, tree) case final item?) return item;
    if (data.inSpace) return _inSpace(index, tree);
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
        if (leftName != null &&
            !_plotted.contains(leftName) &&
            !_mentionsPlotted(right)) {
          return _setting(index, leftName, right);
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

  /// A formula of vectors or matrices: a vector, a matrix, a line or a
  /// curve, a matrix's eigenvalues, or a number defined from them. Null for
  /// any other formula, which is read as it always was — with vectors and
  /// matrices in it worked out where they stand.
  PlotItem? _linearItem(int index, MathNode tree) {
    String? name;
    var body = tree;
    if (tree case BinaryNode(operatorLatex: '=', :final left, :final right)) {
      final defined = nameOf(left);
      if (defined == null || !_linearNames.contains(defined)) return null;
      if (_functionHead(left) != null) return null;
      name = defined;
      body = right;
    } else if (isComparison(tree) ||
        tree is ListNode ||
        (tree is FencedNode && tree.left == '(' && tree.child is ListNode) ||
        !_involves(tree)) {
      return null;
    }
    if (_eigenOf(body) case final of?) {
      final value = LinearCompiler(
        _scope(const <String, int>{}),
        lookup: _linearLookup,
      ).compile(of);
      if (value is! MatrixValue || !value.isSquare) {
        throw const PlotError('eig takes a square matrix.');
      }
      return PlotItem(
        index: index,
        kind: PlotKind.eigen,
        name: name,
        linear: value,
        worked: true,
      );
    }
    final value = name != null
        ? _linearLookup(name)!
        : LinearCompiler(
            _scope(_allPlotted),
            lookup: _linearLookup,
          ).compile(body);
    // A matrix or vector written out is not shown again beside it.
    final worked =
        !isMatrix(body) &&
        !(body is FencedNode && body.left == '(' && body.child is ListNode);
    switch (value) {
      case ScalarValue(:final expr):
        if (name == null) return null;
        return PlotItem(
          index: index,
          kind: PlotKind.value,
          name: name,
          value: expr,
        );
      case final MatrixValue matrix:
        return PlotItem(
          index: index,
          kind: PlotKind.matrix,
          name: name,
          linear: matrix,
          worked: worked,
        );
      case final VectorValue vector:
        return _vector(index, name, vector, worked: worked);
    }
  }

  /// `eig(A)`: what it is of.
  static MathNode? _eigenOf(MathNode node) => switch (node) {
    ApplicationNode(:final function, :final argument)
        when function is SymbolNode && function.latex == eigLatex =>
      argument,
    SequenceNode(:final children)
        when children.length >= 2 &&
            children.first is SymbolNode &&
            (children.first as SymbolNode).latex == eigLatex =>
      children.length == 2 ? children[1] : SequenceNode(children.sublist(1)),
    _ => null,
  };

  /// A vector: an arrow; with t, a line, or a curve.
  PlotItem _vector(
    int index,
    String? name,
    VectorValue vector, {
    required bool worked,
  }) {
    final dimensions = _coordinates;
    final plotted = data.inSpace
        ? const <int>[PlotSlots.x, PlotSlots.y, PlotSlots.z]
        : const <int>[PlotSlots.x, PlotSlots.y];
    if (plotted.any(vector.mentions)) {
      throw const PlotError('A vector is drawn from numbers, sliders and t.');
    }
    if (!vector.mentions(PlotSlots.t)) {
      return PlotItem(
        index: index,
        kind: PlotKind.vector,
        name: name,
        linear: vector,
        worked: worked,
      );
    }
    if (vector.length != dimensions) {
      throw PlotError(
        data.inSpace
            ? 'A line or curve in space has three parts.'
            : 'A line or curve in the plane has two parts; in 3D, three.',
      );
    }
    if (lineOf(vector, PlotSlots.t) case (final along, final direction)?) {
      return PlotItem(
        index: index,
        kind: PlotKind.line,
        name: name,
        along: along,
        direction: direction,
      );
    }
    final parts = vector.parts;
    return PlotItem(
      index: index,
      kind: data.inSpace ? PlotKind.curveInSpace : PlotKind.parametric,
      name: name,
      program: _program(parts[0]),
      second: _program(parts[1]),
      third: data.inSpace ? _program(parts[2]) : null,
    );
  }

  /// `a = 2`, a slider, or `b = 2a`, a value.
  PlotItem _setting(int index, String name, MathNode right) {
    if (_sliderNames.contains(name) && literalOf(right) != null) {
      return PlotItem(
        index: index,
        kind: PlotKind.slider,
        name: name,
        value: Var(PlotSlots.sliders + _sliderNames.indexOf(name), name),
      );
    }
    final value = _value(name);
    if (value == null) {
      // Compiled again for its error.
      Compiler(_scope(const <String, int>{})).compile(right);
    }
    return PlotItem(
      index: index,
      kind: PlotKind.value,
      name: name,
      value: value,
    );
  }

  /// A formula of a plot in space.
  PlotItem _inSpace(int index, MathNode tree) {
    Expr compile(MathNode node, Map<String, int> plotted) =>
        Compiler(_scope(plotted)).compile(node);
    const ofXY = <String, int>{'x': PlotSlots.x, 'y': PlotSlots.y};
    const ofYZ = <String, int>{'y': PlotSlots.y, 'z': PlotSlots.z};
    const ofXZ = <String, int>{'x': PlotSlots.x, 'z': PlotSlots.z};
    PlotItem surface(int axis, Expr expr, {String? name}) => PlotItem(
      index: index,
      kind: PlotKind.surface,
      axis: axis,
      name: name,
      program: _program(expr),
    );

    switch (tree) {
      case BinaryNode(operatorLatex: '=', :final left, :final right):
        if (_functionHead(left) case (final name, final parameters)?) {
          if (parameters.length != 2) {
            return PlotItem(index: index, kind: PlotKind.function, name: name);
          }
          // Drawn over x and y, whatever its parameters are called.
          final body = Compiler(
            _scope(ofXY).binding(<String, Expr>{
              parameters[0]: const Var(PlotSlots.x, 'x'),
              parameters[1]: const Var(PlotSlots.y, 'y'),
            }),
          ).compile(right);
          return surface(2, body, name: name);
        }
        final leftName = nameOf(left);
        if (leftName != null &&
            !_plotted.contains(leftName) &&
            isPoints(right, coordinates: 3)) {
          final named = _inSpace(index, pointsIn(right, coordinates: 3));
          return PlotItem(
            index: index,
            kind: named.kind,
            name: leftName,
            program: named.program,
            second: named.second,
            third: named.third,
            pointsInSpace: named.pointsInSpace,
          );
        }
        if (leftName != null &&
            !_plotted.contains(leftName) &&
            !namesIn(right).any(_plotted.contains)) {
          return _setting(index, leftName, right);
        }
        final rightName = nameOf(right);
        final leftNames = namesIn(left);
        final rightNames = namesIn(right);
        for (final (axis, name, over)
            in const <(int, String, Map<String, int>)>[
              (2, 'z', ofXY),
              (0, 'x', ofYZ),
              (1, 'y', ofXZ),
            ]) {
          if (leftName == name && !rightNames.contains(name)) {
            return surface(axis, compile(right, over));
          }
          if (rightName == name && !leftNames.contains(name)) {
            return surface(axis, compile(left, over));
          }
        }
        const ofXYZ = <String, int>{
          'x': PlotSlots.x,
          'y': PlotSlots.y,
          'z': PlotSlots.z,
        };
        return PlotItem(
          index: index,
          kind: PlotKind.surfaceOfEquation,
          program: _program(
            op2(Fn2.sub, compile(left, ofXYZ), compile(right, ofXYZ)),
          ),
        );
      case BinaryNode(:final operatorLatex, :final left, :final right)
          when _inequalities.containsKey(operatorLatex):
        if (isComparison(left) || isComparison(right)) {
          throw const PlotError(
            'An inequality has two sides: z < x², not 0 < z < x².',
          );
        }
        final (strict, leftSmaller) = _inequalities[operatorLatex]!;
        final (small, large) = leftSmaller ? (left, right) : (right, left);
        const ofXYZ = <String, int>{
          'x': PlotSlots.x,
          'y': PlotSlots.y,
          'z': PlotSlots.z,
        };
        // Within it, the smaller side less the larger is below 0.
        return PlotItem(
          index: index,
          kind: PlotKind.volume,
          program: _program(
            op2(Fn2.sub, compile(small, ofXYZ), compile(large, ofXYZ)),
          ),
          inequality: PlotInequality(
            along: PlotKind.surfaceOfEquation,
            below: true,
            strict: strict,
          ),
        );
      case FencedNode(left: '(', child: ListNode()):
        return _triples(index, <MathNode>[tree]);
      case ListNode(:final items)
          when items.every(
            (item) => item is FencedNode && item.child is ListNode,
          ):
        return _triples(index, items);
      default:
        final names = namesIn(tree);
        if (names.contains('z')) {
          throw const PlotError('A surface is z = f(x, y): put = in it.');
        }
        if (names.contains('x') || names.contains('y')) {
          return surface(2, compile(tree, ofXY));
        }
        final value = compile(tree, const <String, int>{});
        return PlotItem(index: index, kind: PlotKind.value, value: value);
    }
  }

  /// `(x(t), y(t), z(t))`, `(x(u, v), y(u, v), z(u, v))`, or points in
  /// space.
  PlotItem _triples(int index, List<MathNode> groups) {
    final items = <List<MathNode>>[
      for (final group in groups)
        switch (group) {
          FencedNode(child: ListNode(:final items)) => items,
          _ => const <MathNode>[],
        },
    ];
    if (items.any((triple) => triple.length != 3)) {
      throw const PlotError(
        'A point in space has three coordinates: (1, 2, 3).',
      );
    }
    bool uses(String name) => items.any(
      (triple) => triple.any((part) => namesIn(part).contains(name)),
    );
    final Map<String, int> over;
    final PlotKind kind;
    if (uses('u') || uses('v')) {
      over = const <String, int>{'u': PlotSlots.u, 'v': PlotSlots.v};
      kind = PlotKind.surfaceOfUV;
    } else if (uses('t')) {
      over = const <String, int>{'t': PlotSlots.t};
      kind = PlotKind.curveInSpace;
    } else {
      final scope = _scope(const <String, int>{});
      return PlotItem(
        index: index,
        kind: PlotKind.pointsInSpace,
        pointsInSpace: <(Expr, Expr, Expr)>[
          for (final triple in items)
            (
              Compiler(scope).compile(triple[0]),
              Compiler(scope).compile(triple[1]),
              Compiler(scope).compile(triple[2]),
            ),
        ],
      );
    }
    if (items.length != 1) {
      throw const PlotError(
        'A curve or a surface is one triple: (cos t, sin t, t).',
      );
    }
    final triple = items.single;
    Program part(int i) => _program(Compiler(_scope(over)).compile(triple[i]));
    return PlotItem(
      index: index,
      kind: kind,
      program: part(0),
      second: part(1),
      third: part(2),
    );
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

/// [node] with a point typed with commas and no spaces, `(1,2)`, read as
/// a point of [coordinates] — where a point is what is typed: the whole
/// formula, a list of points, or what a name is set to. The maths typing
/// reads `1,2` as the number 1.2, as a decimal comma, which elsewhere it
/// is; within a point, only where that makes the point as long as it is.
MathNode pointsIn(MathNode node, {int coordinates = 2}) {
  MathNode one(MathNode node) {
    if (node case FencedNode(left: '(', :final right, :final child)) {
      final items = child is ListNode ? child.items : <MathNode>[child];
      if (items.length == coordinates) return node;
      final split = <MathNode>[];
      for (final item in items) {
        if (item case NumberNode(:final text) when text.contains(',')) {
          final parts = text.split(',');
          if (!parts.every((part) => double.tryParse(part) != null)) {
            return node;
          }
          split.addAll(parts.map(NumberNode.new));
        } else {
          split.add(item);
        }
      }
      if (split.length == coordinates) {
        return FencedNode('(', right, ListNode(split));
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
bool isPoints(MathNode node, {int coordinates = 2}) {
  final points = pointsIn(node, coordinates: coordinates);
  return switch (points) {
    FencedNode(left: '(', child: ListNode(:final items)) =>
      items.length == coordinates,
    ListNode(:final items) => items.every(
      (item) => item is FencedNode && item.child is ListNode,
    ),
    _ => false,
  };
}
