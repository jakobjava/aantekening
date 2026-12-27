/// The keys of typing, the same in every field and every app (grondwet 9.1):
/// Ctrl+W takes back a word and Ctrl+U everything before the caret, Ctrl+A
/// goes to the start and Ctrl+E to the end, and Ctrl+N and Ctrl+P go down
/// and up the rows beneath the field.
///
/// A text box on the page is typed in with a word processor's keys, which it
/// answers itself: Ctrl+A selects everything there, Ctrl+U underlines and
/// Ctrl+E is code. Of these it has Ctrl+W.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'key_chord.dart';

/// Going [by] rows down what a field has beneath it, while typing in it.
class StepRowIntent extends Intent {
  const StepRowIntent(this.by);

  final int by;
}

/// Gives every field in [child] the keys of typing.
class TypingKeys extends StatelessWidget {
  const TypingKeys({required this.child, super.key});

  final Widget child;

  static const Map<ShortcutActivator, Intent>
  _keys = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.keyW, control: true):
        DeleteToNextWordBoundaryIntent(forward: false),
    SingleActivator(LogicalKeyboardKey.keyU, control: true):
        DeleteToLineBreakIntent(forward: false),
    SingleActivator(
      LogicalKeyboardKey.keyA,
      control: true,
    ): ExtendSelectionToLineBreakIntent(
      forward: false,
      collapseSelection: true,
    ),
    SingleActivator(
      LogicalKeyboardKey.keyE,
      control: true,
    ): ExtendSelectionToLineBreakIntent(
      forward: true,
      collapseSelection: true,
    ),
    SingleActivator(LogicalKeyboardKey.keyN, control: true): StepRowIntent(1),
    SingleActivator(LogicalKeyboardKey.keyP, control: true): StepRowIntent(-1),
  };

  /// Whether words are being typed in a field just now.
  static bool get typing {
    final at = FocusManager.instance.primaryFocus?.context;
    return at != null &&
        Actions.maybeFind<DeleteToNextWordBoundaryIntent>(at) != null;
  }

  /// Whether [chord] is typing's just now rather than a command's: words are
  /// being typed, and there it does something. So Ctrl+W closes a tab, but
  /// never while its words are being typed.
  static bool takes(KeyChord chord) {
    final typing = FocusManager.instance.primaryFocus?.context;
    if (typing == null) return false;
    for (final MapEntry(key: activator, value: intent) in _keys.entries) {
      activator as SingleActivator;
      if (KeyChord(activator.trigger, control: true) == chord) {
        return switch (intent) {
          DeleteToNextWordBoundaryIntent() =>
            Actions.maybeFind<DeleteToNextWordBoundaryIntent>(typing) != null,
          StepRowIntent() => Actions.maybeFind<StepRowIntent>(typing) != null,
          _ => false,
        };
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      Shortcuts(shortcuts: _keys, debugLabel: 'typing', child: child);
}

/// Takes the keys that go from row to row while typing in [child].
class RowsBeneath extends StatelessWidget {
  const RowsBeneath({required this.onStep, required this.child, super.key});

  /// Goes so many rows down; up, where it is less than nothing.
  final ValueChanged<int> onStep;
  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: <Type, Action<Intent>>{
      StepRowIntent: CallbackAction<StepRowIntent>(
        onInvoke: (intent) {
          onStep(intent.by);
          return null;
        },
      ),
    },
    child: child,
  );
}
