/// The bar: along the side of the window chosen for it, saying what mode the
/// keys are in, which tabs are open, and what the page has in hand; and, the
/// layer open, the way to where one is in that. At rest it says little.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../command_menu.dart';
import '../commands/app_command.dart';
import '../commands/shortcuts.dart';
import '../editor/page_status.dart';
import '../files/page_picture.dart';
import '../layer/bar_choices.dart';
import '../layer/field_cursor.dart';
import '../layer/layer.dart';
import '../layer/layer_path.dart';
import '../look/controls.dart';
import '../look/line_icon.dart';
import '../look/marks.dart';
import '../look/motion.dart' show moving;
import '../look/palette.dart';
import '../look/panel.dart';
import '../look/tones.dart';
import '../modes/editor_mode.dart';
import 'tab_titles.dart';
import 'tabs.dart';

/// The mode, the tabs, and what the page with the keys has in hand — the
/// pen, the zoom, a save under way — on a bar along a side of the window, the
/// whole length of it (ADR 68, ADR 70): the page beside it, never behind it.
///
/// At the left or the right it stands upright: nothing on it is turned, each
/// tab is its page drawn small, its name beneath.
class StatusLine extends ConsumerWidget {
  const StatusLine({super.key});

  /// How tall it is, and how wide upright.
  static const double height = Sizes.bar;
  static const double width = 88;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final side = ref.watch(barSideProvider);
    // What it lies on, the frame draws, with the shadow of the page over that.
    return Material(
      type: MaterialType.transparency,
      child: _ModeEdge(
        side: side,
        child: side.upright
            ? const SizedBox(
                width: width,
                child: Column(
                  children: <Widget>[
                    SizedBox(height: 40, child: Center(child: _Mode())),
                    Expanded(child: _Tabs(upright: true)),
                    SizedBox(height: 8),
                    PageStatus(upright: true),
                    SizedBox(height: 8),
                  ],
                ),
              )
            : const SizedBox(
                height: height,
                child: Row(
                  children: <Widget>[
                    Expanded(child: _ModeOrPath()),
                    SizedBox(width: 8),
                    PageStatus(),
                    SizedBox(width: 12),
                  ],
                ),
              ),
      ),
    );
  }
}

/// About the bar: while the page is not in normal mode, a line in the colour of
/// the mode along the edge of the window, seen without reading a word.
class _ModeEdge extends ConsumerStatefulWidget {
  const _ModeEdge({required this.side, required this.child});

  final BarSide side;
  final Widget child;

  @override
  ConsumerState<_ModeEdge> createState() => _ModeEdgeState();
}

class _ModeEdgeState extends ConsumerState<_ModeEdge> {
  static const double _thick = 3;

  /// The colour it goes in, the mode being normal again.
  Color _last = Colors.transparent;

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(editorModeProvider);
    final on = mode != EditorMode.normal;
    if (on) _last = mode.colour;
    final side = widget.side;
    final upright = side.upright;
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        widget.child,
        Positioned(
          left: side == BarSide.right ? null : 0,
          right: side == BarSide.left ? null : 0,
          top: side == BarSide.bottom ? null : 0,
          bottom: side == BarSide.top ? null : 0,
          width: upright ? _thick : null,
          height: upright ? null : _thick,
          child: IgnorePointer(
            child: AnimatedFractionallySizedBox(
              duration: moving(context, Motion.arrive),
              curve: Motion.ease,
              alignment: Alignment.topLeft,
              widthFactor: upright || on ? 1 : 0,
              heightFactor: !upright || on ? 1 : 0,
              child: ColoredBox(color: _last),
            ),
          ),
        ),
      ],
    );
  }
}

/// The mode and the tabs; or while the layer shows, the way to where one is
/// in it.
class _ModeOrPath extends ConsumerWidget {
  const _ModeOrPath();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layer = ref.watch(
      layerProvider.select((layer) => layer.showing != null),
    );
    return AnimatedSwitcher(
      duration: moving(context, Motion.leave),
      child: layer
          ? const Row(
              key: ValueKey<String>('path'),
              children: <Widget>[
                // Over the names of the panes beneath it.
                SizedBox(
                  width: 28,
                  child: Padding(
                    padding: EdgeInsets.only(left: 12),
                    child: _Mode(short: true),
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: LayerPath(),
                  ),
                ),
              ],
            )
          : const Row(
              key: ValueKey<String>('mode'),
              children: <Widget>[
                SizedBox(width: 12),
                _Mode(),
                SizedBox(width: Sizes.barGap - 4),
                Expanded(child: _Tabs()),
              ],
            ),
    );
  }
}

