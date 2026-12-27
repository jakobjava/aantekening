/// One of several, to choose from: the one chosen on a button, and the rest
/// in a panel that opens at it.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'band.dart';
import 'buttons.dart';
import 'controls.dart';
import 'cursor_list.dart';
import 'fields.dart';
import 'here.dart';
import 'marks.dart';
import 'motion.dart';
import 'palette.dart';
import 'panel.dart';
import 'tones.dart';

/// The one of [choices] chosen, on a button that is as wide as the longest
/// of them, so that it holds still whatever is chosen; pressed, all of them
/// open in a panel at it, a tick at the one chosen (grondwet 6.7).
///
/// The panel is gone through with the arrows or j and k, and Enter takes the
/// row they are on. Where there are many choices they are found by typing.
class DropDown<T> extends StatelessWidget {
  const DropDown({
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.labelOf,
    this.aboutOf,
    this.foundBy,
    this.name,
    this.tooltip,
    this.bare = false,
    this.widest = 260,
    super.key,
  });

  final List<T> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  /// What [choice] is called; its string otherwise.
  final String Function(T choice)? labelOf;

  /// What [choice] means, said quietly in its row.
  final String? Function(T choice)? aboutOf;

  /// What else than its label [choice] is found by, typed.
  final String Function(T choice)? foundBy;

  /// What is chosen by it — *Model* — for a screen reader, and to say what is
  /// typed to find one.
  final String? name;
  final String? tooltip;

  /// Whether it has no ground, as among the buttons of a toolbar, and is only
  /// as wide as what is chosen.
  final bool bare;

  /// The widest the words on it are.
  final double widest;

  String _label(T choice) => labelOf?.call(choice) ?? '$choice';

  Future<void> _open(BuildContext context) async {
    final navigator = Navigator.of(context);
    final button = context.findRenderObject()! as RenderBox;
    final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
    final chosen = await navigator.push<(T,)>(
      _ChoicesRoute<T>(
        at: button.localToGlobal(Offset.zero, ancestor: overlay) & button.size,
        duration: moving(context, Motion.arrive),
        going: moving(context, Motion.go),
        label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
        builder: (context) => _Choices<T>(
          choices: choices,
          selected: selected,
          labelOf: _label,
          aboutOf: aboutOf,
          foundBy: foundBy,
          name: name,
        ),
      ),
    );
    if (chosen case (final chosen,) when chosen != selected) onSelected(chosen);
  }

