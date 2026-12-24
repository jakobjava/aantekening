part of 'infinite_canvas.dart';

/// Moving the view: resizing and turning the selection, pinching, and
/// scrolling with a wheel or a touchpad.
extension _Gestures on _InfiniteCanvasState {
  void _updateTransform(Offset pointer) {
    final gesture = _transform;
    if (gesture == null) return;
    // A handle is dragged no further than the page's top and left edges.
    final page = gesture.handle == SelectionHandle.rotate
        ? pointer
        : Offset(math.max(0, pointer.dx), math.max(0, pointer.dy));
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final List<NoteElement> updated;

    if (gesture.handle == SelectionHandle.rotate) {
      final center = gesture.frame.center;
      var angle =
          math.atan2(page.dy - center.dy, page.dx - center.dx) -
          gesture.startAngle;
      final single = gesture.originals.length == 1
          ? gesture.originals.single
          : null;
      if (single != null && single is! InkElement) {
        // A lone object snaps by where it ends up: upright, sideways,
        // diagonal.
        final start = single.frame.rotation;
        angle =
            ElementTransforms.snapRotation(start + angle, fine: shift) - start;
      } else {
        angle = ElementTransforms.snapRotation(angle, fine: shift);
      }
      updated = <NoteElement>[
        for (final element in gesture.originals)
          ElementTransforms.rotate(element, angle, center),
      ];
    } else if (gesture.originals.length == 1) {
      final original = gesture.originals.single;
      // A text box's height follows its text, which reflows as the box is
      // resized; the height it has now is kept rather than the one it
      // started with.
      final height =
          SelectionHandles.behaviorOf(original) == ResizeBehavior.horizontal
          ? _controller.elementById(original.id)?.frame.height
          : null;
      updated = <NoteElement>[
        ElementTransforms.resize(
          original,
          gesture.handle,
          page - gesture.pressPage,
          height: height,
        ),
      ];
    } else {
      // A group scales about its opposite corner, by how far the handle has
      // been dragged along the diagonal; by a side, it stretches in that
      // direction alone, about the opposite side.
      final anchor = gesture.frame.oppositeOf(gesture.handle);
      final start = gesture.frame.anchorOf(gesture.handle) - anchor;
      final now = start + (page - gesture.pressPage);
      final handle = gesture.handle;
      if (handle.isSide) {
        final horizontal =
            handle == SelectionHandle.left || handle == SelectionHandle.right;
        final extent = horizontal ? start.dx : start.dy;
        if (extent == 0) return;
        final factor = math.max(0.05, (horizontal ? now.dx : now.dy) / extent);
        updated = <NoteElement>[
          for (final element in gesture.originals)
            ElementTransforms.stretch(
              element,
              horizontal ? factor : 1,
              horizontal ? 1 : factor,
              anchor,
            ),
        ];
      } else {
        final lengthSquared = start.distanceSquared;
        if (lengthSquared == 0) return;
        final factor = math.max(
          0.05,
          (now.dx * start.dx + now.dy * start.dy) / lengthSquared,
        );
        updated = <NoteElement>[
          for (final element in gesture.originals)
            ElementTransforms.scale(element, factor, anchor),
        ];
      }
    }
    _inOneStep(
      (record) => _controller.replaceElements(updated, recordUndo: record),
    );
  }

  void _beginPinch() {
    // A second finger means the user wants to navigate, so whatever the first
    // finger started is abandoned rather than finished.
    if (_action == _PointerAction.draw) _controller.cancelStroke();
    _longPress?.cancel();
    _action = _PointerAction.pinch;
    _activePointer = null;
    _marquee.value = null;
    _marqueeAnchor = null;
    _lasso.value = null;
    _transform = null;
    _syncZooming();
  }

