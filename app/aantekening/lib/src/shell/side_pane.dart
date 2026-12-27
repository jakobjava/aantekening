/// What stands beside a page, as the chat, the graph and the settings do: a
/// window of its own with a head and, while they are asked for, its keys along
/// its foot (ADRs 74 and 76).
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
    this.field,
    this.nothingTyped,
    this.closeTooltip = 'Close',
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

  /// What is typed into, in a pane that is for typing: it has the keys as the
  /// pane is given them, and Escape goes from it to the page. With no page
  /// beside it [keys] have them then, until it is typed into again.
  final FocusNode? field;

  /// Whether nothing is typed in [field] yet: Space opens the menu then, as on
  /// the page, since nothing typed begins with one.
  final bool Function()? nothingTyped;
  final String closeTooltip;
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

  /// What has the keys first.
  FocusNode get _home => widget.field ?? _focus;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_refocused);
    if (widget.active) _takeKeys();
  }

  @override
  void didUpdateWidget(SidePaneFrame old) {
    super.didUpdateWidget(old);
    if (widget.active && (!old.active || widget.field != old.field)) {
      _takeKeys();
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _takeKeys() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && widget.active && !_home.hasFocus) _home.requestFocus();
  });

  /// Its keys are named only while they are what is pressed.
  void _refocused() {
    if (widget.field != null) setState(() {});
  }

  void _escape() {
    widget.onEscape?.call();
    _tabs.toBeside();
  }

  void _openMenu() {
    widget.onMenu?.call();
    WindowMenu(ref).open(context);
  }

  KeyLayer _keys() {
    final menu = WindowMenu(ref);
    final own = widget.keys();
    return KeyLayer(own.title, <KeyGroup>[
      ...own.groups,
      KeyGroup(<KeyAction>[
        KeyAction(ModeKey.escape, 'to the page', run: _escape),
        KeyAction('q', 'close', run: () => _tabs.closePane(widget.pane)),
        KeyAction(ModeKey.space, 'menu', run: _openMenu),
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

  /// Whether a space would not be one of something typed.
  bool get _spaceIsFree => widget.field!.hasFocus
      ? widget.nothingTyped?.call() ?? false
      : !TypingKeys.typing;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final pressed = ModeKey.of(event, HardwareKeyboard.instance);
    if (pressed == null) return KeyEventResult.ignored;
    // What is typed in a field is typed; Escape is done with it, and Space
    // opens the menu before anything is. Nor is another key a command beside
    // one, on words picked out to copy: it may be meant for the field.
    final forTyping = widget.field != null;
    if (TypingKeys.typing || forTyping && !_focus.hasPrimaryFocus) {
      if (pressed == ModeKey.space && forTyping && _spaceIsFree) {
        _openMenu();
        return KeyEventResult.handled;
      }
      if (pressed != ModeKey.escape) return KeyEventResult.ignored;
      if (forTyping && ref.read(tabsProvider).beside != null) {
        _escape();
      } else {
        _focus.requestFocus();
      }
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
            if (!_focus.hasFocus) _home.requestFocus();
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PaneHeader(
                title: widget.pane.label,
                about: widget.about,
                trailing: widget.trailing,
                closeTooltip: widget.closeTooltip,
                onClose: () => _tabs.closePane(widget.pane),
              ),
              Expanded(
                child: TipsShown(shown: tips, child: widget.child),
              ),
              if (tips &&
                  widget.active &&
                  (widget.field == null || _focus.hasPrimaryFocus))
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
