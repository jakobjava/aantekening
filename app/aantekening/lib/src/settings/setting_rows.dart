/// What the pages of the settings are made of: rows a cursor goes along, each
/// with what it sets at its right — the choices there are, side by side, a
/// switch, a slider or a button (ADR 74).
library;

import 'package:flutter/material.dart';

import '../layer/board.dart';
import '../layer/board_view.dart';
import '../layer/field_cursor.dart';
import '../look/band.dart';
import '../look/controls.dart';
import '../look/palette.dart';
import '../look/tones.dart';

/// What the keys do on a row, besides Enter: one less or more of what it sets,
/// the choice a digit names, and taking it away.
class SettingDoes {
  const SettingDoes({this.step, this.choose, this.remove});

  final ValueChanged<int>? step;
  final ValueChanged<int>? choose;
  final VoidCallback? remove;
}

/// Says to the rows whether the cursor is among them just now — it may be on
/// the list of pages, or the keys elsewhere — and how a click brings it there.
class SettingRowsScope extends InheritedWidget {
  const SettingRowsScope({
    required this.within,
    required this.onTaken,
    required super.child,
    super.key,
  });

  final bool within;

  /// Called with the row pressed, by id.
  final ValueChanged<String> onTaken;

  static SettingRowsScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingRowsScope>();

  @override
  bool updateShouldNotify(SettingRowsScope old) => within != old.within;
}

/// Something in the settings the cursor goes to, by [id].
class SettingSpot extends StatelessWidget {
  const SettingSpot({
    required this.id,
    required this.child,
    this.onEnter,
    this.does = const SettingDoes(),
    super.key,
  });

  final String id;
  final VoidCallback? onEnter;
  final SettingDoes does;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = SettingRowsScope.of(context);
    return CursorSpot(
      id: id,
      onEnter: onEnter ?? () {},
      about: does,
      builder: (context, {required here}) => Listener(
        onPointerDown: (_) => scope?.onTaken(id),
        child: OnCursorBand(
          there: here && (scope?.within ?? true),
          child: child,
        ),
      ),
    );
  }
}

/// A row: what is set and what that does at its left, and [child] at its right
/// — at its end, with [atEnd], or lined up with those of the rows round it.
/// Where there is no room for both, or much to say, [child] is beneath.
class SettingLine extends StatelessWidget {
  const SettingLine({
    required this.label,
    required this.child,
    this.about,
    this.atEnd = false,
    super.key,
  });

  final String label;
  final String? about;
  final bool atEnd;
  final Widget child;

  /// How wide a row is at least for its two halves to be side by side, and how
  /// much can be said at its left.
  static const double _sideBySide = 400;
  static const int _mostSaid = 72;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: Sizes.settingRow),
    padding: const EdgeInsets.symmetric(horizontal: Sizes.band, vertical: 7),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final words = _Words(label, about: about);
        final whole = constraints.maxWidth;
        final wide = MediaQuery.textScalerOf(context).scale(_sideBySide);
        if (atEnd && whole >= wide * 0.6) {
          return Row(
            children: <Widget>[
              Expanded(child: words),
              const SizedBox(width: 20),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: whole * 0.6),
                child: child,
              ),
            ],
          );
        }
        if (whole < wide || (about?.length ?? 0) > _mostSaid) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              words,
              const SizedBox(height: 5),
              Align(alignment: Alignment.centerLeft, child: child),
            ],
          );
        }
        return Row(
          children: <Widget>[
            SizedBox(width: whole * 0.35, child: words),
            const SizedBox(width: 12),
            Expanded(
              child: Align(alignment: Alignment.centerLeft, child: child),
            ),
          ],
        );
      },
    ),
  );
}

/// What is set, and what that does.
class _Words extends StatelessWidget {
  const _Words(this.label, {required this.about});

  final String label;
  final String? about;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(label),
      if (about case final about?) Text(about, style: context.aside),
    ],
  );
}

