/// A chooser: a line to type a few letters into, over what they match, to
/// take from the keyboard — a page to open, a command to run, a typeface.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../modes/key_catch.dart';
import 'controls.dart';
import 'cursor_list.dart';
import 'fields.dart';
import 'floating_pane.dart';
import 'motion.dart';
import 'panel.dart';
import 'thing_icons.dart';
import 'tones.dart';

/// Something a chooser offers.
@immutable
class Choice {
  const Choice({
    required this.title,
    required this.run,
    this.detail,
    this.hint,
    this.enabled = true,
    this.runAside,
    this.titleStyle,
    this.thing,
  });

  final String title;

  /// What it is, for its icon: a page, a notebook. None for a command.
  final Thing? thing;

  /// Where it is, or what it does.
  final String? detail;

  /// Beside it: its kind, or its shortcut.
  final String? hint;
  final bool enabled;

  /// Takes it, once the chooser has closed.
  final VoidCallback run;

  /// Takes it aside — in a tab of its own, say — with Ctrl+Enter.
  final VoidCallback? runAside;

  /// How its title is set, where it shows what it is: a typeface's name in
  /// that typeface.
  final TextStyle? titleStyle;
}

/// What a chooser offers for what is typed, read through [ref] so it is
/// offered again as what it reads changes.
typedef ChoicesFor = List<Choice> Function(WidgetRef ref, String typed);

/// Opens a chooser over the window, with [initial] typed: [choicesFor]
/// gives what it offers, [titleFor] the heading over the line, and
/// [keysFor] the keys it answers to, along its foot.
Future<void> showChooser(
  BuildContext context, {
  required ChoicesFor choicesFor,
  required String Function(String typed) titleFor,
  List<String> Function(String typed)? keysFor,
  String initial = '',
}) {
  // What is typed as it opens is typed into it, Enter taking the first.
  final ahead = TypeAhead();
  return showAppDialog<void>(
    context: context,
    builder: (context) => Chooser(
      choicesFor: choicesFor,
      titleFor: titleFor,
      keysFor: keysFor,
      initial: initial,
      ahead: ahead,
    ),
  ).whenComplete(ahead.take);
}

/// The chooser itself: a field over the choices it matches, the first
/// highlighted, stepped through with the arrow keys and taken with Enter.
class Chooser extends ConsumerStatefulWidget {
  const Chooser({
    required this.choicesFor,
    required this.titleFor,
    this.keysFor,
    this.initial = '',
    this.ahead,
    super.key,
  });

  final ChoicesFor choicesFor;
  final String Function(String typed) titleFor;
  final List<String> Function(String typed)? keysFor;
  final String initial;

  /// What was typed as it opened, to type into it.
  final TypeAhead? ahead;

  /// The keys every chooser answers to.
  static const List<String> keys = <String>[
    'Up Down  choose',
    'Enter  take',
    'Esc  close',
  ];

  /// A row of running text over one of what is said about it, as basis
  /// sets them: 27 and 21, and a little room.
  static const double _rowHeight = RowTile.twoLines;

  @override
  ConsumerState<Chooser> createState() => _ChooserState();
}

class _ChooserState extends ConsumerState<Chooser> {
  late final TextEditingController _query;

  /// The choice the arrow keys are on. Moving it builds only the rows
  /// again, not what is offered, which is found by matching every name.
  final ValueNotifier<int> _highlight = ValueNotifier<int>(0);

  /// Whether Enter was typed as it opened, to take the first of what was
  /// typed for once there is any — what it offers may still be being read —
  /// unless more is typed first.
  bool _enterAhead = false;

  @override
  void initState() {
    super.initState();
    final lines = (widget.ahead?.take() ?? '').split('\n');
    _query = TextEditingController(text: '${widget.initial}${lines.first}');
    _enterAhead = lines.length > 1;
  }