/// The mode: its name, bold and in its colour; or in normal mode, where one is
/// most of the time, a dot. With [short] it is a dot in any.
class _Mode extends ConsumerWidget {
  const _Mode({this.short = false});

  final bool short;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(editorModeProvider);
    return Semantics(
      label: '${mode.label} mode',
      child: ExcludeSemantics(
        child: short || mode == EditorMode.normal
            ? Align(
                alignment: Alignment.centerLeft,
                widthFactor: 1,
                child: Dot(colour: mode.colour),
              )
            : Text(
                mode.label,
                style: Lettering.label(color: mode.colour)
                    .copyWith(fontWeight: FontWeight.w700),
              ),
      ),
    );
  }
}

/// The open tabs, in the order Alt and a digit shows them: the one showing
/// on a band that glides from one to the next, with a line in the colour of
/// where one is; each shown by a click, closed by a middle-click or the cross
/// on it, and moved by dragging it along the line.
class _Tabs extends ConsumerStatefulWidget {
  const _Tabs({this.upright = false});

  final bool upright;

  /// What the band behind the tab showing is filled with: lighter than the
  /// grey the bar has.
  static final Color band = Color.lerp(Palette.side, Palette.white, 0.16)!;

  @override
  ConsumerState<_Tabs> createState() => _TabsState();
}

class _TabsState extends ConsumerState<_Tabs> {
  late final FieldCursor _band = FieldCursor(
    at: '${ref.read(tabsProvider).current.id}',
  );

  @override
  void dispose() {
    _band.dispose();
    super.dispose();
  }

  static void _fill(Canvas canvas, RRect band, Color here) =>
      canvas.drawRRect(band, Paint()..color = _Tabs.band);

  /// The line under the tab showing, in from both its ends.
  void _line(Canvas canvas, RRect band, Color here) {
    const thick = 2.5;
    final inset = widget.upright ? 20.0 : 10.0;
    canvas.drawRRect(
      RRect.fromLTRBR(
        band.left + inset,
        band.bottom - thick,
        band.right - inset,
        band.bottom,
        const Radius.circular(thick / 2),
      ),
      Paint()..color = here,
    );
  }

  @override
  Widget build(BuildContext context) {
    final upright = widget.upright;
    final state = ref.watch(tabsProvider);
    final showing = '${state.current.id}';
    if (_band.putOn != showing) {
      // Once the tabs are where they are now.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _band.put(showing);
      });
    }
    Widget lit(Widget tabs) => CursorField(
      cursor: _band,
      child: BandGround(fill: _fill, edge: _line, child: tabs),
    );
    final tabs = <Widget>[
      for (var i = 0; i < state.tabs.length; i++)
        _Tab(
          key: ValueKey<int>(state.tabs[i].id),
          index: i,
          tab: state.tabs[i],
          showing: i == state.active,
          beside: i == state.beside,
          upright: upright,
        ),
    ];
    if (!upright) return lit(_FairRow(children: tabs));
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: lit(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tabs),
      ),
    );
  }
}

