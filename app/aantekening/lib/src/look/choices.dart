/// What is set by hand: a switch, one of several, a level, a colour.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'buttons.dart';
import 'chalk.dart';
import 'tones.dart';

/// One of several: a row for each, a dot at the right of the one chosen
/// (grondwet 6.7). It is as wide as it is given room, [maxWidth] at most.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.labelOf,
    this.tooltipOf,
    this.maxWidth = Sizes.panel,
    super.key,
  });

  final List<T> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  /// What [choice] is called; its string otherwise.
  final String Function(T choice)? labelOf;

  /// What [choice] means, said while the pointer is on it.
  final String Function(T choice)? tooltipOf;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: maxWidth),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final choice in choices)
          withTooltip(
            tooltipOf?.call(choice),
            _Choice(
              label: labelOf?.call(choice) ?? '$choice',
              chosen: choice == selected,
              onTap: () {
                if (choice != selected) onSelected(choice);
              },
            ),
          ),
      ],
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    checked: chosen,
    child: InkWell(
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: _settingHeight(context)),
        padding: const EdgeInsets.symmetric(horizontal: Sizes.panelBand),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                // Choices are compared: their figures of one height.
                style: const TextStyle(fontFeatures: Lettering.lining),
              ),
            ),
            const SizedBox(width: 12),
            Dot(colour: chosen ? Chalk.bright : Colors.transparent),
          ],
        ),
      ),
    ),
  );
}

/// The dot of 8 at the right of the one of several that is chosen, or of
/// something that wants a look, in yellow or red.
class Dot extends StatelessWidget {
  const Dot({this.colour = Chalk.bright, super.key});

  final Color colour;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 8,
    child: DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: colour),
    ),
  );
}

/// How high a row to set something in is: as a panel's, or for a finger.
double _settingHeight(BuildContext context) =>
    context.tones.touched ? Sizes.touch : Sizes.panelRow;

/// A setting that is on or off: what it is and what it does, and a switch
/// at the right end of the row. The whole row turns it.
class CheckRow extends StatelessWidget {
  const CheckRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
    super.key,
  });

  final String title;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final onChanged = this.onChanged;
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged(!value),
        child: Container(
          constraints: BoxConstraints(minHeight: _settingHeight(context)),
          padding: const EdgeInsets.symmetric(
            vertical: 2,
            horizontal: Sizes.panelBand,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: Lettering.body,
                        color: onChanged == null ? tones.faint : tones.text,
                      ),
                    ),
                    if (description case final description?)
                      Text(
                        description,
                        style: TextStyle(
                          fontSize: Lettering.small,
                          height: Lettering.smallHeight,
                          color: tones.muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              SwitchKnob(on: value && onChanged != null),
            ],
          ),
        ),
      ),
    );
  }
}

/// A switch: a square frame of 34 by 18 with a knob of 12 in it, at the
/// right and bright when [on], at the left and dim when not.
class SwitchKnob extends StatelessWidget {
  const SwitchKnob({required this.on, super.key});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final colour = on ? Chalk.bright : Chalk.dim;
    return Container(
      width: 34,
      height: 18,
      // The knob is 3 from the edge, 1 of it the frame.
      padding: const EdgeInsets.all(2),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(border: Border.all(color: colour)),
      child: SizedBox.square(dimension: 12, child: ColoredBox(color: colour)),
    );
  }
}

/// A level from 0 to 1, set by pressing or dragging along a line, or with
/// the arrow keys.
class LevelSlider extends StatefulWidget {
  const LevelSlider({
    required this.value,
    required this.onChanged,
    required this.label,
    this.width = 180,
    super.key,
  });

  final double value;
  final ValueChanged<double> onChanged;

  /// What the level is of, for a screen reader.
  final String label;
  final double width;

  @override
  State<LevelSlider> createState() => _LevelSliderState();
}

class _LevelSliderState extends State<LevelSlider> {
  /// How far an arrow key moves it.
  static const double _step = 0.05;

  /// As high as a row to click, or one for a finger.
  static const double _height = Sizes.click;

  final FocusNode _focus = FocusNode(debugLabel: 'LevelSlider');
  bool _focused = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _set(double value) {
    final level = value.clamp(0.0, 1.0);
    if (level != widget.value) widget.onChanged(level);
  }

