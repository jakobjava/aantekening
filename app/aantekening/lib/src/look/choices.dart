/// What is set by hand: a switch, one of several, a level, a colour.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'buttons.dart';
import 'here.dart';
import 'marks.dart';
import 'motion.dart' show moving;
import 'palette.dart';
import 'tones.dart';

/// One of a few, each of which wants a word of its own: a row for each, with
/// what it means beneath, a tick at the right of the one chosen
/// (grondwet 6.7). Where their names say enough they are on a [DropDown].
class ChoiceList<T> extends StatelessWidget {
  const ChoiceList({
    required this.choices,
    required this.selected,
    required this.onSelected,
    required this.labelOf,
    required this.aboutOf,
    super.key,
  });

  final List<T> choices;
  final T selected;
  final ValueChanged<T> onSelected;
  final String Function(T choice) labelOf;

  /// What [choice] means.
  final String Function(T choice) aboutOf;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final choice in choices)
        Semantics(
          inMutuallyExclusiveGroup: true,
          checked: choice == selected,
          child: _SettingBand(
            onTap: () {
              if (choice != selected) onSelected(choice);
            },
            title: labelOf(choice),
            about: aboutOf(choice),
            end: choice == selected
                ? Mark(MarkShape.check, color: context.here)
                : const SizedBox(width: 12),
          ),
        ),
    ],
  );
}

/// The dot of 8 at the right of something that wants a look, in yellow or red:
/// the one thing that is round.
class Dot extends StatelessWidget {
  const Dot({this.colour = Palette.text, super.key});

  final Color colour;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 8,
    child: DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: colour),
    ),
  );
}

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
    final onChanged = this.onChanged;
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      child: _SettingBand(
        onTap: onChanged == null ? null : () => onChanged(!value),
        title: title,
        about: description,
        end: SwitchKnob(on: value && onChanged != null),
      ),
    );
  }
}

/// What is set and what it does, as it is said at the left of its row.
class SettingWords extends StatelessWidget {
  const SettingWords(this.title, {this.about, this.enabled = true, super.key});

  final String title;
  final String? about;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: TextStyle(
            fontSize: Lettering.body,
            height: Lettering.bodyHeight,
            color: enabled ? tones.text : tones.faint,
          ),
        ),
        if (about case final about?) Text(about, style: Lettering.aside),
      ],
    );
  }
}

/// One setting: what it is, what it does said beneath it if that needs
/// saying, and at the right end of the row how it is set — beneath, in a
/// window too narrow for both.
class SettingRow extends StatelessWidget {
  const SettingRow({
    required this.label,
    required this.child,
    this.description,
    super.key,
  });

  final String label;
  final String? description;
  final Widget child;

  /// How wide a row is at least for its two halves to be side by side.
  static const double _sideBySide = 380;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(
      minHeight: context.tones.touched ? Sizes.touch : Sizes.settingRow,
    ),
    padding: const EdgeInsets.symmetric(horizontal: Sizes.band, vertical: 4),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final words = SettingWords(label, about: description);
        final scale = MediaQuery.textScalerOf(context);
        if (constraints.maxWidth < scale.scale(_sideBySide)) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[words, const SizedBox(height: 4), child],
          );
        }
        return Row(
          children: <Widget>[
            Expanded(child: words),
            const SizedBox(width: 24),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: constraints.maxWidth * 0.55,
              ),
              child: child,
            ),
          ],
        );
      },
    ),
  );
}

/// A row to set something by, wholly to be pressed: its words, and at its
/// right [end] how it is set.
class _SettingBand extends StatelessWidget {
  const _SettingBand({
    required this.title,
    required this.about,
    required this.end,
    required this.onTap,
  });

  final String title;
  final String? about;
  final Widget end;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: Corners.row,
    child: Container(
      constraints: BoxConstraints(
        minHeight: context.tones.touched ? Sizes.touch : Sizes.settingRow,
      ),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: Sizes.band),
      child: Row(
        children: <Widget>[
          Expanded(
            child: SettingWords(title, about: about, enabled: onTap != null),
          ),
          const SizedBox(width: 24),
          end,
        ],
      ),
    ),
  );
}