/// Lays the tabs along the line as wide as their names, until there are
/// more than fit: then the widest are narrowed, alike, just enough that all
/// of them do, and only their names are cut short.
class _FairRow extends MultiChildRenderObjectWidget {
  const _FairRow({required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFairRow();
}

class _FairRowData extends ContainerBoxParentData<RenderBox> {}

class _RenderFairRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FairRowData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FairRowData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FairRowData) child.parentData = _FairRowData();
  }

  Iterable<RenderBox> get _children sync* {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      yield child;
    }
  }

  /// The widest each tab is laid out, for room [room] wide: as wide as each
  /// would be, or, where they are wider together, the width at which the
  /// tabs no wider than it and the rest at it fill the room.
  static double _cap(Iterable<double> widths, double room) {
    final sorted = widths.toList()..sort();
    var left = room;
    for (var i = 0; i < sorted.length; i++) {
      final share = left / (sorted.length - i);
      if (sorted[i] > share) return share;
      left -= sorted[i];
    }
    return double.infinity;
  }

  /// Each tab's width for [constraints].
  List<double> _widths(BoxConstraints constraints) {
    final natural = <double>[
      for (final child in _children)
        child.getMaxIntrinsicWidth(double.infinity),
    ];
    final cap = _cap(natural, constraints.maxWidth);
    return <double>[for (final width in natural) math.min(width, cap)];
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => _children.fold(
    0,
    (sum, child) => sum + child.getMaxIntrinsicWidth(height),
  );

  @override
  double computeMinIntrinsicHeight(double width) => _children.fold(
    0,
    (most, child) => math.max(most, child.getMinIntrinsicHeight(width)),
  );

  @override
  double computeMaxIntrinsicHeight(double width) => _children.fold(
    0,
    (most, child) => math.max(most, child.getMaxIntrinsicHeight(width)),
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final widths = _widths(constraints);
    var height = 0.0;
    var i = 0;
    for (final child in _children) {
      height = math.max(
        height,
        child.getDryLayout(_along(widths[i++], constraints)).height,
      );
    }
    return constraints.constrain(
      Size(widths.fold(0, (sum, width) => sum + width), height),
    );
  }

  static BoxConstraints _along(double width, BoxConstraints constraints) =>
      BoxConstraints(maxWidth: width, maxHeight: constraints.maxHeight);

  @override
  void performLayout() {
    final widths = _widths(constraints);
    var height = 0.0;
    var i = 0;
    for (final child in _children) {
      child.layout(_along(widths[i++], constraints), parentUsesSize: true);
      height = math.max(height, child.size.height);
    }
    size = constraints.constrain(
      Size(_children.fold(0, (sum, child) => sum + child.size.width), height),
    );
    var x = 0.0;
    for (final child in _children) {
      (child.parentData! as _FairRowData).offset = Offset(
        x,
        (size.height - child.size.height) / 2,
      );
      x += child.size.width;
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

class _Tab extends ConsumerStatefulWidget {
  const _Tab({
    required this.index,
    required this.tab,
    required this.showing,
    required this.beside,
    required this.upright,
    super.key,
  });

  /// Whether it is its page drawn small, on a bar that stands upright.
  final bool upright;

  final int index;
  final NoteTab tab;
  final bool showing;

  /// Whether it shows beside the one showing, the window split.
  final bool beside;

  @override
  ConsumerState<_Tab> createState() => _TabState();
}

class _TabState extends ConsumerState<_Tab> {
  bool _hovering = false;

  TabsController get _tabs => ref.read(tabsProvider.notifier);

  void _showMenu() {
    final count = ref.read(tabsProvider).tabs.length;
    final bindings = ref.read(shortcutsProvider);
    String? keys(AppCommand command) => bindings.of(command).firstOrNull?.label;
    unawaited(
      showCommandMenu(context, <List<MenuCommand>>[
        <MenuCommand>[
          MenuCommand('New tab', _tabs.open, shortcut: keys(AppCommand.newTab)),
          MenuCommand(
            'Reopen closed tab',
            _tabs.canReopen ? _tabs.reopen : null,
            shortcut: keys(AppCommand.reopenTab),
          ),
        ],
        <MenuCommand>[
          MenuCommand(
            'Close tab',
            () => _tabs.close(widget.index),
            shortcut: keys(AppCommand.closeTab),
          ),
          MenuCommand(
            'Close other tabs',
            count > 1 ? () => _tabs.closeOthers(widget.index) : null,
          ),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final showing = widget.showing;
    final ground = showing ? _Tabs.band : tones.hover;
    final title = _TabTitle(
      tab: widget.tab,
      showing: showing,
      beside: widget.beside,
    );
    final closeTooltip = ref
        .watch(shortcutsProvider)
        .tooltip(AppCommand.closeTab);

    final body = widget.upright
        ? _upright(context, closeTooltip)
        : MouseRegion(
            onEnter: (_) => setState(() => _hovering = true),
            onExit: (_) => setState(() => _hovering = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _tabs.activate(widget.index),
              onTertiaryTapUp: (_) => _tabs.close(widget.index),
              onSecondaryTap: _showMenu,
              child: Container(
                height: StatusLine.height,
                alignment: Alignment.center,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: <Widget>[
                    _spot(
                      AnimatedContainer(
                        duration: moving(context, Motion.arrive),
                        height: TabWords.height,
                        constraints: const BoxConstraints(minWidth: 40),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: _overIt(tones),
                          borderRadius: Corners.row,
                        ),
                        child: Center(widthFactor: 1, child: title),
                      ),
                    ),
                    // Over the end of the name, and only under the pointer: the
                    // name stands in the middle of its tab.
                    if (_hovering)
                      Positioned(
                        right: 0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: Corners.tab,
                            gradient: LinearGradient(
                              colors: <Color>[
                                ground.withValues(alpha: 0),
                                ground,
                                ground,
                              ],
                              stops: const <double>[0, 0.35, 1],
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 10),
                            child: MarkButton(
                              MarkShape.close,
                              tooltip: closeTooltip,
                              size: TabWords.height,
                              markSize: 9,
                              onPressed: () => _tabs.close(widget.index),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );

    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => details.data != widget.index,
      onAcceptWithDetails: (details) => _tabs.move(details.data, widget.index),
      builder: (context, candidates, _) => Stack(
        alignment: Alignment.centerLeft,
        children: <Widget>[
          Draggable<int>(
            data: widget.index,
            axis: widget.upright ? Axis.vertical : Axis.horizontal,
            affinity: widget.upright ? Axis.vertical : Axis.horizontal,
            feedback: Panel(
              child: SizedBox(
                width: widget.upright ? StatusLine.width - 12 : 180,
                height: StatusLine.height,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: title,
                ),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.4, child: body),
            child: body,
          ),
          // Where a tab dragged here will go.
          if (candidates.isNotEmpty)
            widget.upright
                ? Positioned(
                    top: 0,
                    left: 8,
                    right: 8,
                    child: Container(height: 2, color: tones.emphasis),
                  )
                : Container(width: 2, height: 16, color: tones.emphasis),
        ],
      ),
    );
  }

  /// How tall the page is drawn on a bar that stands upright.
  static const double _pictured = 42;

  Widget _upright(BuildContext context, String closeTooltip) {
    final tones = context.tones;
    final showing = widget.showing;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tabs.activate(widget.index),
        onTertiaryTapUp: (_) => _tabs.close(widget.index),
        onSecondaryTap: _showMenu,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: _spot(
            AnimatedContainer(
              duration: moving(context, Motion.arrive),
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
              decoration: BoxDecoration(
                color: _overIt(tones),
                borderRadius: Corners.row,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(
                    height: _pictured,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        Opacity(
                          // Paper is bright: those not showing are held back.
                          opacity: showing || widget.beside ? 1 : 0.72,
                          child: _picture(),
                        ),
                        if (_hovering)
                          Positioned(
                            top: 2,
                            right: 2,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: _Tabs.band,
                                borderRadius: Corners.tab,
                              ),
                              child: MarkButton(
                                MarkShape.close,
                                tooltip: closeTooltip,
                                size: 20,
                                markSize: 8,
                                onPressed: () => _tabs.close(widget.index),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  _TabTitle(
                    tab: widget.tab,
                    showing: showing,
                    beside: widget.beside,
                    upright: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Where the band goes when this is the tab showing.
  Widget _spot(Widget child) => CursorSpot(
    id: '${widget.tab.id}',
    onEnter: () {},
    builder: (_, {required here}) => child,
  );

  /// Behind it with the pointer over it, unless the band is there already.
  Color _overIt(Tones tones) =>
      tones.hover.withValues(alpha: _hovering && !widget.showing ? 1 : 0);

  /// What the tab shows, drawn small: its page, or what it has in place of
  /// one.
  Widget _picture() {
    final tab = widget.tab;
    if (!tab.chat && !tab.library) return PagePicture(tab.pageId);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Palette.float,
        border: Border.all(color: Palette.line),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Center(
        child: LineIconView(tab.chat ? LineIcon.chat : LineIcon.pages),
      ),
    );
  }
}

/// A tab's name: its page's title, or where it is while it has
/// no page.
class _TabTitle extends ConsumerWidget {
  const _TabTitle({
    required this.tab,
    required this.showing,
    this.beside = false,
    this.upright = false,
  });

  /// Whether it stands beneath its page, over two lines if it is long.
  final bool upright;

  final NoteTab tab;
  final bool showing;

  /// Whether it shows beside the one showing, the window split.
  final bool beside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = ref.watch(tabTitleProvider(tab));

    // The one showing, and the one beside it, in the text's colour.
    final colour = showing || beside ? Palette.text : Palette.quiet;
    final style = TextStyle(
      fontSize: Lettering.small,
      height: Lettering.smallHeight,
      color: colour,
    );
    Text line(String words, [TextAlign? align]) => Text(
      words,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: align,
      style: style,
    );
    if (!upright) return line(title);
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final words in _twoLines(
            context,
            title,
            style,
            constraints.maxWidth,
          ))
            line(words, TextAlign.center),
        ],
      ),
    );
  }

  /// [title] over two lines [width] wide, parted between words: a word too
  /// long for a line is cut short at the end of it, never taken apart.
  static List<String> _twoLines(
    BuildContext context,
    String title,
    TextStyle style,
    double width,
  ) {
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    final whole = DefaultTextStyle.of(context).style.merge(style);
    bool fits(String words) {
      painter
        ..text = TextSpan(text: words, style: whole)
        ..layout();
      return painter.width <= width;
    }

    final words = title.split(' ');
    var first = 1;
    while (first < words.length && fits(words.take(first + 1).join(' '))) {
      first++;
    }
    painter.dispose();
    return <String>[
      words.take(first).join(' '),
      if (first < words.length) words.skip(first).join(' '),
    ];
  }
}