/// One of a few, all of them there to be seen: `,` and `.` go along them, Enter
/// to the next, a digit straight to one.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    required this.label,
    required this.choices,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    this.about,
    this.sightOf,
    super.key,
  });

  final String label;
  final String? about;
  final List<T> choices;
  final T selected;
  final String Function(T choice) labelOf;
  final ValueChanged<T> onSelected;

  /// What [labelOf] names, drawn before it.
  final Widget Function(T choice)? sightOf;

  void _choose(int index) {
    if (index < 0 || index >= choices.length) return;
    if (choices[index] != selected) onSelected(choices[index]);
  }

  @override
  Widget build(BuildContext context) {
    final at = choices.indexOf(selected);
    return SettingSpot(
      id: label,
      onEnter: () => _choose((at + 1) % choices.length),
      does: SettingDoes(step: (by) => _choose(at + by), choose: _choose),
      child: SettingLine(
        label: label,
        about: about,
        child: Wrap(
          spacing: 3,
          runSpacing: 3,
          children: <Widget>[
            for (final (index, choice) in choices.indexed)
              BoardSample(
                Sample(
                  labelOf(choice),
                  key: '${index + 1}',
                  checked: index == at,
                  run: () => _choose(index),
                  look: switch (sightOf) {
                    null => Text(labelOf(choice)),
                    final sight => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        sight(choice),
                        const SizedBox(width: 7),
                        Flexible(child: Text(labelOf(choice))),
                      ],
                    ),
                  },
                ),
                onTap: () => _choose(index),
              ),
          ],
        ),
      ),
    );
  }
}

