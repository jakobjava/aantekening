/// What lies behind something that can be pressed: a band, there at once under
/// the pointer or a finger, and fading when it goes (grondwet 9.3).
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'here.dart';
import 'motion.dart';
import 'palette.dart';

/// About a row of a list whose cursor may be on it: whether the band that goes
/// along with the cursor is behind it. Then the pointer over it changes
/// nothing, as what is picked is brighter already: an ink over it has the
/// band's own colour, not a transparent one, which it would lay on as black.
class OnCursorBand extends InheritedWidget {
  const OnCursorBand({required this.there, required super.child, super.key});

  final bool there;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OnCursorBand>()?.there ??
      false;

  @override
  bool updateShouldNotify(OnCursorBand old) => old.there != there;
}

extension AsideAccess on BuildContext {
  /// How something is said about a row: quietly, but on the coloured band of
  /// the cursor as brightly as the rest of it, to be read there.
  TextStyle get aside => OnCursorBand.of(this)
      ? Lettering.label(color: Palette.text)
      : Lettering.aside;
}

class Band extends StatefulWidget {
  const Band({
    required this.child,
    required this.onTap,
    this.onMenu,
    this.lit = false,
    this.corners = Corners.row,
    super.key,
  });

  final Widget child;

  /// Null for what cannot be pressed.
  final VoidCallback? onTap;

  /// Shows what can be done with it: a right-click, or a long press.
  final VoidCallback? onMenu;

  /// Whether it is the one picked, where nothing glides behind it.
  final bool lit;
  final BorderRadius corners;

  @override
  State<Band> createState() => _BandState();
}

class _BandState extends State<Band> {
  bool _over = false;
  bool _down = false;

  void _press({required bool down}) {
    if (down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final tap = widget.onTap;
    final over = _over && !OnCursorBand.of(context);
    final shown = widget.lit || (tap != null && (_down || over));
    final colour = widget.lit
        ? context.hereBand
        : _down
        ? Palette.picked
        : Palette.raised;
    return Semantics(
      button: tap != null,
      child: MouseRegion(
        cursor: tap == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (event) {
          // A finger that lifts leaves no pointer resting there.
          if (event.kind != PointerDeviceKind.touch) {
            setState(() => _over = true);
          }
        },
        onExit: (_) => setState(() => _over = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: tap,
          onTapDown: tap == null ? null : (_) => _press(down: true),
          onTapUp: tap == null ? null : (_) => _press(down: false),
          onTapCancel: tap == null ? null : () => _press(down: false),
          onSecondaryTap: widget.onMenu,
          onLongPress: widget.onMenu,
          child: AnimatedContainer(
            duration: shown ? Duration.zero : moving(context, Motion.release),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: shown ? colour : Palette.raised.withValues(alpha: 0),
              borderRadius: widget.corners,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
