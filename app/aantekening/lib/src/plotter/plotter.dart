/// The plotter: functions typed as formulas are, down its side, drawn
/// beside them as they are typed — on a pane summoned over the page, as the
/// picker is.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart' hide BoxShape;
import 'package:aantekening_math/aantekening_math.dart';
import 'package:aantekening_plot/aantekening_plot.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../commands/typing_keys.dart';
import '../editor/text/formula_source.dart';
import '../editor/text/math_syntax.dart';
import '../editor/trackpad.dart';
import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/floating_pane.dart';
import '../look/marks.dart';
import '../look/motion.dart';
import '../look/panel.dart';
import '../look/tones.dart';
import '../preferences.dart';

part 'plotter_rows.dart';
part 'plotter_view.dart';

/// The colours formulas are drawn in, one after another as they are added.
final List<Color> plotColors = <Color>[
  for (final color in PlotEntry.palette) Color(color),
];

/// The plot the plotter shows, kept between sessions: what was being
/// plotted is there again the next time it opens — in the plane and in
/// space each, and which of them was shown.
class PlotterController extends Notifier<PlotData> {
  static const String _planeKey = 'plotter.plot';
  static const String _spaceKey = 'plotter.space';
  static const String _inSpaceKey = 'plotter.inSpace';

  static String _keyOf(PlotData data) => data.inSpace ? _spaceKey : _planeKey;

  /// How long after the last change it is saved.
  static const Duration _settle = Duration(milliseconds: 400);

  Timer? _saving;

  static const PlotData blank = PlotData(
    entries: <PlotEntry>[PlotEntry(latex: '', color: 0xFF2D70B3)],
  );

  /// One empty formula, in space.
  static const PlotData blankInSpace = PlotData(
    entries: <PlotEntry>[PlotEntry(latex: '', color: 0xFF2D70B3)],
    inSpace: true,
  );

  @override
  PlotData build() {
    ref.onDispose(() => _saving?.cancel());
    final inSpace = ref.preference(_inSpaceKey) == true;
    return _read(ref.preference(inSpace ? _spaceKey : _planeKey), inSpace);
  }

  static PlotData _read(Object? saved, bool inSpace) {
    final empty = inSpace ? blankInSpace : blank;
    if (saved is! Map) return empty;
    final data = PlotData.fromJson(saved.cast<String, Object?>());
    return data.entries.isEmpty ? empty : data.copyWith(inSpace: inSpace);
  }

  /// Shows the plot in space, or the one in the plane: each as it was
  /// left.
  void setInSpace(bool inSpace) {
    if (state.inSpace == inSpace) return;
    _saving?.cancel();
    ref
      ..savePreference(_keyOf(state), state.toJson())
      ..savePreference(_inSpaceKey, inSpace ? true : null);
    final saved = ref
        .read(preferencesProvider)
        .value?[inSpace ? _spaceKey : _planeKey];
    state = _read(saved, inSpace);
  }

  /// Makes [data] the plot, saved once changes settle — a plot panned is
  /// changed at every frame.
  void _set(PlotData data) {
    state = data;
    _saving?.cancel();
    _saving = Timer(
      _settle,
      () => ref.savePreference(_keyOf(data), data.toJson()),
    );
  }

  void _entries(List<PlotEntry> Function(List<PlotEntry> entries) change) =>
      _set(state.copyWith(entries: change(List<PlotEntry>.of(state.entries))));

  void setLatex(int index, String latex) {
    if (state.entries[index].latex == latex) return;
    _entries(
      (entries) => entries..[index] = entries[index].copyWith(latex: latex),
    );
  }

  /// Adds [latex] at [index], or at the end, in the next colour.
  void add({int? index, String latex = ''}) => _entries(
    (entries) => entries
      ..insert(
        index ?? entries.length,
        PlotEntry(latex: latex, color: nextColor(entries).toARGB32()),
      ),
  );