  /// How wide the longest choice is set on it.
  double _longest(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    var longest = 0.0;
    for (final choice in choices) {
      painter
        ..text = TextSpan(text: _label(choice), style: style)
        ..layout();
      longest = math.max(longest, painter.width);
    }
    painter.dispose();
    return math.min(longest.ceilToDouble(), widest);
  }

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final type = Theme.of(context).textTheme;
    final style = bare ? type.labelMedium! : type.labelLarge!;
    final words = Text(
      _label(selected),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return withTooltip(
      tooltip,
      Semantics(
        label: name,
        value: _label(selected),
        // The button's own words would only say it again.
        excludeSemantics: true,
        button: true,
        onTap: () => unawaited(_open(context)),
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => unawaited(_open(context)),
            style: bare
                ? bareButton(context)
                : TextButton.styleFrom(
                    padding: const EdgeInsets.only(left: 12, right: 10),
                  ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: ConstrainedBox(
                    constraints: bare
                        ? BoxConstraints(maxWidth: widest)
                        : BoxConstraints.tightFor(
                            width: _longest(context, style),
                          ),
                    child: words,
                  ),
                ),
                SizedBox(width: bare ? 4 : 10),
                Mark(
                  MarkShape.chevronDown,
                  size: bare ? 10 : 12,
                  color: tones.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The panel of choices, over the window without darkening it: it goes with
/// a press beside it, and with Escape.
class _ChoicesRoute<T> extends PopupRoute<(T,)> {
  _ChoicesRoute({
    required this.at,
    required this.duration,
    required this.going,
    required this.label,
    required this.builder,
  });

  /// The button it opens at.
  final Rect at;
  final Duration duration;
  final Duration going;
  final String label;
  final WidgetBuilder builder;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => label;

  @override
  Duration get transitionDuration => duration;

  @override
  Duration get reverseTransitionDuration => going;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => CustomSingleChildLayout(
    delegate: _AtButton(at),
    child: Builder(builder: builder),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => Coming(animation, child: child);
}

/// Beneath the button, its words under the button's, or above it where there
/// is more room there; never past the window's edges.
class _AtButton extends SingleChildLayoutDelegate {
  const _AtButton(this.at);

  final Rect at;

  /// How much further a row's words are from the panel's edge — the room
  /// round the rows, and in one — than the button's are from its own.
  static const double _in = Sizes.panelRows + _Choices.padding - 12;

  static const double _edge = Sizes.panelAway;

  bool _above(Size window) =>
      window.height - at.bottom < 200 && at.top > window.height - at.bottom;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final window = constraints.biggest;
    final room = _above(window) ? at.top : window.height - at.bottom;
    final width = window.width - 2 * _edge;
    return BoxConstraints(
      minWidth: math.min(at.width + 2 * _in, width),
      maxWidth: math.min(Sizes.panelWide, width),
      maxHeight: math.max(0, math.min(room - 2 * _edge, 420)),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    (at.left - _in).clamp(
      _edge,
      math.max(_edge, size.width - _edge - childSize.width),
    ),
    _above(size) ? at.top - _edge - childSize.height : at.bottom + _edge,
  );

  @override
  bool shouldRelayout(_AtButton old) => old.at != at;
}

class _Choices<T> extends StatefulWidget {
  const _Choices({
    required this.choices,
    required this.selected,
    required this.labelOf,
    required this.aboutOf,
    required this.foundBy,
    required this.name,
  });

  final List<T> choices;
  final T selected;
  final String Function(T choice) labelOf;
  final String? Function(T choice)? aboutOf;
  final String Function(T choice)? foundBy;
  final String? name;

  /// How far in a row its words begin.
  static const double padding = 10;

  /// How many there are at least for them to be found by typing.
  static const int many = 9;

  @override
  State<_Choices<T>> createState() => _ChoicesState<T>();
}

class _ChoicesState<T> extends State<_Choices<T>> {
  late List<T> _shown = widget.choices;
  late int _cursor = math.max(0, _shown.indexOf(widget.selected));

  bool get _found => widget.choices.length >= _Choices.many;

  void _take(T choice) => Navigator.of(context).pop((choice,));

  void _find(String typed) {
    final words = typed.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    bool found(T choice) => words.every(
      '${widget.labelOf(choice)} ${widget.foundBy?.call(choice) ?? ''}'
          .toLowerCase()
          .contains,
    );
    setState(() {
      _shown = widget.choices.where(found).toList();
      _cursor = 0;
    });
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    // Letters are typed where there is a line to type them into.
    final by = switch (key) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.keyJ when !_found => 1,
      LogicalKeyboardKey.keyK when !_found => -1,
      _ => 0,
    };
    if (by != 0) {
      if (_shown.isNotEmpty) {
        setState(() => _cursor = (_cursor + by).clamp(0, _shown.length - 1));
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space && !_found) {
      if (_cursor < _shown.length) _take(_shown[_cursor]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: !_found,
    onKeyEvent: _onKey,
    child: Panel(
      child: SizedBox(
        // As wide as its longest row, or, looked through, always the same.
        width: _found ? Sizes.panelWide : null,
        child: _found ? _list() : IntrinsicWidth(child: _list()),
      ),
    ),
  );

  Widget _list() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      if (_found)
        TypeLine(
          label: 'Find a ${widget.name?.toLowerCase() ?? 'choice'}',
          bare: true,
          padding: Sizes.panelPadding,
          autofocus: true,
          onChanged: _find,
        ),
      Flexible(
        child: _found
            ? CursorList(
                cursor: _shown.isEmpty ? null : _cursor,
                shrinkWrap: true,
                padding: const EdgeInsets.all(Sizes.panelRows),
                itemExtent: Sizes.panelRow,
                itemCount: _shown.length,
                itemBuilder: (context, index) => _row(index, onBand: true),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(Sizes.panelRows),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (var index = 0; index < _shown.length; index++)
                      _row(index, onBand: false),
                  ],
                ),
              ),
      ),
    ],
  );

  /// One choice, in the band the keys are on; [onBand], the list draws it.
  Widget _row(int index, {required bool onBand}) {
    final choice = _shown[index];
    final chosen = choice == widget.selected;
    final about = widget.aboutOf?.call(choice);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: chosen,
      child: Material(
        color: !onBand && index == _cursor
            ? context.hereBand
            : Colors.transparent,
        borderRadius: Corners.row,
        child: InkWell(
          onTap: () => _take(choice),
          canRequestFocus: false,
          borderRadius: Corners.row,
          hoverColor: index == _cursor ? context.hereBand : Palette.raised,
          child: Container(
            constraints: BoxConstraints(
              minHeight: context.tones.touched ? Sizes.touch : Sizes.panelRow,
            ),
            padding: const EdgeInsets.symmetric(horizontal: _Choices.padding),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          widget.labelOf(choice),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (about != null) ...<Widget>[
                        const SizedBox(width: 12),
                        Text(about, maxLines: 1, style: context.aside),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                if (chosen)
                  Mark(MarkShape.check, color: context.tones.text)
                else
                  const SizedBox(width: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
