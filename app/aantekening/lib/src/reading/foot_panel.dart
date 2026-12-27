/// A panel on a phone (grondwet A7): it slides up from the foot and lies
/// there, the whole width, as high as it needs and four fifths of the screen
/// at most.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../look/controls.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/tones.dart';

/// Shows [builder]'s slivers under the heading [title]; it closes with back,
/// with a tap beside it, and drawn down with a finger.
Future<T?> showFootPanel<T>({
  required BuildContext context,
  required String title,
  required List<Widget> Function(BuildContext context) builder,
  String aside = '',
}) => showAppDialog<T>(
  context: context,
  fromFoot: true,
  builder: (context) => Align(
    alignment: Alignment.bottomCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: double.infinity,
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: _DrawnDown(
        child: Material(
          color: context.tones.raised,
          borderRadius: Corners.foot,
          clipBehavior: Clip.antiAlias,
          child: CustomScrollView(
            shrinkWrap: true,
            // One that fits is drawn down too.
            physics: const AlwaysScrollableScrollPhysics(
              parent: ClampingScrollPhysics(),
            ),
            slivers: <Widget>[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverToBoxAdapter(child: Heading(title, aside: aside)),
              ),
              ...builder(context),
              const SliverToBoxAdapter(child: SizedBox(height: Sizes.groupGap)),
            ],
          ),
        ),
      ),
    ),
  ),
);

/// [child], a list, which goes down along with a finger that draws it on past
/// its beginning: let go far enough down, or thrown, it closes, and otherwise
/// it goes back up.
class _DrawnDown extends StatefulWidget {
  const _DrawnDown({required this.child});

  final Widget child;

  @override
  State<_DrawnDown> createState() => _DrawnDownState();
}

class _DrawnDownState extends State<_DrawnDown>
    with SingleTickerProviderStateMixin {
  /// How far down it is, going back to nothing.
  late final AnimationController _back = AnimationController.unbounded(
    vsync: this,
  );

  /// How far down it closes, of its height, and how fast a throw that does
  /// is, in pixels a second.
  static const double _far = 0.25;
  static const double _fast = 700;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  bool _scrolled(ScrollNotification scrolled) {
    switch (scrolled) {
      case OverscrollNotification(dragDetails: _?, :final overscroll)
          when overscroll < 0 || _back.value > 0:
        _back.value = math.max(0, _back.value - overscroll);
      case ScrollUpdateNotification(dragDetails: _?, :final scrollDelta?)
          when _back.value > 0:
        _back.value = math.max(0, _back.value - scrollDelta);
      case ScrollEndNotification(:final dragDetails) when _back.value > 0:
        final speed = dragDetails?.primaryVelocity ?? 0;
        if (_back.value > (context.size?.height ?? 0) * _far || speed > _fast) {
          Navigator.pop(context);
        } else {
          _back.animateTo(
            0,
            duration: moving(context, Motion.arrive),
            curve: Motion.ease,
          );
        }
      case _:
        break;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _scrolled,
        child: AnimatedBuilder(
          animation: _back,
          builder: (context, child) =>
              Transform.translate(offset: Offset(0, _back.value), child: child),
          // It goes down itself, in place of stretching.
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(overscroll: false),
            child: widget.child,
          ),
        ),
      );
}
