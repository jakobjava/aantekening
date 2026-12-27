/// How one page takes the place of another, where they lie over each other as
/// on a phone (grondwet A10).
library;

import 'package:flutter/material.dart';

import 'palette.dart';

/// What is opened slides in from the right, over what was there, which goes a
/// quarter of the way to the left and darkens; going back is the same the
/// other way round.
class PageSlide extends PageTransitionsBuilder {
  const PageSlide();

  @override
  Duration get transitionDuration => Motion.slide;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => Slid(animation, beneath: secondaryAnimation, child: child);
}

/// [child] on its way in as [animation] runs up, and beneath another page as
/// [beneath] does.
class Slid extends StatelessWidget {
  const Slid(
    this.animation, {
    required this.beneath,
    required this.child,
    super.key,
  });

  final Animation<double> animation;
  final Animation<double> beneath;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[animation, beneath]),
      child: child,
      builder: (context, child) {
        final away = 1 - Motion.ease.transform(animation.value);
        final under = Motion.ease.transform(beneath.value);
        return FractionalTranslation(
          translation: Offset(away - under / 4, 0),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              color: Color.fromRGBO(0, 0, 0, 0.35 * under),
            ),
            child: child,
          ),
        );
      },
    );
  }
}
