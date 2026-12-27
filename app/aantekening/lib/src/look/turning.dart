/// One view taking the place of another (grondwet 9.3, A10): what lies deeper
/// slides in from the right, over what was there; going back is the same the
/// other way round; and what lies beside it comes up as the old one fades.
library;

import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'palette.dart';

class Turning extends StatefulWidget {
  const Turning({
    required this.place,
    required this.depth,
    required this.child,
    this.atOnce = false,
    super.key,
  });

  /// What [child] shows: another place turns to it.
  final Object place;

  /// How deep it lies among the places there are.
  final int depth;

  /// Whether this one is there at once: it is uncovered by something else going.
  final bool atOnce;
  final Widget child;

  @override
  State<Turning> createState() => _TurningState();
}

enum _Way { deeper, back, beside }

class _TurningState extends State<Turning> with SingleTickerProviderStateMixin {
  late final AnimationController _time =
      AnimationController(vsync: this, value: 1)..addStatusListener((status) {
        if (status == AnimationStatus.completed && _leaving != null) {
          setState(() => _leaving = null);
        }
      });

  /// What was there, until it is gone; and which of all there were is there.
  Widget? _leaving;
  int _count = 0;
  _Way _way = _Way.beside;

  @override
  void didUpdateWidget(Turning old) {
    super.didUpdateWidget(old);
    if (old.place == widget.place) return;
    _count++;
    if (widget.atOnce || stillness(context)) {
      _leaving = null;
      _time.value = 1;
      return;
    }
    _leaving = old.child;
    _way = widget.depth > old.depth
        ? _Way.deeper
        : widget.depth < old.depth
        ? _Way.back
        : _Way.beside;
    _time
      ..duration = _way == _Way.beside ? Motion.arrive : Motion.slide
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final here = _Turned(
      key: ValueKey<int>(_count),
      time: _time,
      way: _way,
      coming: true,
      child: widget.child,
    );
    final leaving = _leaving;
    if (leaving == null) return Stack(children: <Widget>[here]);
    final gone = _Turned(
      key: ValueKey<int>(_count - 1),
      time: _time,
      way: _way,
      coming: false,
      child: leaving,
    );
    return ClipRect(
      child: Stack(
        children: _way == _Way.back
            ? <Widget>[here, gone]
            : <Widget>[gone, here],
      ),
    );
  }
}

/// [child] on its way in or out.
class _Turned extends StatelessWidget {
  const _Turned({
    required this.time,
    required this.way,
    required this.coming,
    required this.child,
    super.key,
  });

  final Animation<double> time;
  final _Way way;
  final bool coming;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      ignoring: !coming,
      child: ExcludeSemantics(
        excluding: !coming,
        child: AnimatedBuilder(
          animation: time,
          child: RepaintBoundary(child: child),
          builder: (context, child) {
            final along = Motion.ease.transform(time.value);
            var across = 0.0;
            var up = 0.0;
            var dark = 0.0;
            var there = 1.0;
            switch (way) {
              case _Way.deeper when coming:
                across = 1 - along;
              case _Way.deeper:
                across = -along / 4;
                dark = 0.35 * along;
              case _Way.back when coming:
                across = (along - 1) / 4;
                dark = 0.35 * (1 - along);
              case _Way.back:
                across = along;
              case _Way.beside when coming:
                there = time.value;
                up = 4 * (1 - along);
              case _Way.beside:
                there = (1 - time.value * 2.2).clamp(0, 1);
            }
            return FractionalTranslation(
              translation: Offset(across, 0),
              child: Transform.translate(
                offset: Offset(0, up),
                child: Opacity(
                  opacity: there,
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      color: Color.fromRGBO(0, 0, 0, dark),
                    ),
                    child: child,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}
