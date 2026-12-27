/// Dialogs and messages, and how they come and go: a little up and into
/// their place, there to be used from the first frame (grondwet 9.3).
library;

import 'package:flutter/material.dart';

import 'palette.dart';
import 'panel.dart';
import 'tones.dart';

/// Whether the system asks for less movement: then there is none.
bool stillness(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// [duration], or none where the system asks for less movement.
Duration moving(BuildContext context, Duration duration) =>
    stillness(context) ? Duration.zero : duration;

/// Shows the dialog [builder] makes — on a [Panel], as every one is — over
/// [context]. With [fromFoot] it slides up from the foot of the window.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool fromFoot = false,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: context.tones.scrim,
  transitionDuration: moving(context, Motion.arrive),
  pageBuilder: (context, _, _) => SafeArea(child: Builder(builder: builder)),
  transitionBuilder: (context, animation, _, child) =>
      Coming(animation, fromFoot: fromFoot, child: child),
);

/// [child], coming as [animation] runs up and going as it runs back: fading,
/// up by 6 and from 98 % of its size — or up from the foot of the window.
class Coming extends StatelessWidget {
  const Coming(
    this.animation, {
    required this.child,
    this.fromFoot = false,
    super.key,
  });

  final Animation<double> animation;
  final Widget child;
  final bool fromFoot;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final there = Motion.ease.transform(animation.value);
      if (fromFoot) {
        return FractionalTranslation(
          translation: Offset(0, 1 - there),
          child: child,
        );
      }
      final going = animation.status == AnimationStatus.reverse;
      return Opacity(
        opacity: there,
        // What goes only fades.
        child: Transform.translate(
          offset: Offset(0, going ? 0 : 6 * (1 - there)),
          child: Transform.scale(
            scale: going ? 1 : 0.98 + 0.02 * there,
            child: child,
          ),
        ),
      );
    },
  );
}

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
      snackBarAnimationStyle: stillness(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Motion.arrive,
              reverseDuration: Motion.go,
            ),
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
