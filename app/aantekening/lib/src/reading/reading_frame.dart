/// The phone's window but for what is in it: the bar along its foot, what is
/// read as a sheet over it, and between them the layer, which comes up from
/// behind the bar as it does on the computer, or along with a finger (ADR 79).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../look/frame.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/size_reporter.dart';

class ReadingFrame extends StatefulWidget {
  const ReadingFrame({
    required this.child,
    required this.bar,
    required this.layer,
    required this.onCall,
    required this.onAway,
    this.place,
    this.barShown = true,
    this.whole = false,
    super.key,
  });

  /// What is read.
  final Widget child;
  final Widget bar;

  /// What the layer shows, no taller than it has room for; null while it is
  /// away.
  final Widget? layer;

  /// Which place that is: another one is in its place at once, only the edge of
  /// the layer going to where it ends.
  final Object? place;

  /// The bar was drawn up; and the layer was sent away, null where there is
  /// nothing beneath it to go to.
  final VoidCallback onCall;
  final VoidCallback? onAway;

  /// Whether the bar shows: over a page it goes while one reads on.
  final bool barShown;

  /// Whether the layer may take the whole height, for what is typed in it.
  final bool whole;

  /// How tall the bar is.
  static const double tall = Sizes.touch;

  /// How much of the foot of the screen it takes, with what the system keeps
  /// for itself there: that is the page's while the bar is away.
  static double footOf(BuildContext context) =>
      tall + MediaQuery.paddingOf(context).bottom;

  /// How tall the layer about [context] is as yet: what is not there to be
  /// shown in it keeps it so.
  static double extentOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Extent>()?.extent ?? 0;

  @override
  State<ReadingFrame> createState() => _ReadingFrameState();
}