  /// Takes the first of [choices] for Enter typed ahead, once there are any.
  void _takeAhead(List<Choice> choices) {
    final first = choices.firstOrNull;
    if (!_enterAhead || first == null) return;
    _enterAhead = false;
    if (!first.enabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _close(first.run);
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _highlight.dispose();
    super.dispose();
  }

  /// Closes the chooser, then does [action] — so a dialog it opens opens
  /// over the window, not over the chooser.
  void _close(VoidCallback action) {
    Navigator.of(context).pop();
    scheduleMicrotask(action);
  }

  void _move(int by, int count) {
    if (count == 0) return;
    _highlight.value = (_highlight.value + by).clamp(0, count - 1);
  }

  KeyEventResult _onKey(KeyEvent event, List<Choice> choices) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final control = HardwareKeyboard.instance.isControlPressed;
    if (key == LogicalKeyboardKey.arrowDown ||
        control && key == LogicalKeyboardKey.keyN) {
      _move(1, choices.length);
    } else if (key == LogicalKeyboardKey.arrowUp ||
        control && key == LogicalKeyboardKey.keyP) {
      _move(-1, choices.length);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _move(8, choices.length);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _move(-8, choices.length);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (_highlight.value < choices.length) {
        final choice = choices[_highlight.value];
        final aside = choice.runAside;
        if (control && aside != null) {
          _close(aside);
        } else if (choice.enabled) {
          _close(choice.run);
        }
      }
    } else if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final typed = _query.text;
    final choices = widget.choicesFor(ref, typed);
    if (_highlight.value >= choices.length) _highlight.value = 0;
    _takeAhead(choices);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: FloatingPane(
        pane: Pane.chooser,
        natural: (area) => BoxConstraints(
          maxWidth: math.min(area.width, 600),
          maxHeight: math.min(area.height, 460),
        ),
        // Its top always in the same place, however many it offers.
        position: (area, size) =>
            Offset((area.width - size.width) / 2, area.height * 0.12),
        minSize: const Size(300, 140),
        child: Panel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PaneDragArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Heading(widget.titleFor(typed)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Focus(
                  onKeyEvent: (_, event) => _onKey(event, choices),
                  child: TypeLine(
                    label: widget.titleFor(typed),
                    controller: _query,
                    autofocus: true,
                    onChanged: (_) => setState(() {
                      _highlight.value = 0;
                      _enterAhead = false;
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: choices.isEmpty
                    ? ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 64),
                        child: EmptyMessage(
                          typed.isEmpty ? 'Nothing here yet' : 'Nothing found',
                        ),
                      )
                    : ValueListenableBuilder<int>(
                        valueListenable: _highlight,
                        builder: (context, highlight, _) => CursorList(
                          cursor: highlight,
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                          itemExtent: Chooser._rowHeight,
                          itemCount: choices.length,
                          itemBuilder: (context, index) {
                            final choice = choices[index];
                            return _ChoiceRow(
                              choice: choice,
                              highlighted: index == highlight,
                              onTap: choice.enabled
                                  ? () => _close(choice.run)
                                  : null,
                            );
                          },
                        ),
                      ),
              ),
              PaneDragArea(
                child: _Footer(
                  keys: widget.keysFor?.call(typed) ?? Chooser.keys,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.choice,
    required this.highlighted,
    required this.onTap,
  });

  final Choice choice;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final hint = choice.hint;
    final style = TextStyle(
      color: choice.enabled ? tones.text : tones.faint,
      fontStyle: opensMore(choice.title) ? FontStyle.italic : null,
    );
    return RowTile(
      selected: highlighted,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      leading: choice.thing == null
          ? null
          : ThingIcon(choice.thing!, beside: choice.detail != null),
      titleStyle: choice.titleStyle?.merge(style) ?? style,
      title: Text(choice.title),
      subtitle: choice.detail == null ? null : Text(choice.detail!),
      trailing: hint == null ? null : KeyHint(hint),
    );
  }
}

/// The keys a chooser answers to, along its foot.
class _Footer extends StatelessWidget {
  const _Footer({required this.keys});

  final List<String> keys;

  @override
  Widget build(BuildContext context) =>
      KeyStrip(children: <Widget>[for (final key in keys) KeyHint(key)]);
}