  /// Set where it is pressed, and from then on by the keys too.
  void _setAt(Offset local) {
    _focus.requestFocus();
    // As wide as it is drawn: narrower than [LevelSlider.width] where there
    // is less room.
    _set(local.dx / (context.size?.width ?? widget.width));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp) {
      _set(widget.value + _step);
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowDown) {
      _set(widget.value - _step);
    } else if (key == LogicalKeyboardKey.home) {
      _set(0);
    } else if (key == LogicalKeyboardKey.end) {
      _set(1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    String percent(double level) =>
        '${(level.clamp(0.0, 1.0) * 100).round()} %';
    return Semantics(
      slider: true,
      label: widget.label,
      value: percent(widget.value),
      increasedValue: percent(widget.value + _step),
      decreasedValue: percent(widget.value - _step),
      onIncrease: () => _set(widget.value + _step),
      onDecrease: () => _set(widget.value - _step),
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => _setAt(details.localPosition),
            onHorizontalDragStart: (details) => _setAt(details.localPosition),
            onHorizontalDragUpdate: (details) => _setAt(details.localPosition),
            child: CustomPaint(
              size: Size(widget.width, _height),
              painter: _LevelPainter(
                level: widget.value,
                empty: tones.line,
                full: tones.text,
                focused: _focused,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A line 3 thick with a round knob of 14, a little larger with the
/// keyboard on it.
class _LevelPainter extends CustomPainter {
  const _LevelPainter({
    required this.level,
    required this.empty,
    required this.full,
    required this.focused,
  });

  final double level;
  final Color empty;
  final Color full;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final x = level.clamp(0.0, 1.0) * size.width;
    canvas
      ..drawRect(
        Rect.fromLTRB(0, middle - 1.5, size.width, middle + 1.5),
        Paint()..color = empty,
      )
      ..drawRect(
        Rect.fromLTRB(0, middle - 1.5, x, middle + 1.5),
        Paint()..color = full,
      )
      // Kept within the line's ends.
      ..drawCircle(
        Offset(x.clamp(7.0, size.width - 7), middle),
        focused ? 8.5 : 7,
        Paint()..color = full,
      );
  }

  @override
  bool shouldRepaint(_LevelPainter old) =>
      old.level != level ||
      old.empty != empty ||
      old.full != full ||
      old.focused != focused;
}

/// A colour to pick: a dot of it, ringed when it is the one chosen.
class Swatch extends StatelessWidget {
  const Swatch({
    required Color this.color,
    required this.name,
    required this.selected,
    required this.onTap,
    this.size = 20,
    super.key,
  });

  /// The swatch of no colour but the inverse of what lies beneath: half
  /// white, half black.
  const Swatch.inverse({
    required this.name,
    required this.selected,
    required this.onTap,
    this.size = 20,
    super.key,
  }) : color = null;

  /// The colour, or null for the inverse of what lies beneath.
  final Color? color;
  final String name;
  final bool selected;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return withTooltip(
      name,
      PickRing(
        selected: selected,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          foregroundDecoration: BoxDecoration(
            border: Border.all(color: context.tones.line),
          ),
          child: switch (color) {
            final color? => ColoredBox(color: color),
            null => const CustomPaint(painter: InverseHalves()),
          },
        ),
      ),
    );
  }
}

/// [child], to be picked with a click, in a ring of the emphasis while it
/// is [selected], and on the selection's tint if [filled]: a swatch, or a
/// tile drawn as what it picks.
class PickRing extends StatelessWidget {
  const PickRing({
    required this.selected,
    required this.onTap,
    required this.child,
    this.padding = const EdgeInsets.all(2),
    this.filled = false,
    super.key,
  });

  final bool selected;
  final VoidCallback? onTap;
  final Widget child;
  final EdgeInsets padding;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return InkWell(
      onTap: onTap,
      customBorder: const RoundedRectangleBorder(),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: filled && selected ? tones.lift : null,
          border: Border.all(
            color: selected ? tones.emphasis : Colors.transparent,
            width: 2,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// How the inverse of what lies beneath is shown: white and black, split
/// from corner to corner, as it is black on white paper and white on
/// black.
class InverseHalves extends CustomPainter {
  const InverseHalves();

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..drawRect(Offset.zero & size, Paint()..color = PaperChalk.paper)
    ..drawPath(
      Path()..addPolygon(<Offset>[
        size.bottomLeft(Offset.zero),
        size.topRight(Offset.zero),
        size.bottomRight(Offset.zero),
      ], true),
      Paint()..color = PaperChalk.black,
    );

  @override
  bool shouldRepaint(InverseHalves old) => false;
}
