/// A board as the layer shows it: its panes side by side, in each the rows of
/// samples and the sliders of what is set there.
library;

import 'package:flutter/material.dart';

import '../look/band.dart';
import '../look/buttons.dart';
import '../look/choices.dart' show LevelPainter;
import '../look/cursor_list.dart';
import '../look/here.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import 'board.dart';
import 'field_cursor.dart';
import 'key_tips.dart';
import 'layer_pane.dart';

/// What [place] shows.
class BoardView extends StatelessWidget {
  const BoardView(this.place, {super.key});

  final BoardPlace place;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: place.changes,
    builder: (context, _) {
      final board = place.board();
      return CursorField(
        cursor: place.cursor,
        child: PaneRows(
          panes: <({Widget pane, double share, double least})>[
            for (final pane in board.panes)
              (
                pane: SpotPane(
                  title: pane.title,
                  aside: pane.aside,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (pane.sight case final sight?)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(3, 3, 3, 5),
                          child: ExcludeSemantics(child: sight),
                        ),
                      for (final row in pane.rows)
                        BoardLine(place, row, alone: pane.title.isEmpty),
                    ],
                  ),
                ),
                share: pane.share,
                least: pane.least,
              ),
          ],
        ),
      );
    },
  );
}

/// One row of a board: what it sets, and its samples or its slider.
class BoardLine extends StatelessWidget {
  const BoardLine(this.place, this.row, {this.alone = false, super.key});

  final BoardPlace place;
  final BoardRow row;

  /// Whether it is in a pane to itself: its name and keys are then as wide as
  /// they are, there being nothing above or beneath to stand in line with.
  final bool alone;

  /// How wide what is set is written, and how a slider stands.
  static const double _named = 70;
  static const double _said = 48;

  /// How wide its keys are, while keys are named.
  static const double _keys = 50;

