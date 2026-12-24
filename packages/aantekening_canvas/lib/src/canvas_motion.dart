/// The one way the page moves by itself: flicked by fingers, it runs out
/// (grondwet 9). Everything else it does at once, and it stops dead at
/// its edges.
library;

import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'canvas_controller.dart';

/// Runs a view on after a flick, frame by frame, slowing as a thrown sheet
/// of paper would. [pan] moves the view by so many screen pixels, and says
/// whether it moved: a flick against an edge is over.
class Coasting {
  Coasting(TickerProvider vsync, {required this.pan}) {
    _ticker = vsync.createTicker(_tick);
  }

  final bool Function(Offset delta) pan;
  late final Ticker _ticker;

  /// How quickly a flick slows: its speed falls by a factor of e every this
  /// many seconds, so it coasts about this many seconds' worth of its
  /// starting speed.
  static const double _coast = 0.45;

  /// Flicks slower than this, in pixels per second, are not worth coasting.
  static const double minSpeed = 150;

  /// The fastest a flick starts, in pixels per second: a hard one coasts
  /// four screens or so.
  static const double maxSpeed = 9000;

  Offset _velocity = Offset.zero;
  Duration _last = Duration.zero;

  /// Whether the view is moving by itself.
  bool get isMoving => _ticker.isActive;

  /// How fast it is coasting, in screen pixels per second.
  Offset get velocity => _velocity;

  /// Coasts on at [velocity], in screen pixels per second of panning, if it
  /// is quick enough to be a flick; else stops.
  void fling(Offset velocity) {
    final speed = velocity.distance;
    if (speed < minSpeed) return stop();
    _velocity = velocity * (math.min(speed, maxSpeed) / speed);
    if (isMoving) return;
    _last = Duration.zero;
    _ticker.start();
  }

  /// Stops at once: fingers have taken hold of the view, or it is moved
  /// some other way.
  void stop() {
    _velocity = Offset.zero;
    _ticker.stop();
  }

  void dispose() => _ticker.dispose();

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (seconds <= 0) return;
    // The exact distance an exponentially slowing flick covers in this
    // time, so it goes as far at 30 frames a second as at 120.
    final decay = math.exp(-seconds / _coast);
    final moved = pan(_velocity * (_coast * (1 - decay)));
    _velocity *= decay;
    if (!moved || _velocity.distance < 20) stop();
  }
}

/// [Coasting] of the page [controller] gives.
class CanvasMotion extends Coasting {
  CanvasMotion(CanvasController Function() controller, super.vsync)
    : super(
        pan: (delta) {
          final page = controller();
          final before = page.viewport.origin;
          page.panBy(delta);
          return page.viewport.origin != before;
        },
      );
}