  /// Takes away the formula at [index]; the last is emptied rather.
  void remove(int index) => _entries(
    (entries) => entries.length == 1
        ? <PlotEntry>[entries.single.copyWith(latex: '')]
        : (entries..removeAt(index)),
  );

  void toggleHidden(int index) => _entries(
    (entries) =>
        entries
          ..[index] = entries[index].copyWith(hidden: !entries[index].hidden),
  );

  /// Gives the formula at [index] the colour after its own.
  void nextColorOf(int index) => _entries((entries) {
    final at = plotColors.indexWhere(
      (color) => color.toARGB32() == entries[index].color,
    );
    final color = plotColors[(at + 1) % plotColors.length];
    return entries..[index] = entries[index].copyWith(color: color.toARGB32());
  });

  void setWindow(PlotWindow window) => _set(state.copyWith(window: window));

  /// The plane shown from −10 to 10 across again.
  void resetWindow() => setWindow(PlotWindow.standard);

  void setSlider(PlotSlider slider) => _set(
    state.copyWith(
      sliders: <PlotSlider>[
        for (final kept in state.sliders)
          if (kept.name != slider.name) kept,
        slider,
      ],
    ),
  );

  /// Everything taken away: one empty formula, the plane as it starts.
  void clear() => _set(state.inSpace ? blankInSpace : blank);

  /// The box and the view of a plot in space.
  void setSpace(PlotBox box, PlotCamera camera) =>
      _set(state.copyWith(box: box, camera: camera));

  /// The colour least used among [entries], the first of those.
  static Color nextColor(List<PlotEntry> entries) {
    final uses = <int, int>{
      for (final color in plotColors) color.toARGB32(): 0,
    };
    for (final entry in entries) {
      uses.update(entry.color, (n) => n + 1, ifAbsent: () => 0);
    }
    var best = plotColors.first;
    for (final color in plotColors) {
      if (uses[color.toARGB32()]! < uses[best.toARGB32()]!) best = color;
    }
    return best;
  }
}

final plotterProvider = NotifierProvider<PlotterController, PlotData>(
  PlotterController.new,
);

/// Opens the plotter.
/// Puts a plot on the page: drawn from its formulas, or, [asPicture], as a
/// picture of it as it is shown, [size] large.
typedef PlotInsert = Future<void> Function(
  PlotData plot, {
  required bool asPicture,
  required Size size,
});

/// Opens the plotter; with [onInsert], what is plotted can be put on the
/// page.
Future<void> showPlotter(BuildContext context, {PlotInsert? onInsert}) =>
    showAppDialog<void>(
      context: context,
      builder: (_) => Plotter(onInsert: onInsert),
    );

/// Opens [plot], a plot on the page, in the plotter, telling [onChanged]
/// of every change made to it there.
///
/// With [onAddNew], what is plotted can be put on the page as a plot of
/// its own instead, the plot opened left as it was.
Future<void> editPlot(
  BuildContext context, {
  required PlotData plot,
  required ValueChanged<PlotData> onChanged,
  ValueChanged<PlotData>? onAddNew,
}) => showAppDialog<void>(
  context: context,
  builder: (_) => ProviderScope(
    overrides: [
      plotterProvider.overrideWith(() => _PlotOnPage(plot, onChanged)),
    ],
    child: Plotter(onPage: true, onAddNew: onAddNew),
  ),
);

/// The plot of an element on the page, in the plotter: changed there, it
/// is changed on the page, rather than kept as the plotter's own.
class _PlotOnPage extends PlotterController {
  _PlotOnPage(this._plot, this._onChanged);

  final PlotData _plot;
  final ValueChanged<PlotData> _onChanged;

  @override
  PlotData build() => _plot.entries.isEmpty
      ? (_plot.inSpace
            ? PlotterController.blankInSpace
            : PlotterController.blank)
      : _plot;

  @override
  void _set(PlotData data) {
    state = data;
    _onChanged(data);
  }

  /// The same formulas, drawn in the plane or in space.
  @override
  void setInSpace(bool inSpace) => _set(state.copyWith(inSpace: inSpace));
}