  @override
  Widget build(BuildContext context) {
    final tips = TipsShown.of(context);
    final row = this.row;
    final written = row.written ?? row.key ?? '';
    final named = row.named && row.name.isNotEmpty;
    double scaled(double extent) => CursorList.scaled(context, extent);
    return CursorSpot(
      id: row.id,
      enabled: row.enabled,
      onEnter: () {},
      builder: (context, {required here}) => Semantics(
        container: true,
        explicitChildNodes: true,
        label: row.name.isEmpty ? null : row.name,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: row.enabled ? () => place.goTo(row) : null,
          child: OnCursorBand(
            there: here,
            child: IgnorePointer(
              ignoring: !row.enabled,
              child: Opacity(
                opacity: row.enabled ? 1 : 0.38,
                child: Container(
                  constraints: BoxConstraints(minHeight: scaled(38)),
                  padding: EdgeInsets.fromLTRB(
                    named ? 9 : 3,
                    3,
                    named ? 7 : 3,
                    3,
                  ),
                  child: Row(
                    children: <Widget>[
                      if (tips && row.name.isNotEmpty)
                        SizedBox(
                          width: alone ? null : _keys,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 3,
                            children: <Widget>[
                              for (final key in written.split(' '))
                                if (key.isNotEmpty)
                                  KeyCap(key, enabled: row.enabled),
                            ],
                          ),
                        ),
                      if (tips && alone && row.name.isNotEmpty)
                        const SizedBox(width: 6),
                      if (named)
                        SizedBox(
                          width: alone ? null : scaled(_named),
                          child: ExcludeSemantics(
                            child: Text(
                              row.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      if (named && alone) const SizedBox(width: 12),
                      Expanded(
                        child: switch (row) {
                          SampleRow() => _Samples(place, row),
                          SlideRow() => _Slide(place, row),
                        },
                      ),
                      if (row is SlideRow)
                        SizedBox(
                          width: scaled(_said),
                          child: ExcludeSemantics(
                            child: Text(
                              row.said(row.value),
                              maxLines: 1,
                              softWrap: false,
                              textAlign: TextAlign.end,
                              style: context.aside,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The samples of [row], as many beside each other as there is room for.
class _Samples extends StatelessWidget {
  const _Samples(this.place, this.row);

  final BoardPlace place;
  final SampleRow row;

  @override
  Widget build(BuildContext context) {
    Widget seen(Sample sample) => BoardSample(
      sample,
      small: row.small,
      even: row.even,
      onTap: () => place.choose(row, sample),
    );
    if (row.even) {
      return Row(
        children: <Widget>[
          for (final sample in row.samples) Expanded(child: seen(sample)),
        ],
      );
    }
    return Wrap(
      spacing: row.small ? 0 : 3,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        for (final sample in row.samples)
          Padding(
            padding: EdgeInsets.only(left: sample.parted ? 7 : 0),
            child: seen(sample),
          ),
      ],
    );
  }
}

/// One sample, which a click chooses: on a ground of its own if it is what is
/// chosen, or a colour with a ring round it.
class BoardSample extends StatefulWidget {
  const BoardSample(
    this.sample, {
    required this.onTap,
    this.small = false,
    this.even = false,
    super.key,
  });

  final Sample sample;
  final VoidCallback onTap;
  final bool small;
  final bool even;

  @override
  State<BoardSample> createState() => _BoardSampleState();
}

class _BoardSampleState extends State<BoardSample> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final sample = widget.sample;
    final small = widget.small;
    final checked = sample.checked;
    final key = TipsShown.of(context) ? sample.key : null;
    final keyStyle = Lettering.label(
      color: sample.enabled ? Palette.blueWords : Palette.dim,
    ).copyWith(height: 1);
    final height = CursorList.scaled(context, small ? 28 : 30);
    final colour = !sample.enabled
        ? Palette.dim
        : checked || _over || OnCursorBand.of(context)
        ? Palette.text
        : Palette.quiet;
    Widget body;
    if (small) {
      body = AnimatedScale(
        scale: _over && !checked ? 1.12 : 1,
        duration: moving(context, const Duration(milliseconds: 120)),
        curve: Motion.ease,
        child: Container(
          width: height - 1,
          height: height,
          alignment: Alignment.center,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              border: Border.all(
                width: 2,
                color: checked ? Palette.text : Colors.transparent,
              ),
              borderRadius: Corners.sheet,
            ),
            child: sample.look,
          ),
        ),
      );
      // Its key beneath it, where it hides none of it.
      if (key != null) {
        body = Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            body,
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(key, style: keyStyle),
            ),
          ],
        );
      }
    } else {
      body = Container(
        height: height,
        constraints: const BoxConstraints(minWidth: 34),
        padding: EdgeInsets.symmetric(horizontal: widget.even ? 3 : 8),
        decoration: BoxDecoration(
          color: checked
              ? Palette.picked
              : _over && sample.enabled
              ? Palette.raised
              : null,
          border: Border.all(
            color: checked ? Palette.quiet : Colors.transparent,
          ),
          borderRadius: Corners.tab,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (key != null) ...<Widget>[
              Text(key, style: keyStyle),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: DefaultTextStyle.merge(
                style: TextStyle(color: colour),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                child: IconTheme.merge(
                  data: IconThemeData(color: colour),
                  child: sample.look,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Semantics(
      button: true,
      selected: checked,
      enabled: sample.enabled,
      label: sample.label,
      excludeSemantics: true,
      onTap: sample.enabled ? widget.onTap : null,
      child: withTooltip(
        sample.label,
        MouseRegion(
          cursor: sample.enabled ? SystemMouseCursors.click : MouseCursor.defer,
          onEnter: (_) => setState(() => _over = true),
          onExit: (_) => setState(() => _over = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: sample.enabled ? widget.onTap : null,
            child: body,
          ),
        ),
      ),
    );
  }
}

/// The slider of [row], set where it is pressed and along with the pointer; its
/// knob goes to where a key sets it.
class _Slide extends StatefulWidget {
  const _Slide(this.place, this.row);

  final BoardPlace place;
  final SlideRow row;

  @override
  State<_Slide> createState() => _SlideState();
}

class _SlideState extends State<_Slide> {
  bool _held = false;

  void _hold(bool held) {
    if (held == _held) return;
    setState(() => _held = held);
    widget.row.onHeld?.call(held);
  }

  void _setAt(Offset local) {
    _hold(true);
    widget.place.slide(widget.row, local.dx / context.size!.width);
  }

  @override
  void dispose() {
    if (_held) widget.row.onHeld?.call(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final here = OnCursorBand.of(context);
    return Semantics(
      slider: true,
      label: row.name,
      value: row.said(row.value),
      increasedValue: row.said(row.beside(1)),
      decreasedValue: row.said(row.beside(-1)),
      onIncrease: () => row.onStep(1),
      onDecrease: () => row.onStep(-1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragDown: (details) => _setAt(details.localPosition),
          onHorizontalDragStart: (details) => _setAt(details.localPosition),
          onHorizontalDragUpdate: (details) => _setAt(details.localPosition),
          onHorizontalDragEnd: (_) => _hold(false),
          onHorizontalDragCancel: () => _hold(false),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: row.level),
            // Under the pointer it is where the pointer is.
            duration: _held ? Duration.zero : moving(context, Motion.glide),
            curve: Motion.ease,
            builder: (context, level, _) => CustomPaint(
              size: Size(double.infinity, CursorList.scaled(context, 30)),
              painter: LevelPainter(
                level: level,
                empty: here ? Palette.dim : Palette.edge,
                full: Color.lerp(context.here, Palette.white, here ? 0.3 : 0)!,
                knob: Palette.text,
                wedge: row.wedge,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
