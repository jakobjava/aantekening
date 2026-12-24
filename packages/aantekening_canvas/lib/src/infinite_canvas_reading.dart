part of 'infinite_canvas.dart';

/// A page only read ([CanvasReading]): one finger scrolls it from anywhere,
/// and taps are the host's.
extension _Reading on _InfiniteCanvasState {
  /// How much further a scroll goes one way than the other to keep to it:
  /// a finger meaning to go down a page never goes quite straight.
  static const double _aslant = 2;

  void _startReading(
    PointerDownEvent event,
    Offset page, {
    required bool caught,
  }) {
    _railed = null;
    _longPress?.cancel();
    _longPress = null;
    // The mouse's other buttons do nothing on it, but the middle one
    // scrolls as the first does.
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons & (kPrimaryMouseButton | kMiddleMouseButton) == 0) {
      _action = _PointerAction.none;
      return;
    }
    // A flick is as fast whatever it is made with.
    _touchVelocity ??= VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.localPosition);
    if (caught) {
      _readTap = null;
      _action = _PointerAction.pan;
      return;
    }
    if (widget.reading?.onLongPress case final held?) {
      _longPress = Timer(kLongPressTimeout, () {
        if (!mounted || _action != _PointerAction.read || _dragged) return;
        _longPress = null;
        _readTap = null;
        // The rest of the press does nothing more.
        _action = _PointerAction.none;
        unawaited(HapticFeedback.selectionClick());
        held(page);
      });
    }
  }

  /// The press moved [delta] on, the first past the slop catching up.
  void _readOn(PointerMoveEvent event, Offset delta) {
    if (!_dragged) return;
    _longPress?.cancel();
    _longPress = null;
    _readTap = null;
    if (_railed == null) {
      final way = event.localPosition - _pressPosition;
      _railed = way.dy.abs() >= way.dx.abs() * _aslant
          ? const Offset(0, 1)
          : way.dx.abs() >= way.dy.abs() * _aslant
          ? const Offset(1, 0)
          : const Offset(1, 1);
    }
    _controller.stretchBy(_onRails(delta));
  }

  Offset _onRails(Offset way) {
    final rails = _railed;
    return rails == null ? way : way.scale(rails.dx, rails.dy);
  }

  void _readLetGo(PointerEvent event, Offset page) {
    final reading = widget.reading;
    if (event is! PointerUpEvent || reading == null) return;
    if (_dragged) {
      final velocity = _touchVelocity?.getVelocity().pixelsPerSecond;
      if (velocity != null) _motion.fling(_onRails(velocity));
      return;
    }
    final tapped = _readTap;
    if (tapped != null &&
        event.timeStamp - tapped.at <= kDoubleTapTimeout &&
        (event.localPosition - tapped.position).distance <= kDoubleTapSlop) {
      _readTap = null;
      reading.onDoubleTap?.call(page);
      return;
    }
    _readTap = (at: event.timeStamp, position: event.localPosition);
    reading.onTap?.call(page, event.position);
  }
}
