/// What stands beside a page, as the graph and the settings do: a window of its
/// own with a head and, while they are asked for, its keys along its foot
/// (ADR 74).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../commands/app_command.dart';
import '../commands/typing_keys.dart';
import '../layer/key_tips.dart';
import '../layer/layer.dart';
import '../look/controls.dart';
import '../look/panel.dart';
import '../modes/mode_keys.dart';
import 'tabs.dart';
import 'window_menu.dart';

/// [child] in a window of its own beside the page, which takes the keys while
/// it is [active]: [keys], and those it has in common with the page — Space for
/// the menu, / to find, : for the commands and ? to name them all — and q, which
/// closes it.
class SidePaneFrame extends ConsumerStatefulWidget {
  const SidePaneFrame({
    required this.pane,
    required this.active,
    required this.keys,
    required this.child,
    this.onKey,
    this.about,
    this.trailing = const <Widget>[],
    this.onEscape,
    this.onMenu,
    super.key,
  });

  final SidePane pane;
  final bool active;

  /// Its own keys, as they are just now.
  final KeyLayer Function() keys;

  /// Offered each key first, saying whether it took it: a digit that chooses,
  /// say, rather than counts.
  final bool Function(String pressed)? onKey;

  /// What is said beside its name, and what can be done there by pointer.
  final String? about;
  final List<Widget> trailing;

  /// What Escape does before the page has the keys again, and what is done
  /// before the menu opens.
  final VoidCallback? onEscape;
  final VoidCallback? onMenu;
  final Widget child;

  @override
  ConsumerState<SidePaneFrame> createState() => _SidePaneFrameState();
}

class _SidePaneFrameState extends ConsumerState<SidePaneFrame> {
  late final FocusNode _focus = FocusNode(debugLabel: widget.pane.label);
  final ViewKeys _pressed = ViewKeys();

  /// Whether its keys are named, asked for by ?.
  bool _tips = false;

  TabsController get _tabs => ref.read(tabsProvider.notifier);

  @override
  void initState() {
    super.initState();
    if (widget.active) _takeKeys();
  }

  @override
  void didUpdateWidget(SidePaneFrame old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _takeKeys();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _takeKeys() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && widget.active && !_focus.hasFocus) _focus.requestFocus();
  });

  void _escape() {
    widget.onEscape?.call();
    _tabs.toBeside();
  }

  KeyLayer _keys() {
    final menu = WindowMenu(ref);
    final own = widget.keys();
    return KeyLayer(own.title, <KeyGroup>[
      ...own.groups,
      KeyGroup(<KeyAction>[
        KeyAction(ModeKey.escape, 'to the page', run: _escape),
        KeyAction('q', 'close', run: () => _tabs.closePane(widget.pane)),
        KeyAction(
          ModeKey.space,
          'menu',
          run: () {
            widget.onMenu?.call();
            menu.open(context);
          },
        ),
        menu.command('/', AppCommand.search, listed: false),
        menu.command(':', AppCommand.commands, listed: false),
        KeyAction(
          '?',
          'names the keys, or not',
          run: () => setState(() => _tips = !_tips),
          listed: false,
        ),
      ]),
    ]);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final pressed = ModeKey.of(event, HardwareKeyboard.instance);
    if (pressed == null) return KeyEventResult.ignored;
    // What is typed in a field is typed; Escape is done with it.
    if (TypingKeys.typing) {
      if (pressed != ModeKey.escape) return KeyEventResult.ignored;
      _focus.requestFocus();
      return KeyEventResult.handled;
    }
    return (widget.onKey?.call(pressed) ?? false) ||
            _pressed.press(context, _keys(), pressed)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final tips = _tips || ref.watch(keyTipsProvider) == KeyTips.always;
    return Panel(
      rule: false,
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            if (!_focus.hasFocus) _focus.requestFocus();
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PaneHeader(
                title: widget.pane.label,
                about: widget.about,
                trailing: widget.trailing,
                closeTooltip: 'Close',
                onClose: () => _tabs.closePane(widget.pane),
              ),
              Expanded(
                child: TipsShown(shown: tips, child: widget.child),
              ),
              if (tips && widget.active)
                KeyStrip(
                  runSpacing: 3,
                  children: <Widget>[
                    for (final tip in ViewKeys.tipsOf(_keys())) KeyHint(tip),
                    if (_tips) const KeyHint('?  hides these'),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
