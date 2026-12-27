/// A cursor that goes to what stands beside what it is on — rows, cards, tiles,
/// however they are laid out — with a band behind it that glides there.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../look/here.dart';
import '../look/motion.dart';
import '../look/palette.dart';

/// Where the keys are among the [CursorSpot]s beneath a [CursorField]: on one
/// of them, and moved to the nearest in a direction.
///
/// Moved before anything has been laid out, by keys that came faster than a
/// frame, it goes there once something has.
class FieldCursor extends ChangeNotifier {
  FieldCursor({this._at});

  String? _at;
  final Map<String, _CursorSpotState> _spots = <String, _CursorSpotState>{};
  final List<VoidCallback> _waiting = <VoidCallback>[];
  _CursorFieldState? _field;

  /// Where it was across the way it last went: down a short row and on, it
  /// comes back to the column it was in.
  Offset? _line;

  /// The spot it is on: where it was put, if that is there and can be used,
  /// else where it starts, or the first.
  String? get at {
    if (_spots[_at]?.widget.enabled ?? false) return _at;
    final there = _spots.values.where((spot) => spot.widget.enabled);
    return (there.where((spot) => spot.widget.starts).firstOrNull ??
            there.firstOrNull)
        ?.widget
        .id;
  }

  /// The spot it was put on last, whether or not that is there just now.
  String? get putOn => _at;

  /// What the spot it is on says of itself, for the keys that act on it.
  Object? get about => _spots[at]?.widget.about;

  /// Puts it on [id].
  void put(String id) {
    if (_at == id) return;
    _at = id;
    _line = null;
    notifyListeners();
  }

  /// Brings the spot it is on into view, once that is there.
  void show() => _whenThere(() => _spots[at]?._reveal());

  /// Moves it to the nearest spot [way] from where it is, if there is one.
  void move(AxisDirection way) => _whenThere(() {
    final from = at;
    final here = from == null ? null : _rectOf(from);
    if (from == null || here == null) return;
    final line = _line ?? here.center;
    final upright = axisDirectionToAxis(way) == Axis.vertical;
    String? nearest;
    var least = double.infinity;
    for (final spot in _spots.values) {
      final id = spot.widget.id;
      if (id == from || !spot.widget.enabled) continue;
      final rect = _rectOf(id);
      if (rect == null) continue;
      final ahead = switch (way) {
        AxisDirection.up => here.top - rect.bottom,
        AxisDirection.down => rect.top - here.bottom,
        AxisDirection.left => here.left - rect.right,
        AxisDirection.right => rect.left - here.right,
      };
      // Rows may touch, by less than anyone sees.
      if (ahead < -2) continue;
      final (low, high, at) = upright
          ? (rect.left, rect.right, line.dx)
          : (rect.top, rect.bottom, line.dy);
      final aside = math.max(0.0, math.max(low - at, at - high));
      // Up and down keep to what is there; across, a column whose rows end
      // above still has a nearest one.
      if (upright && aside > here.width) continue;
      final distance =
          math.max(0, ahead) +
          aside * 3 +
          // Of two as near, the one whose middle is nearer.
          ((low + high) / 2 - at).abs() / 1000;
      if (distance < least) {
        least = distance;
        nearest = id;
      }
    }
    if (nearest == null) return;
    final there = _rectOf(nearest)!;
    _at = nearest;
    _line = upright
        ? Offset(line.dx, there.center.dy)
        : Offset(there.center.dx, line.dy);
    notifyListeners();
    _spots[nearest]!._reveal();
  });

  /// Does what the spot it is on is for.
  void enter() => _whenThere(() => _spots[at]?.widget.onEnter());

  void _whenThere(VoidCallback act) {
    if (_waiting.isEmpty && at != null && _rectOf(at!) != null) {
      act();
      return;
    }
    _waiting.add(act);
    if (_waiting.length > 1) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final waiting = List<VoidCallback>.of(_waiting);
        _waiting.clear();
        for (final each in waiting) {
          each();
        }
      })
      ..ensureVisualUpdate();
  }

  /// Where [id] stands in the field, once it is laid out.
  Rect? _rectOf(String id, [RenderObject? within]) {
    final box = _spots[id]?.context.findRenderObject();
    final field = within ?? _field?.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || field == null) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(field),
      Offset.zero & box.size,
    );
  }
}

/// About the spots [cursor] goes between.
class CursorField extends StatefulWidget {
  const CursorField({required this.cursor, required this.child, super.key});

  final FieldCursor cursor;
  final Widget child;

  @override
  State<CursorField> createState() => _CursorFieldState();
}

class _CursorFieldState extends State<CursorField> {
  @override
  void initState() {
    super.initState();
    widget.cursor._field = this;
  }

  @override
  void didUpdateWidget(CursorField old) {
    super.didUpdateWidget(old);
    if (old.cursor != widget.cursor) widget.cursor._field = this;
  }

  @override
  void dispose() {
    if (identical(widget.cursor._field, this)) widget.cursor._field = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _FieldScope(cursor: widget.cursor, child: widget.child);
}

class _FieldScope extends InheritedWidget {
  const _FieldScope({required this.cursor, required super.child});