class _ReadingFrameState extends State<ReadingFrame>
    with TickerProviderStateMixin {
  /// How much of the window's height the layer takes at most.
  static const double _most = 0.82;

  /// How much of what is read there is to see at least, to go back to it by.
  static const double _seen = 32;

  /// How far it is drawn down to go, of its height, how far up to come, and
  /// how fast a throw that does either is, in pixels a second.
  static const double _far = 0.25;
  static const double _fast = 500;

  /// How far out the layer's edge is, in pixels.
  late final AnimationController _edge = AnimationController.unbounded(
    vsync: this,
  )..addStatusListener(_ran);

  /// How much of the bar there is to see.
  late final AnimationController _bar = AnimationController(
    vsync: this,
    duration: Motion.arrive,
    value: widget.barShown ? 1 : 0,
  );

  /// How tall the layer is, once it has been laid out.
  double _extent = 0;

  /// Whether the layer comes and goes along with its edge, rather than being in
  /// its place with only the edge moving.
  bool _along = true;

  /// Whether a finger has hold of it, and whether that called it.
  bool _held = false;
  bool _called = false;

  /// What was last shown, kept as it is while it goes.
  Widget? _shown;

  @override
  void initState() {
    super.initState();
    _shown = widget.layer;
  }

  @override
  void didUpdateWidget(ReadingFrame old) {
    super.didUpdateWidget(old);
    if (old.barShown != widget.barShown) {
      widget.barShown ? _run(_bar, 1) : _run(_bar, 0);
    }
    if (widget.layer case final layer?) {
      if (old.layer == null) _along = true;
      if (old.layer != null && old.place != widget.place) _along = false;
      _shown = layer;
      if (old.layer == null && _extent > 0) _settle();
    } else if (old.layer != null) {
      _held = false;
      _along = true;
      _settle();
    }
  }

  @override
  void dispose() {
    _edge.dispose();
    _bar.dispose();
    super.dispose();
  }

  void _run(AnimationController which, double to) {
    if (stillness(context)) {
      which.value = to;
      _ran(AnimationStatus.completed);
    } else {
      which.animateTo(to, duration: Motion.arrive, curve: Motion.ease);
    }
  }

  void _laidOut(Size size) {
    if (!mounted || size.height == _extent) return;
    final before = _extent;
    // How far it is from its place shows at once, with a finger on it too.
    setState(() => _extent = size.height);
    if (widget.layer == null || _held) return;
    // On its way it goes on to where it now ends.
    if (before > 0 && _edge.value >= before - 0.5) _along = false;
    _settle();
  }

  void _settle() => _run(_edge, widget.layer == null ? 0 : _extent);

  void _ran(AnimationStatus status) {
    if (status != AnimationStatus.completed ||
        widget.layer != null ||
        _edge.value > 0 ||
        _shown == null) {
      return;
    }
    // Gone: nothing of it is kept.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted || widget.layer != null || _edge.value > 0) return;
        setState(() {
          _shown = null;
          _extent = 0;
        });
      })
      ..ensureVisualUpdate();
  }

  // ── Along with a finger ───────────────────────────────────────────────

  void _take() {
    _held = true;
    _along = true;
    _edge.stop();
    _called = widget.layer == null;
    if (_called) widget.onCall();
  }

  void _draw(double by) {
    if (!_held) return;
    // Before it is laid out, as far as the finger went is kept.
    final most = _extent > 0 ? _extent : double.infinity;
    _edge.value = (_edge.value - by).clamp(0.0, most);
  }

  void _letGo(double speed) {
    if (!_held) return;
    _held = false;
    final away = widget.onAway;
    final out = _extent == 0 ? 1.0 : _edge.value / _extent;
    final goes = speed.abs() > _fast
        ? speed > 0
        : out < (_called ? _far : 1 - _far);
    if (goes && away != null) {
      away();
    } else {
      _settle();
    }
  }

  /// A list in it that scrolls is not drawn by: a finger does the one or the
  /// other, never both.
  Widget _drawn(Widget child) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragStart: (_) => _take(),
    onVerticalDragUpdate: (details) => _draw(details.primaryDelta ?? 0),
    onVerticalDragEnd: (details) => _letGo(details.primaryVelocity ?? 0),
    onVerticalDragCancel: () => _letGo(0),
    child: child,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final area = constraints.biggest;
      final tall = ReadingFrame.footOf(context);
      final room = math.max(0.0, area.height - tall - _seen);
      final most = widget.whole ? room : math.min(area.height * _most, room);
      final open = widget.layer != null;
      final shown = _shown;
      final layer = shown == null
          ? null
          : IgnorePointer(
              ignoring: !open,
              child: _drawn(
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: area.width,
                    maxWidth: area.width,
                    maxHeight: most,
                  ),
                  child: SizeReporter(
                    onSize: _laidOut,
                    child: Material(
                      type: MaterialType.transparency,
                      child: _Extent(_extent, child: shown),
                    ),
                  ),
                ),
              ),
            );
      final bar = SizedBox(
        height: tall,
        child: _drawn(
          Align(
            alignment: Alignment.topCenter,
            child: SizedBox(height: ReadingFrame.tall, child: widget.bar),
          ),
        ),
      );
      final sheet = RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            widget.child,
            // A press on what is read sends the layer away, and does nothing
            // more.
            if (open && widget.onAway != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onAway,
              ),
          ],
        ),
      );
      return AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[_edge, _bar]),
        builder: (context, _) {
          final out = _edge.value;
          final shape = _Sheet(math.min(tall * _bar.value + out, area.height));
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Align(alignment: Alignment.bottomCenter, child: bar),
              if (layer != null)
                Padding(
                  padding: EdgeInsets.only(bottom: tall),
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Transform.translate(
                        offset: Offset(
                          0,
                          _along ? math.max(0, _extent - out) : 0,
                        ),
                        // Not to be seen before it is known how tall it is.
                        child: Opacity(
                          opacity: _extent == 0 ? 0 : 1,
                          child: layer,
                        ),
                      ),
                    ),
                  ),
                ),
              IgnorePointer(
                child: CustomPaint(painter: SheetShadow(shape, out)),
              ),
              ClipRRect(clipper: SheetClip(shape), child: sheet),
            ],
          );
        },
      );
    },
  );
}

/// How tall the layer is, for [ReadingFrame.extentOf].
class _Extent extends InheritedWidget {
  const _Extent(this.extent, {required super.child});

  final double extent;

  @override
  bool updateShouldNotify(_Extent old) => false;
}

/// What there is to see of what is read: all of it but for [foot], its corners
/// soft all round.
class _Sheet extends SheetShape {
  const _Sheet(this.foot);

  final double foot;

  @override
  RRect within(Size size) => Corners.page.toRRect(
    Rect.fromLTRB(0, 0, size.width, math.max(0, size.height - foot)),
  );

  @override
  bool operator ==(Object other) => other is _Sheet && other.foot == foot;

  @override
  int get hashCode => foot.hashCode;
}
