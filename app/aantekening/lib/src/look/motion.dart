/// Dialogs and messages: they appear and go at once, as everything does —
/// nothing settles, fades or glides.
library;

import 'package:flutter/material.dart';

import 'panel.dart';
import 'tones.dart';

/// Shows the dialog [builder] makes — on a [Panel], as every one is — over
/// [context], at once.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: context.tones.scrim,
  transitionDuration: Duration.zero,
  pageBuilder: (context, _, _) => SafeArea(child: Builder(builder: builder)),
);

/// Saying something along the foot of the window [context] is in.
extension SayInWindow on BuildContext {
  /// Says [message] along the foot of the window, if there is one to say
  /// it in — or where a [SaidInPlace] about it says things.
  void say(String message) {
    final place = getInheritedWidgetOfExactType<SaidInPlace>();
    if (place != null) return place.say(message);
    ScaffoldMessenger.maybeOf(this)?.showMessage(message);
  }
}

/// About a window that says things in a place of its own, where they stay
/// until something else is done, as a phone's does (grondwet A7).
class SaidInPlace extends InheritedWidget {
  const SaidInPlace({required this.say, required super.child, super.key});

  final ValueChanged<String> say;

  @override
  bool updateShouldNotify(SaidInPlace oldWidget) => false;
}

/// Messages along the foot of the window, on a panel.
extension AppMessages on ScaffoldMessengerState {
  /// Says [message] along the foot of the window, with [action], if given,
  /// beside it — named as its label says. It goes by itself after a while.
  void showMessage(
    String message, {
    ({String label, VoidCallback run})? action,
  }) {
    showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        clipBehavior: Clip.none,
        persist: false,
        content: _Message(
          message: message,
          action: action == null
              ? null
              : (
                  label: action.label,
                  run: () {
                    hideCurrentSnackBar();
                    action.run();
                  },
                ),
        ),
      ),
      snackBarAnimationStyle: AnimationStyle.noAnimation,
    );
  }

  /// Says [message] in place of what was said before, with a way to [undo]
  /// what it tells of.
  void showUndoable(String message, VoidCallback undo) {
    hideCurrentSnackBar();
    LastUndo._run = undo;
    showMessage(message, action: (label: 'Undo', run: LastUndo.take));
  }
}

/// The way back from what was last said to be undone: the message's own
/// button takes it, and so does `u`, after the message has gone as well.
abstract final class LastUndo {
  static VoidCallback? _run;

  static bool get isThere => _run != null;

  /// Undoes it, once.
  static void take() {
    final run = _run;
    _run = null;
    run?.call();
  }
}

/// A message on a panel, and what can be done about it.
class _Message extends StatelessWidget {
  const _Message({required this.message, this.action});

  final String message;
  final ({String label, VoidCallback run})? action;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    return Panel(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 6, action == null ? 16 : 6, 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  message,
                  style: TextStyle(color: context.tones.text),
                ),
              ),
            ),
            if (action != null)
              TextButton(onPressed: action.run, child: Text(action.label)),
          ],
        ),
      ),
    );
  }
}

/// Pages that take each other's place at once.
class SuddenPageTransitions extends PageTransitionsBuilder {
  const SuddenPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
