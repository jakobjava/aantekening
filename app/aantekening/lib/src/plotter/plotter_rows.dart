part of 'plotter.dart';

/// A formula of the plot: the dot of its colour, which hides and shows it,
/// down its side; the formula typeset in full, as a formula set apart is —
/// or, while it is edited, what is typed — and what it works out to or why
/// it cannot be drawn; and, for a slider, the slider.
/// How tall a row of one line is, in the middle of which stand its colour,
/// what is typed, and what takes it away.
const double _line = 42;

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
  /// Above and below what is typed, [_line] in all.
  static const double _round = (_line - 22) / 2;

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
    final color = Color(entry.color);
    final slider = widget.slider;
    final editing = _editing;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        decoration: BoxDecoration(
          color: editing ? tones.selection : null,
          border: Border(bottom: BorderSide(color: tones.line)),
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
                    padding: const EdgeInsets.fromLTRB(8, _round, 2, _round),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _field(),
                        if (!editing) _typeset(),
                        ..._saysOf(),
                        if (slider != null) _sliderOf(slider),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 36,
                  height: _line,
                  child: _hovered || editing
                      ? Center(
                          child: MarkButton(
                            MarkShape.close,
                            tooltip: 'Take it away  (Ctrl+Shift+Backspace)',
                            markSize: 9,
                            onPressed: widget.onRemove,
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// What is typed: out of sight while the formula is typeset.
  Widget _field() => CallbackShortcuts(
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
      offstage: !_editing,
      child: RowsBeneath(
        onStep: (by) => by > 0 ? widget.onDown() : widget.onUp(),
        child: TextField(
          controller: _controller,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          onChanged: _typed,
          cursorWidth: 1.5,
          style: const TextStyle(
            fontFamily: Lettering.mono,
            fontSize: Lettering.code,
            height: 22 / Lettering.code,
          ),
          decoration: bareField,
        ),
      ),
    ),
  );

  /// The formula typeset, which a click takes up to be typed in.
  Widget _typeset() {
    final tones = context.tones;
    final entry = widget.entry;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.focusNode.requestFocus,
      child: Container(
        alignment: Alignment.centerLeft,
        constraints: const BoxConstraints(minHeight: _line - 2 * _round),
        child: entry.latex.trim().isEmpty
            ? const SizedBox(height: _line - 2 * _round)
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: MathView(
                  source: entry.latex,
                  mode: MathMode.latex,
                  textStyle: TextStyle(fontSize: 22, color: tones.text),
                ),
              ),
      ),
    );
  }

  /// What the formula works out to, or why it cannot be drawn.
  List<Widget> _saysOf() {
    final tones = context.tones;
    final item = widget.item;
    final error = item?.kind == PlotKind.error ? item?.error : null;
    return <Widget>[
      if (widget.result case final result?)
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SelectableText(
              '= ${plotResult(result)}',
              style: TextStyle(
                fontFamily: Lettering.mono,
                fontSize: Lettering.body,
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
              textStyle: TextStyle(fontSize: Lettering.body, color: tones.text),
            ),
          ),
        ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            error,
            style: const TextStyle(
              fontSize: Lettering.small,
              color: Palette.redWords,
            ),
          ),
        ),
    ];
  }

  Widget _sliderOf(PlotSlider slider) {
    final tones = context.tones;
    final value = widget.sliderValue ?? 1;
    final span = slider.max - slider.min;
    final small = TextStyle(
      fontFamily: Lettering.mono,
      fontSize: Lettering.small,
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
    return SizedBox(
      width: 40,
      height: _line,
      child: withTooltip(
        'Click: shown or hidden · Right-click: another colour',
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onDot,
          onSecondaryTap: onColor,
          child: Center(
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: hidden ? null : color,
                border: Border.all(color: color, width: 2),
                borderRadius: Corners.mark,
              ),
            ),
          ),
        ),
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
          style: TextStyle(
            fontSize: Lettering.small,
            color: context.tones.muted,
          ),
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
        height: _line + 1,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: tones.line)),
        ),
        padding: const EdgeInsets.only(right: 12),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 40,
              child: Center(child: Mark(MarkShape.add, color: tones.muted)),
            ),
            const SizedBox(width: 8),
            Text('New formula', style: TextStyle(color: tones.muted)),
            const Spacer(),
            const KeyHint('Enter'),
          ],
        ),
      ),
    );
  }
}
