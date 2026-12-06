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

import '../editor/text/formula_source.dart';
import '../editor/text/math_syntax.dart';
import '../editor/trackpad.dart';
import '../look/appearance.dart';
import '../look/controls.dart';
import '../look/floating_pane.dart';
import '../look/glass.dart';
import '../look/icons.dart';
import '../look/marks.dart';
import '../look/motion.dart';
import '../look/tones.dart';
import '../preferences.dart';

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
    final syntax = ref.watch(mathSyntaxProvider);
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
    final dragging = _dragging;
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
        child: Glass(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PaneDragArea(
                child: PaneHeader(
                  title: widget.onPage
                      ? 'Editing the plot on the page'
                      : 'Plotter',
                  options: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ChoiceRow<bool>(
                        choices: const <bool>[false, true],
                        selected: data.inSpace,
                        compact: true,
                        labelOf: (inSpace) => inSpace ? '3D' : '2D',
                        tooltipOf: (inSpace) => inSpace
                            ? 'In space: surfaces, volumes, curves and '
                                  'points in three dimensions'
                            : 'In the plane',
                        onSelected: _plot.setInSpace,
                      ),
                      const SizedBox(width: 10),
                      const MathSyntaxToggle(),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SmallButton(
                        _reference ? 'Hide notation' : 'Notation',
                        tooltip:
                            'What can be typed: derivatives, integrals, '
                            'sums, pieces, regions',
                        onPressed: () =>
                            setState(() => _reference = !_reference),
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
                          onPressed: () => unawaited(
                            _insert(insert, data, asPicture: false),
                          ),
                        ),
                        const SizedBox(width: 6),
                        PillButton(
                          'As picture',
                          tooltip: 'A picture of it as it is shown',
                          onPressed: () =>
                              unawaited(_insert(insert, data, asPicture: true)),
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
                ),
              ),
              Divider(height: 1, color: tones.glassRim),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SizedBox(
                      width: _rowsWidth,
                      child: ListView(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        children: <Widget>[
                          for (var i = 0; i < data.entries.length; i++)
                            _PlotRow(
                              key: ValueKey<int>(_ids[i]),
                              entry: data.entries[i],
                              item: i < graph.items.length
                                  ? graph.items[i]
                                  : null,
                              slider: _sliderOf(data, graph, i),
                              sliderValue:
                                  dragging != null && dragging.index == i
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
                          _NewRow(
                            onPressed: () => _addAfter(data.entries.length - 1),
                          ),
                        ],
                      ),
                    ),
                    VerticalDivider(width: 1, color: tones.glassRim),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: const BorderRadius.only(
                          bottomRight: Radius.circular(Corners.panel),
                        ),
                        child: Stack(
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
                                labelStyle: TextStyle(
                                  fontFamily: InterfaceFont.mono.family,
                                  fontSize: 11.5,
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
                                readoutStyle: TextStyle(
                                  fontFamily: InterfaceFont.mono.family,
                                  fontSize: 12.5,
                                ),
                              ),
                            Positioned(
                              top: 10,
                              right: 10,
                              child: _ZoomControls(
                                inSpace: data.inSpace,
                                onIn: () => data.inSpace
                                    ? _space.zoom(1.4)
                                    : _view.zoom(1.6),
                                onOut: () => data.inSpace
                                    ? _space.zoom(1 / 1.4)
                                    : _view.zoom(1 / 1.6),
                                onWhole: () => data.inSpace
                                    ? _space.reset()
                                    : _view.show(PlotWindow.standard),
                              ),
                            ),
                            if (_reference)
                              Positioned(
                                left: 10,
                                top: 10,
                                child: _Notation(inSpace: data.inSpace),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The value of the slider the formula at [index] is, as it stands.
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

/// A formula of the plot: the dot of its colour, which hides and shows it,
/// down its side; the formula typeset in full, as a formula set apart is —
/// or, while it is edited, what is typed — and what it works out to or why
/// it cannot be drawn; and, for a slider, the slider.
class _PlotRow extends StatefulWidget {
  const _PlotRow({
    required this.entry,
    required this.item,
    required this.slider,
    required this.sliderValue,
    required this.result,
    required this.syntax,
    required this.focusNode,
    required this.autofocus,
    required this.onChanged,
    required this.onEnter,
    required this.onRemove,
    required this.onUp,
    required this.onDown,
    required this.onDot,
    required this.onColor,
    required this.onSlide,
    this.worked,
    super.key,
  });

  final PlotEntry entry;
  final PlotItem? item;
  final PlotSlider? slider;

  /// The slider's value: as it is dragged, ahead of its formula.
  final double? sliderValue;

  /// What it works out to, if it is a value rather than drawn.
  final double? result;

  /// What a vector or a matrix works out to, as LaTeX.
  final String? worked;
  final MathMode syntax;
  final FocusNode focusNode;
  final bool autofocus;
  final ValueChanged<String> onChanged;
  final VoidCallback onEnter;
  final VoidCallback onRemove;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onDot;
  final VoidCallback onColor;
  final void Function(String name, double value) onSlide;

  @override
  State<_PlotRow> createState() => _PlotRowState();
}

class _PlotRowState extends State<_PlotRow> {
  late final TextEditingController _controller = TextEditingController(
    text: plotSourceOf(widget.entry.latex, widget.syntax),
  );

  /// The LaTeX what is typed was last kept as: while the formula is that,
  /// what is typed stays as it was typed, rather than as the LaTeX would be
  /// written back.
  late String _keptAs = widget.entry.latex;

  bool _hovered = false;

  bool get _editing => widget.focusNode.hasFocus;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(_PlotRow old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      old.focusNode.removeListener(_onFocus);
      widget.focusNode.addListener(_onFocus);
    }
    if (widget.syntax != old.syntax || widget.entry.latex != _keptAs) {
      _keptAs = widget.entry.latex;
      final text = plotSourceOf(_keptAs, widget.syntax);
      _controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    _controller.dispose();
    super.dispose();
  }

  /// Typeset once it is left, the source once it is taken up again.
  void _onFocus() {
    if (!mounted) return;
    if (_editing) {
      // Taken up again: what is typed as it is kept now.
      final text = plotSourceOf(widget.entry.latex, widget.syntax);
      if (plotLatexOf(_controller.text, widget.syntax) != widget.entry.latex) {
        _controller.text = text;
      }
      _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );
    }
    setState(() {});
  }

  void _typed(String source) {
    _keptAs = plotLatexOf(source, widget.syntax);
    widget.onChanged(_keptAs);
  }

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final entry = widget.entry;
    final item = widget.item;
    final color = Color(entry.color);
    final error = item?.kind == PlotKind.error ? item?.error : null;
    final slider = widget.slider;
    final editing = _editing;
    final mono = InterfaceFont.mono.family;
    final field = CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.enter): widget.onEnter,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): widget.onEnter,
        const SingleActivator(LogicalKeyboardKey.arrowUp): widget.onUp,
        const SingleActivator(LogicalKeyboardKey.arrowDown): widget.onDown,
        const SingleActivator(LogicalKeyboardKey.escape):
            widget.focusNode.unfocus,
        const SingleActivator(
          LogicalKeyboardKey.backspace,
          control: true,
          shift: true,
        ): widget.onRemove,
      },
      // Out of sight while the formula is typeset, it keeps what is typed
      // and its caret, and takes the keys as soon as it is clicked.
      child: Offstage(
        offstage: !editing,
        child: TextField(
          controller: _controller,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          onChanged: _typed,
          style: TextStyle(fontFamily: mono, fontSize: 15, height: 1.4),
          decoration: const InputDecoration.collapsed(hintText: null),
        ),
      ),
    );
    final typeset = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.focusNode.requestFocus,
      child: Container(
        alignment: Alignment.centerLeft,
        constraints: const BoxConstraints(minHeight: 30),
        child: entry.latex.trim().isEmpty
            ? const SizedBox(height: 30)
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: MathView(
                  source: entry.latex,
                  mode: MathMode.latex,
                  textStyle: TextStyle(fontSize: 21, color: tones.text),
                ),
              ),
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        decoration: BoxDecoration(
          color: editing ? tones.selection.withValues(alpha: 0.35) : null,
          border: Border(
            bottom: BorderSide(color: tones.line),
            // The edge of the row edited, in its colour.
            left: BorderSide(
              color: editing ? color : const Color(0x00000000),
              width: 3,
            ),
          ),
        ),
        child: Stack(
          children: <Widget>[
            // The gutter's side, all the way down.
            Positioned(
              left: 40,
              top: 0,
              bottom: 0,
              child: SizedBox(width: 1, child: ColoredBox(color: tones.line)),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _Gutter(
                  color: color,
                  hidden: entry.hidden,
                  onDot: widget.onDot,
                  onColor: widget.onColor,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 10, 2, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (editing) field else ...<Widget>[field, typeset],
                        if (widget.result case final result?)
                          Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: SelectableText(
                                '= ${plotResult(result)}',
                                style: TextStyle(
                                  fontFamily: mono,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: tones.text,
                                ),
                              ),
                            ),
                          ),
                        if (widget.worked case final worked?)
                          Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: MathView(
                                source: '= $worked',
                                mode: MathMode.latex,
                                textStyle: TextStyle(
                                  fontSize: 18,
                                  color: tones.text,
                                ),
                              ),
                            ),
                          ),
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              error,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: tones.emphasis,
                              ),
                            ),
                          ),
                        if (slider != null) _sliderOf(slider),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 36,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      SizedBox(
                        height: 28,
                        child: _hovered || editing
                            ? IconButton(
                                tooltip: 'Take it away  (Ctrl+Shift+Backspace)',
                                visualDensity: VisualDensity.compact,
                                iconSize: 13,
                                onPressed: widget.onRemove,
                                icon: Icon(Icons.close, color: tones.muted),
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sliderOf(PlotSlider slider) {
    final tones = context.tones;
    final value = widget.sliderValue ?? 1;
    final span = slider.max - slider.min;
    final small = TextStyle(
      fontFamily: InterfaceFont.mono.family,
      fontSize: 11,
      color: tones.muted,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: <Widget>[
          Text(plotNumber(slider.min), style: small),
          const SizedBox(width: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => LevelSlider(
                label: slider.name,
                width: constraints.maxWidth,
                value: span <= 0
                    ? 0
                    : ((value - slider.min) / span).clamp(0.0, 1.0),
                onChanged: (level) {
                  // To a hundredth of the way along.
                  final step = span / 100;
                  final at = slider.min + (level * span / step).round() * step;
                  widget.onSlide(slider.name, at);
                },
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(plotNumber(slider.max), style: small),
        ],
      ),
    );
  }
}

/// A row's side: the dot of its colour.
class _Gutter extends StatelessWidget {
  const _Gutter({
    required this.color,
    required this.hidden,
    required this.onDot,
    required this.onColor,
  });

  final Color color;
  final bool hidden;
  final VoidCallback onDot;
  final VoidCallback onColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 41,
      padding: const EdgeInsets.only(top: 16, right: 1),
      child: Column(
        children: <Widget>[
          Tooltip(
            message: 'Click: shown or hidden · Right-click: another colour',
            child: GestureDetector(
              onTap: onDot,
              onSecondaryTap: onColor,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hidden ? null : color,
                  border: Border.all(color: color, width: 2.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The names the formulas use that nothing sets, each to be made a slider.
class _Missing extends StatelessWidget {
  const _Missing({required this.names, required this.onAdd});

  final List<String> names;
  final ValueChanged<List<String>> onAdd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 2, 8, 2),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: <Widget>[
        Text(
          'Sliders:',
          style: TextStyle(fontSize: 12, color: context.tones.muted),
        ),
        for (final name in names)
          SmallButton(
            name,
            tooltip: 'A slider for $name',
            onPressed: () => onAdd(<String>[name]),
          ),
        if (names.length > 1) SmallButton('All', onPressed: () => onAdd(names)),
      ],
    ),
  );
}

/// The row after the last, which adds one.
class _NewRow extends StatelessWidget {
  const _NewRow({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return InkWell(
      onTap: onPressed,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: tones.line)),
        ),
        padding: const EdgeInsets.only(left: 15, right: 12),
        child: Row(
          children: <Widget>[
            Mark(MarkShape.add, color: tones.muted),
            const SizedBox(width: 18),
            Text('New formula', style: TextStyle(color: tones.muted)),
            const Spacer(),
            Text(
              'Enter',
              style: TextStyle(
                fontFamily: InterfaceFont.mono.family,
                fontSize: 11,
                color: tones.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Zoom in, zoom out and the whole view, over the plot's corner: on the
/// plot's paper, as the plot is drawn.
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
    const ink = Color(0xFF333333);
    Widget button(AppIcon icon, String tooltip, VoidCallback onPressed) =>
        IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(34),
            fixedSize: const Size.square(34),
            shape: const RoundedRectangleBorder(),
          ),
          icon: AppIconView(icon, color: ink),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x33000000)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            button(AppIcon.zoomIn, 'Zoom in  (Ctrl and scroll)', onIn),
            const SizedBox(width: 34, child: Divider(height: 1)),
            button(AppIcon.zoomOut, 'Zoom out', onOut),
            const SizedBox(width: 34, child: Divider(height: 1)),
            button(
              AppIcon.fitPage,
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
    final mono = InterfaceFont.mono.family;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x33000000)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: DefaultTextStyle(
        style: const TextStyle(fontSize: 12.5, color: Color(0xFF222222)),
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
                    child: Text(
                      what,
                      style: const TextStyle(color: Color(0xFF777777)),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
