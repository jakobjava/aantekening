/// A trackpad's two-finger scrolling and pinching, read step by step as a
/// view follows it: the canvas's, and any other view moved as the page is.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';

/// A trackpad pan-and-zoom in progress.
///
/// Applied event by event, each step checked before it is used. Platforms do
/// not all report a clean stream: on Linux a two-finger scroll and a pinch are
/// separate streams on one device, each reporting its own running total, so a
/// pinch event can say the pan is zero in the middle of a scroll, and a pinch
/// that pauses and resumes restarts its scale at 1. Taking those totals at
/// face value moves the page by the difference between the streams — it jumps
/// across the screen and back. Here a step no finger movement could make is
/// treated as a new starting point instead.
class TrackpadGesture {
  TrackpadGesture({this.lastPan = Offset.zero, this.lastScale = 1})
    : pinchBase = lastScale;

  /// How far two fingers must spread or close, as a ratio, before a trackpad
  /// gesture zooms. Fingers scrolling side by side drift apart a little, and
  /// a touchpad can report the start of a scroll as a pinch; zooming on that
  /// drift made the page lurch at the start of a scroll.
  static const double pinchSlop = 1.04;

  /// The largest zoom change one trackpad event can plausibly carry.
  static const double maxScaleStep = 1.33;

  /// The largest pan, in pixels, one trackpad event can plausibly carry.
  /// Events arrive dozens of times a second, so even a fast swipe moves a few
  /// dozen pixels in one; anything beyond this is a platform's running total
  /// starting over, not movement.
  static const double maxPanStep = 240;

  /// The least speed, in pixels per second, of a flick that adds to the
  /// coasting it caught: a flick made on purpose, not fingers settling as
  /// they are put down to stop the page.
  static const double flickAgain = 600;

  /// The shortest scroll, in pixels, taken for a mouse wheel's notch, which
  /// the view glides through rather than jumping at once: a touchpad or a
  /// wheel that turns freely reports far less at a time, as smoothly as it
  /// can be followed.
  static const double notch = 20;

  /// Zoom change per logical pixel of scrolling while Ctrl is held.
  ///
  /// Applied exponentially, so a mouse-wheel notch (about 50 px on Linux and
  /// Windows) zooms by roughly ten percent, and a trackpad swipe of the same
  /// distance zooms by the same amount spread smoothly across its events.
  static const double scrollZoomRate = 0.002;

  /// How much a scroll of [scrollDelta] pixels with Ctrl held zooms by.
  static double scrollZoom(double scrollDelta) =>
      math.exp(-scrollDelta * scrollZoomRate).clamp(0.8, 1.25);

  /// The platform's running pan and scale as of the last event used.
  Offset lastPan;
  double lastScale;

  /// The scale a pinch is measured from until it clears the slop.
  double pinchBase;

  /// Whether the fingers have spread or closed far enough to be a pinch.
  bool pinching = false;

  bool zoomed = false;

  /// Recent pan steps, for the momentum when the fingers lift.
  final List<(Duration, Offset)> steps = <(Duration, Offset)>[];

  /// Notes a pan step of [pan] made at [time], for [flick].
  void record(Duration time, Offset pan) {
    steps.add((time, pan));
    while (steps.length > 12) {
      steps.removeAt(0);
    }
  }

  /// How far an event whose running pan is [total] moves the view, in window
  /// coordinates, a touchpad's pan made [panScale] times as far.
  Offset panStep(Offset total, double panScale) {
    // A pinch reports no pan at all; in the middle of a scroll that is the
    // other stream speaking, not the fingers going back to where they began.
    if (total == Offset.zero && lastPan != Offset.zero) {
      return Offset.zero;
    }
    final step = (total - lastPan) * panScale;
    lastPan = total;
    return step.distance > maxPanStep ? Offset.zero : step;
  }

  /// How much an event whose running scale is [total], and running pan
  /// [pan], zooms by, as a factor.
  double scaleStep(double total, Offset pan) {
    if (total <= 0) return 1;
    if (total == 1 && lastScale != 1) {
      // Exactly 1 after a change is not a pinch moving. With a pan it is the
      // scroll stream, which always reports 1; without, a pinch that paused
      // and resumed, restarting its count at 1.
      if (pan == Offset.zero) {
        lastScale = 1;
        pinchBase = 1;
      }
      return 1;
    }
    final step = total / lastScale;
    lastScale = total;
    if (step > maxScaleStep || step < 1 / maxScaleStep) {
      pinchBase = total;
      return 1;
    }
    if (pinching) return step;

    // Not a pinch until the fingers have clearly spread or closed; from then
    // on it zooms by what lies beyond the slop, so it starts without a jump.
    final spread = total / pinchBase;
    if (spread < pinchSlop && spread > 1 / pinchSlop) return 1;
    pinching = true;
    return spread >= pinchSlop ? spread / pinchSlop : spread * pinchSlop;
  }

  /// How fast the fingers were moving as they lifted, at [end], from a
  /// two-finger scroll, in pixels per second, for it to coast on as
  /// scrolling elsewhere on the desktop does; nothing, if they were not
  /// moving, or pinched.
  Offset flick(Duration end) {
    if (zoomed || steps.length < 3) return Offset.zero;
    final last = steps.last.$1;
    // A pause before lifting the fingers means the scroll was placed, not
    // thrown.
    if (end - last > const Duration(milliseconds: 60)) {
      return Offset.zero;
    }
    var distance = Offset.zero;
    Duration? first;
    var count = 0;
    for (final (time, delta) in steps.reversed) {
      if (last - time > const Duration(milliseconds: 100)) break;
      // The newest step's distance was covered since the one before it, so
      // the oldest step in the window only marks where the time starts.
      if (first != null) distance += delta;
      first = time;
      count++;
    }
    if (first == null || count < 3) return Offset.zero;
    // Measured over at least a few frames, so two events delivered together
    // cannot make a tiny movement look like a very fast one.
    final seconds = (last - first).inMicroseconds / 1e6;
    return seconds < 0.02 ? Offset.zero : distance / seconds;
  }
}