/// Something that is on or off: Enter turns it, as a click anywhere on it does.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.about,
    this.does = const SettingDoes(),
    this.beside,
    super.key,
  });

  final String label;
  final String? about;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// What else can be done to it, and that for the pointer, before the switch.
  final SettingDoes does;
  final Widget? beside;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    toggled: value,
    child: SettingSpot(
      id: label,
      onEnter: () => onChanged(!value),
      does: SettingDoes(
        step: (by) => value == by > 0 ? null : onChanged(by > 0),
        choose: does.choose,
        remove: does.remove,
      ),
      child: _Pressed(
        onTap: () => onChanged(!value),
        child: SettingLine(
          label: label,
          about: about,
          atEnd: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (beside case final beside?) ...<Widget>[
                Flexible(child: beside),
                const SizedBox(width: 10),
              ],
              SwitchKnob(on: value),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A row that is pressed anywhere, raised with the pointer over it. The band
/// lies over that; it is not turned off beneath it, as Flutter shows a hover
/// whose colour becomes transparent in black until the band has come.
class _Pressed extends StatelessWidget {
  const _Pressed({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    canRequestFocus: false,
    borderRadius: Corners.row,
    child: child,
  );
}

/// A level from [least] to [most], as [said]: `,` and `.` go [step] down or up.
class LevelRow extends StatelessWidget {
  const LevelRow({
    required this.label,
    required this.value,
    required this.least,
    required this.most,
    required this.step,
    required this.said,
    required this.onChanged,
    this.about,
    super.key,
  });

  final String label;
  final String? about;
  final int value;
  final int least;
  final int most;
  final int step;
  final String Function(int value) said;
  final ValueChanged<int> onChanged;

  void _set(double value) {
    final to = ((value / step).round() * step).clamp(least, most);
    if (to != this.value) onChanged(to);
  }

  @override
  Widget build(BuildContext context) => SettingSpot(
    id: label,
    does: SettingDoes(step: (by) => _set((value + by * step).toDouble())),
    child: SettingLine(
      label: label,
      about: about,
      child: Row(
        children: <Widget>[
          Flexible(
            child: ExcludeFocus(
              child: LevelSlider(
                label: label,
                value: (value - least) / (most - least),
                onChanged: (level) => _set(least + level * (most - least)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Builder(
            builder: (context) => Text(said(value), style: context.aside),
          ),
        ],
      ),
    ),
  );
}

/// A row with something to do at its end, which Enter does; [onRemove], x.
class ActionRow extends StatelessWidget {
  const ActionRow({
    required this.label,
    required this.action,
    required this.onPressed,
    this.about,
    this.said,
    this.onRemove,
    this.removing = 'Remove',
    this.waiting,
    super.key,
  });

  final String label;
  final String? about;

  /// How it is just now, before what can be done.
  final String? said;

  /// What the button is called, or null with nothing to do but take it away.
  final String? action;
  final VoidCallback? onPressed;
  final VoidCallback? onRemove;
  final String removing;

  /// In the button's place while it is being done.
  final Widget? waiting;

  @override
  Widget build(BuildContext context) => SettingSpot(
    id: label,
    onEnter: onPressed ?? onRemove,
    does: SettingDoes(remove: onRemove),
    child: SettingLine(
      label: label,
      about: about,
      atEnd: true,
      child:
          waiting ??
          Builder(
            builder: (context) => ExcludeFocus(
              child: Wrap(
                spacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  if (said case final said?)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        said,
                        style: Lettering.label(color: Palette.text),
                      ),
                    ),
                  if (onRemove != null)
                    SmallButton(removing, onPressed: onRemove),
                  if (action case final action?)
                    SmallButton(action, onPressed: onPressed),
                ],
              ),
            ),
          ),
    ),
  );
}

/// A few things to do, side by side, each of which the cursor goes to.
class SettingButtons extends StatelessWidget {
  const SettingButtons(this.buttons, {super.key});

  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: Sizes.band - 2,
      vertical: 4,
    ),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: buttons,
    ),
  );
}

/// One of them: [label] is what it does.
class SettingButton extends StatelessWidget {
  const SettingButton(
    this.label, {
    required this.onPressed,
    this.id,
    this.tooltip,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Tells it from others called the same.
  final String? id;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => SettingSpot(
    id: id ?? label,
    onEnter: onPressed,
    child: Builder(
      builder: (context) => ExcludeFocus(
        child: withTooltip(
          tooltip,
          OutlinedButton(
            onPressed: onPressed,
            // The band is its ground while the cursor is on it.
            style: OnCursorBand.of(context)
                ? const ButtonStyle(
                    backgroundColor: WidgetStatePropertyAll<Color>(
                      Colors.transparent,
                    ),
                    side: WidgetStatePropertyAll<BorderSide>(BorderSide.none),
                  )
                : null,
            child: Text(label),
          ),
        ),
      ),
    ),
  );
}

/// Something typed: Enter on it gives [focus] the keys, Escape has them back.
class SettingField extends StatelessWidget {
  const SettingField({
    required this.id,
    required this.focus,
    required this.child,
    super.key,
  });

  final String id;
  final FocusNode focus;
  final Widget child;

  @override
  Widget build(BuildContext context) => SettingSpot(
    id: id,
    onEnter: focus.requestFocus,
    child: Padding(padding: const EdgeInsets.all(4), child: child),
  );
}

/// Something in the settings that is not a row — a sentence, a path — lined up
/// with the words of the rows round it.
class SettingBlock extends StatelessWidget {
  const SettingBlock({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Sizes.band, vertical: 4),
    child: child,
  );
}

/// A part of a page: rows with a hairline between them, under a name if the
/// page has more than one.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    required this.children,
    this.title,
    this.description,
    this.action,
    super.key,
  });

  final String? title;
  final String? description;

  /// Beside its name: resetting what is below it, say.
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final line = Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: Sizes.band, vertical: 1),
      color: context.tones.line,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Sizes.partGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (title != null || description != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sizes.band),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (title case final title?) Heading(title, trailing: action),
                  if (description case final description?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(description, style: Lettering.aside),
                    ),
                ],
              ),
            ),
          for (final (index, child) in children.indexed) ...<Widget>[
            if (index > 0 &&
                child is! SettingBlock &&
                child is! SettingButtons &&
                children[index - 1] is! SettingBlock)
              line,
            child,
          ],
        ],
      ),
    );
  }
}
