/// The bar: one line along the top of the window, saying what mode the keys
/// are in, which tabs are open, and what the page has in hand.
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
import '../look/controls.dart';
import '../look/marks.dart';
import '../look/motion.dart' show moving;
import '../look/palette.dart';
import '../look/panel.dart';
import '../look/tones.dart';
import '../modes/editor_mode.dart';
import 'tab_titles.dart';
import 'tabs.dart';

/// The mode, the tabs, and what the page with the keys has in hand — the
/// pen, the zoom, a save under way — on a bar along the top of the window,
/// the whole width of it (ADR 68): the page beneath it, never behind it.
class StatusLine extends StatelessWidget {
  const StatusLine({super.key});

  /// How tall it is.
  static const double height = Sizes.bar;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.tones.pane,
      child: const Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: height,
          child: Row(
            children: <Widget>[
              SizedBox(width: 12),
              _Mode(),
              SizedBox(width: Sizes.barGap - 4),
              Expanded(child: _Tabs()),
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

/// The mode: its name, bold and in its colour.
class _Mode extends ConsumerWidget {
  const _Mode();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(editorModeProvider);
    return Semantics(
      label: '${mode.label} mode',
      child: ExcludeSemantics(
        child: Text(
          mode.label,
          style: Lettering.label(color: mode.colour)
              .copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// The open tabs, in the order Alt and a digit shows them: the one showing
/// on a band, each shown by a click, closed by a middle-click or the cross on
/// it, and moved by dragging it along the line.
class _Tabs extends ConsumerWidget {
  const _Tabs();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(tabsProvider);
    return _FairRow(
      children: <Widget>[
        for (var i = 0; i < state.tabs.length; i++)
          _Tab(
            key: ValueKey<int>(state.tabs[i].id),
            index: i,
            tab: state.tabs[i],
            showing: i == state.active,
            beside: i == state.beside,
          ),
      ],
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
    super.key,
  });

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
    final ground = showing ? tones.selection : tones.hover;
    final title = _TabTitle(
      tab: widget.tab,
      showing: showing,
      beside: widget.beside,
    );
    final closeTooltip = ref
        .watch(shortcutsProvider)
        .tooltip(AppCommand.closeTab);

    final body = MouseRegion(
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
              AnimatedContainer(
                duration: moving(context, Motion.arrive),
                height: TabWords.height,
                constraints: const BoxConstraints(minWidth: 40),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: showing
                      ? tones.selection
                      : _hovering
                      ? tones.hover
                      : tones.hover.withValues(alpha: 0),
                  borderRadius: Corners.tab,
                ),
                child: Center(widthFactor: 1, child: title),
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
            axis: Axis.horizontal,
            affinity: Axis.horizontal,
            feedback: Panel(
              child: SizedBox(
                width: 180,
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
            Container(width: 2, height: 16, color: tones.emphasis),
        ],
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
  });

  final NoteTab tab;
  final bool showing;

  /// Whether it shows beside the one showing, the window split.
  final bool beside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = ref.watch(tabTitleProvider(tab));

    // The one showing, and the one beside it, in the text's colour.
    final colour = showing || beside ? Palette.text : Palette.quiet;
    return Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: Lettering.small,
        height: Lettering.smallHeight,
        color: colour,
      ),
    );
  }
}
