/// Arranging the rows of a list by dragging one above or below another, and
/// moving a page by dropping it into a section.
library;

import 'dart:async';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../look/palette.dart';
import '../look/panel.dart';
import '../look/tones.dart';
import 'library_menu.dart';

/// A row that, while [enabled], can be dragged above or below another of its
/// kind, and that others can be dropped above or below — the line where it
/// would go drawn as it is dragged over.
///
/// It is dragged with a mouse, a pen or a touchpad, any way — into another
/// column, too, as a page into a section ([DropIntoRow]); a finger drags the
/// list along, as it does any list.
class ArrangeableRow<T extends TreeNode> extends StatefulWidget {
  const ArrangeableRow({
    required this.item,
    required this.enabled,
    required this.onArrange,
    required this.child,
    this.accepts,
    super.key,
  });

  final T item;
  final bool enabled;

  /// Puts [moved] just above [item], or just below it.
  final void Function(T moved, {required bool above}) onArrange;

  /// Whether [moved] may go beside [item]: not a page among its own
  /// subpages, say. Anything but [item] itself may, if null.
  final bool Function(T moved)? accepts;
  final Widget child;

  @override
  State<ArrangeableRow<T>> createState() => _ArrangeableRowState<T>();
}

class _ArrangeableRowState<T extends TreeNode>
    extends State<ArrangeableRow<T>> {
  /// Whether what is dragged over the row would go above it, or below; null
  /// while nothing is.
  bool? _above;

  void _over(Offset global) {
    final box = context.findRenderObject()! as RenderBox;
    final above = box.globalToLocal(global).dy < box.size.height / 2;
    if (above != _above) setState(() => _above = above);
  }

  void _left() {
    if (_above != null) setState(() => _above = null);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final target = DragTarget<T>(
      onWillAcceptWithDetails: (details) =>
          details.data.id != widget.item.id &&
          (widget.accepts?.call(details.data) ?? true),
      onMove: (details) => _over(details.offset),
      onLeave: (_) => _left(),
      onAcceptWithDetails: (details) {
        final above = _above ?? true;
        _left();
        widget.onArrange(details.data, above: above);
      },
      builder: (context, candidates, _) {
        final above = _above;
        return Stack(
          // As tall as its place in the list, not as its words.
          fit: StackFit.passthrough,
          children: <Widget>[
            widget.child,
            if (candidates.isNotEmpty && above != null)
              Positioned(
                left: 0,
                right: 0,
                top: above ? 0 : null,
                bottom: above ? null : 0,
                child: const IgnorePointer(
                  child: ColoredBox(
                    color: Palette.text,
                    child: SizedBox(height: 2),
                  ),
                ),
              ),
          ],
        );
      },
    );
    return _PointerDraggable<T>(
      data: widget.item,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: _Carried(title: displayTitle(widget.item)),
      childWhenDragging: Opacity(opacity: 0.4, child: widget.child),
      child: target,
    );
  }
}

/// A [Draggable] that a mouse, a pen or a touchpad drags, any way, and a
/// finger does not.
class _PointerDraggable<T extends Object> extends Draggable<T> {
  const _PointerDraggable({
    required super.data,
    required super.child,
    required super.feedback,
    super.childWhenDragging,
    super.dragAnchorStrategy,
  });

  static const Set<PointerDeviceKind> _devices = <PointerDeviceKind>{
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.trackpad,
  };

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) =>
      ImmediateMultiDragGestureRecognizer(supportedDevices: _devices)
        ..onStart = onStart;
}

/// A row that what is dragged can be dropped into, rather than beside it: a
/// page into a section. While something it [accepts] is over it, it is
/// ringed in the accent; held there a moment, it [onLinger]s — opens, as a
/// folder of a file manager opens under what is held over it, to show where
/// else it could go.
class DropIntoRow<T extends TreeNode> extends StatefulWidget {
  const DropIntoRow({
    required this.accepts,
    required this.child,
    this.onDrop,
    this.onLinger,
    super.key,
  });

  /// Whether [dragged] may be dropped into the row.
  final bool Function(T dragged) accepts;

  /// Takes what is dropped; if null, the row only opens, at once, as it
  /// would have once [lingering].
  final ValueChanged<T>? onDrop;

  /// Opens the row, once what is dragged has been held over it a moment.
  final VoidCallback? onLinger;
  final Widget child;

  /// How long what is dragged is held over a row before it opens.
  static const Duration lingering = Duration(milliseconds: 600);

  @override
  State<DropIntoRow<T>> createState() => _DropIntoRowState<T>();
}

class _DropIntoRowState<T extends TreeNode> extends State<DropIntoRow<T>> {
  Timer? _linger;

  void _stop() {
    _linger?.cancel();
    _linger = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final emphasis = context.tones.emphasis;
    return DragTarget<T>(
      onWillAcceptWithDetails: (details) {
        if (!widget.accepts(details.data)) return false;
        _stop();
        if (widget.onLinger case final linger?) {
          _linger = Timer(DropIntoRow.lingering, () {
            _linger = null;
            if (mounted) linger();
          });
        }
        return true;
      },
      onLeave: (_) => _stop(),
      onAcceptWithDetails: (details) {
        _stop();
        if (widget.onDrop case final drop?) {
          drop(details.data);
        } else {
          widget.onLinger?.call();
        }
      },
      builder: (context, candidates, _) => candidates.isEmpty
          ? widget.child
          : DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                color: emphasis.withValues(alpha: 0.12),
                border: Border.all(color: emphasis, width: 1.5),
                borderRadius: Corners.row,
              ),
              child: widget.child,
            ),
    );
  }
}

/// What is dragged, under the pointer: the name of the row's page or
/// notebook.
class _Carried extends StatelessWidget {
  const _Carried({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Panel(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: Lettering.body, color: context.tones.text),
        ),
      ),
    ),
  );
}