  void _updatePinch(int pointer, Offset position) {
    if (_touches.length < 2) {
      _touches[pointer] = position;
      return;
    }
    final before = _touches.values.take(2).toList();
    _touches[pointer] = position;
    final after = _touches.values.take(2).toList();

    final beforeCenter = (before[0] + before[1]) / 2;
    final afterCenter = (after[0] + after[1]) / 2;
    final beforeSpan = (before[0] - before[1]).distance;
    final afterSpan = (after[0] - after[1]).distance;

    _controller.panBy(afterCenter - beforeCenter);
    if (beforeSpan > 0 && afterSpan > 0) {
      var factor = afterSpan / beforeSpan;
      if (widget.reading?.minZoom case final least?) {
        factor = math.max(
          factor,
          math.min(1, least / _controller.viewport.zoom),
        );
      }
      _controller.zoomBy(factor, afterCenter);
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    _motion.stop();
    switch (event) {
      // Turned over something on the page that scrolls, or over what lies
      // over it, the wheel is that one's, which asks for it first.
      case PointerScrollEvent():
        GestureBinding.instance.pointerSignalResolver.register(
          event,
          (_) => _onScroll(event),
        );
      case PointerScaleEvent():
        _controller.zoomBy(event.scale, event.localPosition);
      case _:
        break;
    }
  }

  /// The wheel turned, or two fingers moved on a touchpad, over the page.
  void _onScroll(PointerScrollEvent event) {
    if (_isZoomModifierPressed) {
      // At once, the page scaled as it is laid out: laid out again at every
      // notch, it could not keep up with a wheel turned quickly.
      _wheelZooming?.cancel();
      _wheelZooming = Timer(_InfiniteCanvasState._wheelRest, () {
        _wheelZooming = null;
        _syncZooming();
      });
      _syncZooming();
      _controller.zoomBy(
        TrackpadGesture.scrollZoom(event.scrollDelta.dy),
        event.localPosition,
      );
      return;
    }
    _controller.panBy(
      -(HardwareKeyboard.instance.isShiftPressed
          ? Offset(event.scrollDelta.dy, 0)
          : event.scrollDelta),
    );
  }

  /// Fingers put down on the touchpad, before they move: they catch the
  /// page as a scroll's start would, and lifted again without moving leave
  /// it where they caught it.
  void _onTouchpadFingers() {
    switch (widget.touchpadFingers!.value) {
      case TouchpadFingers.resting:
        _caught = _motion.velocity;
        _motion.stop();
      case TouchpadFingers.lifted:
        _caught = Offset.zero;
      case TouchpadFingers.moving:
        break;
    }
  }

  void _onPanZoomStart(PointerPanZoomStartEvent event) {
    // Caught by fingers resting first, it was caught going as fast as it
    // went then.
    if (_motion.isMoving) _caught = _motion.velocity;
    _motion.stop();
    final current = _trackpad;
    // A start while a gesture is under way is the other stream beginning —
    // on Linux a pinch starting before the scroll has reported its end. The
    // scroll carries on counting from its own total, so that is kept.
    _trackpad = TrackpadGesture(lastPan: current?.lastPan ?? Offset.zero);
  }

  /// A trackpad gesture: two-finger scrolling and pinching.
  void _onPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    if (!mounted) return;
    _motion.stop();
    final gesture = _trackpad;
    if (gesture == null) {
      // An update without a start: one stream ended the gesture while the
      // other is still going. Carry on from here rather than drop it.
      _trackpad = TrackpadGesture(lastPan: event.pan, lastScale: event.scale);
      return;
    }

    // The running pan is followed in window coordinates. Flutter's localPan
    // converts it as though it were a point, subtracting where the canvas
    // sits in the window: measured from the zero a gesture starts at, the
    // page jumped by the width of the sidebars and the height of the status
    // line at the start of every scroll.
    // The page follows the fingers exactly, and coasts on as they lift.
    final pan = PointerEvent.transformDeltaViaPositions(
      transform: event.transform,
      untransformedEndPosition: event.position,
      untransformedDelta: gesture.panStep(event.pan, widget.trackpadPanScale),
    );
    // An event whose own scale moves is zooming: its pan is what zooming
    // about the fingers moved, as Windows reports a pinch, and the page is
    // zoomed about the pointer instead. Scrolls report a scale of exactly 1.
    final zooming = event.scale != 1 && event.scale != gesture.lastScale;
    final scale = gesture.scaleStep(event.scale, event.pan);
    // The pointer stays where it is while fingers move on a trackpad, so it
    // is what a pinch zooms about, as everywhere else on the desktop.
    final focus = _mousePosition ?? event.localPosition;

    if (_isZoomModifierPressed) {
      // Ctrl with a two-finger swipe zooms, as Ctrl with the wheel does.
      if (pan.dy == 0) return;
      gesture.zoomed = true;
      _syncZooming();
      _controller.zoomBy(TrackpadGesture.scrollZoom(-pan.dy), focus);
      return;
    }
    if (scale != 1) {
      gesture.zoomed = true;
      _syncZooming();
      _controller.zoomBy(scale, focus);
    }
    if (pan != Offset.zero && !zooming) {
      _controller.panBy(pan);
      gesture.record(event.timeStamp, pan);
    }
  }

  void _onPanZoomEnd(PointerPanZoomEndEvent event) {
    if (!mounted) return;
    final gesture = _trackpad;
    _trackpad = null;
    _syncZooming();
    final flick = gesture == null
        ? Offset.zero
        : gesture.flick(event.timeStamp);
    final caught = _caught;
    _caught = Offset.zero;
    // Flicked again the way it was coasting, it goes faster still. Only a
    // flick: fingers put down to stop it barely move, and lifted again
    // leave it where they caught it, whichever way they moved.
    final again =
        flick.distance >= TrackpadGesture.flickAgain &&
        flick.dx * caught.dx + flick.dy * caught.dy > 0;
    _motion.fling(again ? flick + caught : flick);
  }

  bool get _isZoomModifierPressed =>
      HardwareKeyboard.instance.isControlPressed ||
      HardwareKeyboard.instance.isMetaPressed;
}