  final FieldCursor cursor;

  static FieldCursor of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_FieldScope>()!.cursor;

  @override
  bool updateShouldNotify(_FieldScope old) => cursor != old.cursor;
}

/// Something the cursor can be on, which draws itself by whether it is.
class CursorSpot extends StatefulWidget {
  const CursorSpot({
    required this.id,
    required this.onEnter,
    required this.builder,
    this.enabled = true,
    this.starts = false,
    this.about,
    super.key,
  });

  /// Tells it from the others in the field.
  final String id;

  /// What it is for: done by Enter on it.
  final VoidCallback onEnter;
  final Widget Function(BuildContext context, {required bool here}) builder;

  /// Whether the cursor goes there at all.
  final bool enabled;

  /// Whether the cursor starts there, put nowhere yet.
  final bool starts;

  /// What the keys can do on it besides [onEnter], for what hands them out.
  final Object? about;

  @override
  State<CursorSpot> createState() => _CursorSpotState();
}

class _CursorSpotState extends State<CursorSpot> {
  FieldCursor? _cursor;
  bool _here = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cursor = _FieldScope.of(context);
    if (identical(cursor, _cursor)) return;
    _leave();
    _cursor = cursor
      .._spots[widget.id] = this
      ..addListener(_look);
    // Which spot it is on is known once all of them are there.
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  @override
  void didUpdateWidget(CursorSpot old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      final spots = _cursor!._spots;
      if (identical(spots[old.id], this)) spots.remove(old.id);
      spots[widget.id] = this;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  void _look() {
    if (!mounted) return;
    final here = _cursor?.at == widget.id;
    if (here != _here) setState(() => _here = here);
  }

  void _leave() {
    final cursor = _cursor;
    if (cursor == null) return;
    cursor.removeListener(_look);
    if (identical(cursor._spots[widget.id], this)) {
      cursor._spots.remove(widget.id);
    }
  }

  void _reveal() => Scrollable.ensureVisible(
    context,
    alignment: 0.5,
    duration: moving(context, Motion.glide),
    curve: Motion.ease,
  );

  /// Gone from the field as soon as it is taken from the window: what it was
  /// on is drawn once more before it is disposed of.
  @override
  void deactivate() {
    _leave();
    _cursor = null;
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, here: _here);
}

/// Draws a part of a [band], where one is having the colour [here].
typedef BandPart = void Function(Canvas canvas, RRect band, Color here);

/// The ground of some of a field's spots, a pane's say: the band behind the
/// one the cursor is on is drawn on it, and glides from one to another there.
class BandGround extends StatefulWidget {
  const BandGround({
    required this.child,
    this.fill = HereBand.paintFill,
    this.edge = HereBand.paintEdge,
    super.key,
  });

  final Widget child;

  /// Draws what lies behind the spot, and what goes over it: a part of the band
  /// each, in the colour of where one is.
  final BandPart fill;
  final BandPart edge;

  @override
  State<BandGround> createState() => _BandGroundState();
}

class _BandGroundState extends State<BandGround>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: Motion.glide,
    value: 1,
  );
  FieldCursor? _cursor;

  /// Where the band set out from, if from a spot of this ground.
  Rect? _from;
  Rect? _last;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cursor = _FieldScope.of(context);
    if (identical(cursor, _cursor)) return;
    _cursor?.removeListener(_moved);
    _cursor = cursor..addListener(_moved);
  }

  void _moved() {
    if (!mounted) return;
    _from = _last;
    if (stillness(context) || _glide.isAnimating) {
      _glide.value = 1;
    } else {
      _glide.forward(from: 0);
    }
  }

  /// Where the band is just now, or null while the cursor is elsewhere.
  Rect? _band() {
    final cursor = _cursor;
    final box = context.findRenderObject();
    final at = cursor?.at;
    if (at == null || box is! RenderBox) return _last = null;
    // Of another ground, it is no spot of this one.
    var on = false;
    cursor!._spots[at]!.context.visitAncestorElements((element) {
      if (element.widget is! BandGround) return true;
      on = identical(element, context);
      return false;
    });
    final rect = on ? cursor._rectOf(at, box) : null;
    if (rect == null) return _last = null;
    final from = _from;
    if (from == null || _glide.value == 1) return _last = rect;
    return _last = Rect.lerp(from, rect, Motion.ease.transform(_glide.value));
  }

  Listenable get _changes => Listenable.merge(<Listenable?>[_glide, _cursor]);

  @override
  void dispose() {
    _cursor?.removeListener(_moved);
    _glide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _BandPainter(_band, _changes, widget.fill, context.here),
    foregroundPainter: _BandPainter(_band, _changes, widget.edge, context.here),
    child: widget.child,
  );
}

class _BandPainter extends CustomPainter {
  const _BandPainter(this.band, Listenable moved, this.draw, this.here)
    : super(repaint: moved);

  final Rect? Function() band;

  final BandPart draw;
  final Color here;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = band();
    if (rect == null) return;
    draw(canvas, Corners.row.toRRect(rect), here);
  }

  // What it is drawn behind may have been laid out again.
  @override
  bool shouldRepaint(_BandPainter old) => true;
}
