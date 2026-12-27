/// Rows that show what became of them when what lies in one of them opens or
/// shuts, or another word is typed: those that stay move to their new places,
/// those that came fade in from under the one before them (grondwet 9.3).
library;

import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'palette.dart';

/// Puts [child], the row at [index], where it is on its way.
typedef RowMover = Widget Function(int index, Widget child);

class MovingRows extends StatefulWidget {
  const MovingRows({
    required this.keys,
    required this.extent,
    required this.builder,
    this.duration = Motion.fold,
    super.key,
  });

  /// What tells each row from the others, in their order.
  final List<String> keys;

  /// How tall a row is.
  final double extent;
  final Widget Function(BuildContext context, RowMover mover) builder;
  final Duration duration;

  @override
  State<MovingRows> createState() => _MovingRowsState();
}

class _MovingRowsState extends State<MovingRows>
    with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );

  /// Where each row was, by its key, in rows.
  Map<String, double> _from = const <String, double>{};

  double get _along => Motion.ease.transform(_time.value);

  /// How far row [index] is from its place, in rows, and whether it is new.
  (double, bool) _off(int index, List<String> keys) {
    if (_from[keys[index]] case final was?) return (was - index, false);
    // It came: from under the row before it that was there.
    for (var above = index - 1; above >= 0; above--) {
      if (_from[keys[above]] case final was?) return (was - index, true);
    }
    return (0, true);
  }

  @override
  void didUpdateWidget(MovingRows old) {
    super.didUpdateWidget(old);
    final before = old.keys;
    final now = widget.keys;
    if (identical(before, now) || _same(before, now)) return;
    final left = 1 - _along;
    // From where they are, which is on the way if they still move.
    final at = <String, double>{
      for (var i = 0; i < before.length; i++)
        before[i]: i + (_time.isAnimating ? _off(i, before).$1 * left : 0),
    };
    final stayed = now.where(at.containsKey).length;
    // Another list altogether takes its place at once.
    if (stayed == 0 || stillness(context)) {
      _from = const <String, double>{};
      _time.value = 1;
      return;
    }
    _from = at;
    _time.forward(from: 0);
  }

  static bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  Widget _move(int index, Widget child) => AnimatedBuilder(
    animation: _time,
    child: child,
    builder: (context, child) {
      var off = 0.0;
      var there = 1.0;
      if (_time.isAnimating && index < widget.keys.length) {
        final (from, came) = _off(index, widget.keys);
        off = from * (1 - _along);
        if (came) there = _time.value;
      }
      return Transform.translate(
        offset: Offset(0, off * widget.extent),
        child: Opacity(opacity: there, child: child),
      );
    },
  );

  @override
  Widget build(BuildContext context) => widget.builder(context, _move);
}