/// [latex] as it is typed in [syntax].
String plotSourceOf(String latex, MathMode syntax) =>
    FormulaSource.sourceIn(syntax, latex);

/// What is typed, [source] in [syntax], as the LaTeX it is kept as.
String plotLatexOf(String source, MathMode syntax) =>
    syntax == MathMode.latex || source.trim().isEmpty
    ? source
    : LinearMath.translate(source).latex;

/// [value] written short: to the hundredth, without zeros at its end.
String plotNumber(double value) {
  var text = value.toStringAsFixed(2);
  if (text.contains('.')) {
    text = text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
  return text == '-0' ? '0' : text;
}

/// [value] as LaTeX, as [plotResult] writes it.
String plotLatexNumber(double value) {
  final text = plotResult(value).replaceAll('−', '-');
  final power = RegExp(r'·10\^(-?\d+)$').firstMatch(text);
  if (power == null) return text == '∞' ? r'\infty' : text;
  return '${text.substring(0, power.start)} \\cdot 10^{${power.group(1)}}';
}

/// [numbers], a vector's or a matrix's, as a matrix in LaTeX.
String plotMatrixLatex(List<List<double>> numbers) =>
    r'\begin{pmatrix} ' +
    numbers.map((row) => row.map(plotLatexNumber).join(' & ')).join(r' \\ ') +
    r' \end{pmatrix}';

/// [value], a formula's result, as it is shown: to seven significant
/// digits — so 62.99999999999987 is 63 — very large and very small ones as
/// powers of ten.
String plotResult(double value) {
  if (value.isNaN) return 'undefined';
  if (value.isInfinite) return value > 0 ? '∞' : '−∞';
  if (value == 0) return '0';
  final size = value.abs();
  String trim(String text) => text.contains('.')
      ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : text;
  final String text;
  if (size >= 1e9 || size < 1e-6) {
    final parts = value.toStringAsExponential(6).split('e');
    final exponent = int.parse(parts[1]);
    text = '${trim(parts[0])}·10^$exponent';
  } else {
    text = trim(double.parse(value.toStringAsPrecision(7)).toString());
  }
  return text.replaceAll('-', '−');
}

/// The plotter itself: the formulas down its side, the plot beside them.
class Plotter extends ConsumerStatefulWidget {
  const Plotter({this.onInsert, this.onPage = false, this.onAddNew, super.key});

  /// Puts what is plotted on the page; null where there is no page.
  final PlotInsert? onInsert;

  /// Puts what is plotted on the page as another plot, the one opened
  /// left as it was; for a plot on the page.
  final ValueChanged<PlotData>? onAddNew;

  /// Whether it shows a plot on the page, which it changes there.
  final bool onPage;

  @override
  ConsumerState<Plotter> createState() => _PlotterState();
}

class _PlotterState extends ConsumerState<Plotter> {
  /// The rows, each known by a number of its own while it is in the plotter,
  /// so that its field and caret stay with it as rows come and go.
  final List<int> _ids = <int>[];
  int _nextId = 0;
  final Map<int, FocusNode> _focus = <int, FocusNode>{};

  /// The plot's formulas, read, while they are as they were.
  PlotGraph? _graph;
  List<PlotEntry>? _readFrom;
  bool? _readInSpace;

  /// Ticks as a slider is dragged: the plot drawn again, nothing built.
  final ValueNotifier<int> _sliding = ValueNotifier<int>(0);

  /// The slider being dragged, and its value, until it is written into its
  /// formula.
  ({int index, String name, double value})? _dragging;
  Timer? _writing;

  @override
  void dispose() {
    _writing?.cancel();
    _sliding.dispose();
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// How large the plot is shown.
  Size _viewSize = const Size(640, 400);

  /// Puts [data] on the page — as it is shown, with the view where it was
  /// left — and goes.
  Future<void> _insert(
    PlotInsert insert,
    PlotData data, {
    required bool asPicture,
  }) async {
    // A view moved a moment ago is not yet told.
    final shown = ref.read(plotterProvider);
    final navigator = Navigator.of(context);
    await insert(shown, asPicture: asPicture, size: _viewSize);
    if (mounted) navigator.pop();
  }

  /// Zooms the plot from its buttons.
  final PlotViewController _view = PlotViewController();

  /// Whether what can be typed is shown over the plot.
  bool _reference = false;

  /// Zooms the plot in space from its buttons.
  final SpaceViewController _space = SpaceViewController();

  /// Whether the plot shown is in space: its rows are made again when it
  /// changes.
  bool? _shownInSpace;

  /// How far a touchpad's pan moves the plot, as it moves the page.
  final double _trackpadPanScale = trackpadPanScale();

  PlotterController get _plot => ref.read(plotterProvider.notifier);

  /// As many ids as there are [entries].
  void _fit(int entries) {
    while (_ids.length < entries) {
      _ids.add(_nextId++);
    }
    if (_ids.length > entries) _ids.removeRange(entries, _ids.length);
  }

  FocusNode _focusOf(int id) =>
      _focus.putIfAbsent(id, () => FocusNode(debugLabel: 'plot row $id'));

  void _focusRow(int index) {
    if (index < 0 || index >= _ids.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && index < _ids.length) _focusOf(_ids[index]).requestFocus();
    });
  }

  /// A row added after [index], with the keys.
  void _addAfter(int index) {
    _ids.insert(index + 1, _nextId++);
    _plot.add(index: index + 1);
    _focusRow(index + 1);
  }

  void _remove(int index) {
    final entries = ref.read(plotterProvider).entries.length;
    if (entries > 1) {
      _focus.remove(_ids.removeAt(index))?.dispose();
    }
    _plot.remove(index);
    _focusRow(math.max(0, index - 1));
  }

  /// A slider for each name in [names], set to 1.
  void _addSliders(List<String> names) {
    for (final name in names) {
      _ids.add(_nextId++);
      _plot.add(latex: '$name=1');
    }
  }

  void _slide(int index, String name, double value) {
    final graph = _graph;
    if (graph == null) return;
    graph.setSlider(name, value);
    _sliding.value++;
    setState(() => _dragging = (index: index, name: name, value: value));
    // Written into its formula once it rests a moment, which reads the plot
    // again; while it moves, only the sliders' values change.
    _writing?.cancel();
    _writing = Timer(const Duration(milliseconds: 250), () {
      final dragging = _dragging;
      if (dragging == null || !mounted) return;
      _dragging = null;
      _plot.setLatex(
        dragging.index,
        '${dragging.name}=${plotNumber(dragging.value)}',
      );
    });
  }

  PlotGraph _read(PlotData data) {
    final graph = _graph;
    // The same formulas are read otherwise in space: a plot on the page
    // keeps them as they were when it is turned to 3D or back.
    if (graph != null &&
        identical(_readFrom, data.entries) &&
        _readInSpace == data.inSpace) {
      return graph;
    }
    _readFrom = data.entries;
    _readInSpace = data.inSpace;
    return _graph = PlotGraph.of(data);
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(plotterProvider);
    if (data.inSpace != _shownInSpace) {
      // Another plot's rows: none of the last one's stays.
      _shownInSpace = data.inSpace;
      _ids.clear();
      for (final node in _focus.values) {
        node.dispose();
      }
      _focus.clear();
      _dragging = null;
    }
    _fit(data.entries.length);
    final graph = _read(data);
    final tones = context.tones;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: FloatingPane(
        pane: Pane.plotter,
        natural: (area) => BoxConstraints.tightFor(
          width: math.min(area.width, _width),
          height: math.min(area.height, _height),
        ),
        position: (area, size) => Offset(
          (area.width - size.width) / 2,
          math.max(0, (area.height - size.height) / 3),
        ),
        minSize: const Size(520, 320),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PaneDragArea(child: _header(data)),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SizedBox(width: _rowsWidth, child: _rows(data, graph)),
                    VerticalDivider(width: 1, color: tones.line),
                    Expanded(child: ClipRRect(child: _picture(data, graph))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// What the plot is and what can be done with it.
  Widget _header(PlotData data) => PaneHeader(
    title: widget.onPage ? 'Editing the plot on the page' : 'Plotter',
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SmallButton(
          _reference ? 'Hide notation' : 'Notation',
          tooltip:
              'What can be typed: derivatives, integrals, '
              'sums, pieces, regions',
          onPressed: () => setState(() => _reference = !_reference),
        ),
        SmallButton(
          'Clear all',
          tooltip: 'Every formula taken away',
          onPressed: () {
            _ids.clear();
            for (final node in _focus.values) {
              node.dispose();
            }
            _focus.clear();
            _view.letGo();
            _plot.clear();
            _focusRow(0);
          },
        ),
        if (widget.onInsert case final insert?) ...<Widget>[
          const SizedBox(width: 8),
          PillButton(
            'Put on page',
            lit: true,
            tooltip:
                'Drawn from its formulas, opened here '
                'again with a double click',
            onPressed: () => unawaited(_insert(insert, data, asPicture: false)),
          ),
          const SizedBox(width: 6),
          PillButton(
            'As picture',
            tooltip: 'A picture of it as it is shown',
            onPressed: () => unawaited(_insert(insert, data, asPicture: true)),
          ),
        ],
        if (widget.onAddNew case final addNew?) ...<Widget>[
          const SizedBox(width: 8),
          PillButton(
            'Add as new plot',
            tooltip:
                'Put this on the page as another plot, and '
                'leave the one opened as it was',
            onPressed: () {
              final navigator = Navigator.of(context);
              addNew(ref.read(plotterProvider));
              navigator.pop();
            },
          ),
        ],
        if (widget.onPage) ...<Widget>[
          const SizedBox(width: 6),
          PillButton(
            'Done',
            lit: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ],
    ),
  );

  /// The formulas, one beneath another, and what they lack.
  Widget _rows(PlotData data, PlotGraph graph) {
    final syntax = ref.watch(mathSyntaxProvider);
    final tones = context.tones;
    final dragging = _dragging;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 4),
      children: <Widget>[
        // What it is a plot in, and how its formulas are
        // typed.
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: <Widget>[
              TabRow<bool>(
                choices: const <bool>[false, true],
                selected: data.inSpace,
                labelOf: (inSpace) => inSpace ? '3D' : '2D',
                tooltipOf: (inSpace) => inSpace
                    ? 'In space: surfaces, volumes, '
                          'curves and points in three '
                          'dimensions'
                    : 'In the plane',
                onSelected: _plot.setInSpace,
              ),
              const MathSyntaxToggle(),
            ],
          ),
        ),
        Divider(height: 1, color: tones.line),
        for (var i = 0; i < data.entries.length; i++)
          _PlotRow(
            key: ValueKey<int>(_ids[i]),
            entry: data.entries[i],
            item: i < graph.items.length ? graph.items[i] : null,
            slider: _sliderOf(data, graph, i),
            sliderValue: dragging != null && dragging.index == i
                ? dragging.value
                : _valueOf(graph, i),
            result: _resultOf(graph, i),
            worked: _workedOf(graph, i),
            syntax: syntax,
            focusNode: _focusOf(_ids[i]),
            // A plot begun has its formula typed at once.
            autofocus:
                data.entries.length == 1 &&
                data.entries.single.latex.trim().isEmpty,
            onChanged: (latex) => _plot.setLatex(i, latex),
            onEnter: () => _addAfter(i),
            onRemove: () => _remove(i),
            onUp: () => _focusRow(i - 1),
            onDown: () => _focusRow(i + 1),
            onDot: () => _plot.toggleHidden(i),
            onColor: () => _plot.nextColorOf(i),
            onSlide: (name, value) => _slide(i, name, value),
          ),
        if (graph.missing.isNotEmpty)
          _Missing(names: graph.missing, onAdd: _addSliders),
        _NewRow(onPressed: () => _addAfter(data.entries.length - 1)),
      ],
    );
  }

  /// The plot itself, and what lies over it.
  Widget _picture(PlotData data, PlotGraph graph) => Stack(
    fit: StackFit.expand,
    children: <Widget>[
      // How large the plot is shown, for a picture
      // of it.
      LayoutBuilder(
        builder: (context, constraints) {
          _viewSize = constraints.biggest;
          return const SizedBox.shrink();
        },
      ),
      if (data.inSpace)
        SpaceView(
          data: data,
          graph: graph,
          repaint: _sliding,
          onSpace: _plot.setSpace,
          trackpadPanScale: _trackpadPanScale,
          touchpadFingers: touchpadFingers,
          controller: _space,
          labelStyle: const TextStyle(
            fontFamily: Lettering.mono,
            fontSize: Lettering.small,
          ),
        )
      else
        PlotView(
          data: data,
          graph: graph,
          repaint: _sliding,
          onWindow: _plot.setWindow,
          trackpadPanScale: _trackpadPanScale,
          touchpadFingers: touchpadFingers,
          controller: _view,
          readoutStyle: const TextStyle(
            fontFamily: Lettering.mono,
            fontSize: Lettering.small,
          ),
        ),
      Positioned(
        top: 10,
        right: 10,
        child: _ZoomControls(
          inSpace: data.inSpace,
          onIn: () => data.inSpace ? _space.zoom(1.4) : _view.zoom(1.6),
          onOut: () =>
              data.inSpace ? _space.zoom(1 / 1.4) : _view.zoom(1 / 1.6),
          onWhole: () =>
              data.inSpace ? _space.reset() : _view.show(PlotWindow.standard),
        ),
      ),
      if (_reference)
        Positioned(left: 10, top: 10, child: _Notation(inSpace: data.inSpace)),
    ],
  );

  /// What the formula at [index] works out to, if it is a value of its
  /// own rather than something drawn or a slider.
  static double? _resultOf(PlotGraph graph, int index) {
    if (index >= graph.items.length) return null;
    final item = graph.items[index];
    if (item.kind != PlotKind.value) return null;
    return item.value?.evaluate(graph.values);
  }

  /// What a vector, a matrix or `eig` at [index] works out to, as LaTeX,
  /// if it is worked out rather than written down.
  static String? _workedOf(PlotGraph graph, int index) {
    if (index >= graph.items.length) return null;
    final item = graph.items[index];
    final linear = item.linear;
    if (!item.worked || linear == null) return null;
    final numbers = linear.evaluate(graph.values);
    if (item.kind == PlotKind.eigen) {
      return r'\lambda = ' +
          <String>[
            for (final (re, im) in eigenvalues(numbers))
              im == 0
                  ? plotLatexNumber(re)
                  : '${plotLatexNumber(re)} ${im < 0 ? '-' : '+'} '
                        '${plotLatexNumber(im.abs())}i',
          ].join(r',\ ');
    }
    return plotMatrixLatex(numbers);
  }

  /// The value of the slider the formula at [index] is, as it stands.
  static double? _valueOf(PlotGraph graph, int index) {
    final name = index < graph.items.length ? graph.items[index].name : null;
    final at = name == null ? -1 : graph.sliderNames.indexOf(name);
    return at < 0 ? null : graph.sliderValues[at];
  }

  /// The slider of the formula at [index], if it is one: how far it goes
  /// and the name it sets.
  static PlotSlider? _sliderOf(PlotData data, PlotGraph graph, int index) {
    if (index >= graph.items.length) return null;
    final item = graph.items[index];
    final name = item.name;
    if (item.kind != PlotKind.slider || name == null) return null;
    return data.slider(name) ?? PlotSlider(name: name);
  }

  static const double _width = 1240;
  static const double _height = 760;
  static const double _rowsWidth = 400;
}