/// A switch of 32 by 18 with a knob of 12 in it: at the right on blue when
/// [on], at the left on raised when not.
class SwitchKnob extends StatelessWidget {
  const SwitchKnob({required this.on, super.key});

  final bool on;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: moving(context, Motion.glide),
      curve: Motion.ease,
      width: 32,
      height: 18,
      padding: const EdgeInsets.all(3),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? context.here : Palette.picked,
        borderRadius: Corners.tab,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: on ? Palette.base : Palette.quiet,
          borderRadius: Corners.mark,
        ),
        child: const SizedBox.square(dimension: 12),
      ),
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
              painter: LevelPainter(
                level: widget.value,
                empty: tones.line,
                full: context.here,
                knob: tones.text,
                focused: _focused,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A line 4 thick with a knob of 10 by 18, a little larger with the keyboard
/// on it. As a [wedge] it is as thin as a hair at its start and as thick as
/// there is room for at its end, for what sets how thick something is.
class LevelPainter extends CustomPainter {
  const LevelPainter({
    required this.level,
    required this.empty,
    required this.full,
    required this.knob,
    this.focused = false,
    this.wedge = false,
  });

  final double level;
  final Color empty;
  final Color full;
  final Color knob;
  final bool focused;
  final bool wedge;

  /// Half as thick as a wedge is at either end.
  static const double _thin = 0.7;
  static const double _thick = 7;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final x = level.clamp(0.0, 1.0) * size.width;
    RRect line(double to) => RRect.fromLTRBR(
      0,
      middle - 2,
      to,
      middle + 2,
      const Radius.circular(2),
    );
    if (wedge) {
      final shape = Path()
        ..moveTo(0, middle - _thin)
        ..lineTo(size.width - 2, middle - _thick)
        ..quadraticBezierTo(
          size.width,
          middle - _thick,
          size.width,
          middle - _thick + 2,
        )
        ..lineTo(size.width, middle + _thick - 2)
        ..quadraticBezierTo(
          size.width,
          middle + _thick,
          size.width - 2,
          middle + _thick,
        )
        ..lineTo(0, middle + _thin)
        ..close();
      canvas
        ..drawPath(shape, Paint()..color = empty)
        ..save()
        ..clipRect(Rect.fromLTRB(0, 0, x, size.height))
        ..drawPath(shape, Paint()..color = full)
        ..restore();
    } else {
      canvas
        ..drawRRect(line(size.width), Paint()..color = empty)
        ..drawRRect(line(x), Paint()..color = full);
    }
    // Kept within the line's ends.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x.clamp(5.0, math.max(5.0, size.width - 5)), middle),
          width: focused ? 12 : 10,
          height: focused ? 20 : 18,
        ),
        const Radius.circular(4),
      ),
      Paint()..color = knob,
    );
  }

  @override
  bool shouldRepaint(LevelPainter old) =>
      old.level != level ||
      old.wedge != wedge ||
      old.empty != empty ||
      old.full != full ||
      old.knob != knob ||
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
            borderRadius: Corners.mark,
            border: Border.all(color: context.tones.frame),
          ),
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(borderRadius: Corners.mark),
          child: switch (color) {
            final color? => ColoredBox(color: color),
            null => const CustomPaint(painter: InverseHalves()),
          },
        ),
      ),
    );
  }
}

/// [child], to be picked with a click: a swatch, in a ring of the emphasis
/// while it is [selected]; or, [filled], a tile drawn as what it picks, on the
/// ground of what is picked.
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
    final corners = filled ? Corners.sheet : Corners.tab;
    return InkWell(
      onTap: onTap,
      borderRadius: corners,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: filled && selected ? tones.selection : null,
          borderRadius: corners,
          border: Border.all(
            color: selected && !filled ? tones.emphasis : Colors.transparent,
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
    ..drawRect(Offset.zero & size, Paint()..color = PaperPalette.paper)
    ..drawPath(
      Path()..addPolygon(<Offset>[
        size.bottomLeft(Offset.zero),
        size.topRight(Offset.zero),
        size.bottomRight(Offset.zero),
      ], true),
      Paint()..color = PaperPalette.black,
    );

  @override
  bool shouldRepaint(InverseHalves old) => false;
}
