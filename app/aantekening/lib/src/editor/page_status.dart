/// What the page shows of itself on the status line: the pen in hand, the
/// zoom, and a save under way.
library;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart'
    show InkLine, NoteColors;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/controls.dart';
import '../look/palette.dart';
import '../look/tones.dart';
import 'canvas_select.dart';
import 'palette.dart';

/// What the status line shows of a page: what is on it, whether it is
/// being saved, how to put it back to actual size, and how to set what it has
/// in hand.
@immutable
class PageHandle {
  const PageHandle({
    required this.canvas,
    required this.saving,
    required this.onActualSize,
    required this.pickedInk,
    required this.onInHand,
  });

  final CanvasController canvas;
  final ValueListenable<bool> saving;
  final VoidCallback onActualSize;

  /// The ink picked, as a pen that would draw it, if any is.
  final ValueGetter<PenSettings?> pickedInk;

  /// Shows what there is to set of what is in hand, or of the ink picked.
  final VoidCallback onInHand;
}

/// The page with the keys, as its editor says: what the status line shows.
class ActivePage extends Notifier<PageHandle?> {
  @override
  PageHandle? build() => null;

  // A setter would read as a field; this is an editor taking the keys.
  // ignore: use_setters_to_change_properties
  void show(PageHandle page) => state = page;

  /// [page] lets go of the keys, if it had them — and if the window is
  /// still there, which an editor letting go as it closes outlives.
  void leave(PageHandle page) {
    if (ref.mounted && identical(state, page)) state = null;
  }
}

final activePageProvider = NotifierProvider<ActivePage, PageHandle?>(
  ActivePage.new,
);

/// The page's part of the status line: the pen in hand while drawing, a
/// save under way, and the zoom while that is not the actual size, which a
/// click puts it back to.
class PageStatus extends ConsumerWidget {
  const PageStatus({this.upright = false, super.key});

  /// Whether the bar stands upright, with room for little beside each other.
  final bool upright;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(activePageProvider);
    if (page == null) return const SizedBox.shrink();
    if (upright) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _InHand(page: page, upright: true),
          _Saving(saving: page.saving),
          _Zoom(canvas: page.canvas, onActualSize: page.onActualSize),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _InHand(page: page),
        _Saving(saving: page.saving),
        _Zoom(canvas: page.canvas, onActualSize: page.onActualSize),
      ],
    );
  }
}

/// Before the next thing on the bar.
const EdgeInsets _apart = EdgeInsets.only(right: Sizes.barGap);

/// How what the page has in hand is set on the bar: read, and compared.
TextStyle _quiet(BuildContext context) => TextStyle(
  fontSize: Lettering.small,
  fontFeatures: Lettering.lining,
  color: context.tones.text,
);

/// The tool in hand, while it is one that draws, or the ink picked: its name,
/// and the colour and width of its ink. A press shows what there is to set of
/// it (ADR 78).
class _InHand extends StatelessWidget {
  const _InHand({required this.page, this.upright = false});

  final PageHandle page;

  /// Whether its ink stands beneath its name, for a bar that is narrow.
  final bool upright;

  @override
  Widget build(BuildContext context) =>
      CanvasSelect<(CanvasTool, PenSettings, PenSettings?)>(
        canvas: page.canvas,
        select: () => (
          page.canvas.tool,
          page.canvas.pen,
          page.canvas.tool.selects ? page.pickedInk() : null,
        ),
        builder: (context, value) {
          final (tool, inHand, picked) = value;
          final name = switch (tool) {
            CanvasTool.pen => 'Pen',
            CanvasTool.highlighter => 'Highlighter',
            CanvasTool.shape => 'Shapes',
            CanvasTool.eraser => 'Eraser',
            CanvasTool.select || CanvasTool.lasso when picked != null =>
              upright ? 'Picked' : 'Ink picked',
            CanvasTool.select || CanvasTool.lasso => null,
          };
          if (name == null) return const SizedBox.shrink();
          return Padding(
            padding: upright ? const EdgeInsets.only(bottom: 5) : _apart,
            child: _Pressed(
              label: '$name: its menu',
              onTap: page.onInHand,
              child: _said(context, name, tool, picked ?? inHand),
            ),
          );
        },
      );

  Widget _said(
    BuildContext context,
    String name,
    CanvasTool tool,
    PenSettings pen,
  ) {
    final inked = tool != CanvasTool.eraser;
    final width = pen.width.toStringAsFixed(pen.width % 1 == 0 ? 0 : 1);
    final line = pen.strokeLine == InkLine.solid
        ? ''
        : '  ${pen.strokeLine.label.toLowerCase()}';
    final fill = pen.shapeFill;
    if (upright) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(name, maxLines: 1, style: _quiet(context)),
          if (inked)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _Ink(color: pen.color),
                const SizedBox(width: Sizes.barNear),
                Flexible(
                  child: Text(
                    '$width pt',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _quiet(context),
                  ),
                ),
              ],
            ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (inked) ...<Widget>[
          _Ink(color: pen.color),
          const SizedBox(width: Sizes.barNear),
        ],
        Text(inked ? '$name  $width pt$line' : name, style: _quiet(context)),
        // What shapes are filled with, while they are being drawn.
        if (tool == CanvasTool.shape && fill != null) ...<Widget>[
          const SizedBox(width: 8),
          Text('filled', style: _quiet(context)),
          const SizedBox(width: Sizes.barNear),
          _Ink(color: fill | 0xFF000000),
        ],
      ],
    );
  }
}

/// Something on the bar to press: its ground is lit while it is pointed at.
class _Pressed extends StatefulWidget {
  const _Pressed({
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Pressed> createState() => _PressedState();
}

class _PressedState extends State<_Pressed> {
  bool _over = false;

  @override
  Widget build(BuildContext context) => withTooltip(
    widget.label,
    Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _over = true),
        onExit: (_) => setState(() => _over = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: Sizes.click),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: _over ? Palette.raised : null,
              borderRadius: Corners.tab,
            ),
            child: Center(widthFactor: 1, heightFactor: 1, child: widget.child),
          ),
        ),
      ),
    ),
  );
}

/// A dot of [color], as ink of it looks.
class _Ink extends StatelessWidget {
  const _Ink({required this.color});

  final int color;

  @override
  Widget build(BuildContext context) => withTooltip(
    NotePalette.nameOf(color),
    Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: color == NoteColors.inverse
            ? context.tones.text
            : Color(color | 0xFF000000),
        border: Border.all(color: context.tones.frame),
        borderRadius: Corners.mark,
      ),
    ),
  );
}

class _Saving extends StatelessWidget {
  const _Saving({required this.saving});

  final ValueListenable<bool> saving;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: saving,
    builder: (context, saving, _) => saving
        ? Padding(
            padding: _apart,
            child: Text('saving …', maxLines: 1, style: _quiet(context)),
          )
        : const SizedBox.shrink(),
  );
}

class _Zoom extends StatelessWidget {
  const _Zoom({required this.canvas, required this.onActualSize});

  final CanvasController canvas;
  final VoidCallback onActualSize;

  @override
  Widget build(BuildContext context) => CanvasSelect<int>(
    canvas: canvas,
    select: () => (canvas.viewport.zoom * 100).round(),
    builder: (context, percent) => percent == 100
        ? const SizedBox.shrink()
        : withTooltip(
            'Back to actual size',
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onActualSize,
              child: SizedBox(
                height: Sizes.click,
                child: Center(
                  widthFactor: 1,
                  child: Text('$percent %', style: _quiet(context)),
                ),
              ),
            ),
          ),
  );
}
