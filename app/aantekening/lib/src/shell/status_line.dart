/// The status line: one thin line of the board along the top or the foot
/// of the window, as vim's is, saying what mode the keys are in, which tabs are
/// open, and what the page has in hand.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/chat.dart';
import '../command_menu.dart';
import '../commands/app_command.dart';
import '../commands/shortcuts.dart';
import '../editor/page_status.dart';
import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/marks.dart';
import '../look/panel.dart';
import '../look/tones.dart';
import '../modes/editor_mode.dart';
import '../preferences.dart';
import '../providers.dart';
import 'library_menu.dart';
import 'tabs.dart';

/// Where the status line lies.
enum StatusLinePlace {
  top('At the top'),
  bottom('At the foot');

  const StatusLinePlace(this.label);

  final String label;
}

/// Where the status line lies, as chosen in the settings.
class StatusLinePlacement extends EnumPreference<StatusLinePlace> {
  @override
  String get key => 'statusLine.place';

  @override
  List<StatusLinePlace> get values => StatusLinePlace.values;

  @override
  StatusLinePlace get initial => StatusLinePlace.top;

  void place(StatusLinePlace place) => save(place);
}

final statusLinePlaceProvider =
    NotifierProvider<StatusLinePlacement, StatusLinePlace>(
      StatusLinePlacement.new,
    );

/// The mode, the tabs, and what the page with the keys has in hand — the
/// pen, the zoom, a save under way — on a bar of the board along the
/// window's [top] or foot, the whole width of it, as basis's bar lies
/// along the screen: the page beside it, never under it, a hairline rule
/// between the two.
class StatusLine extends StatelessWidget {
  const StatusLine({this.top = true, super.key});

  /// Whether it lies along the top of the window, rather than the foot.
  final bool top;

  /// How tall it is, its rule included.
  static const double height = 32;

  @override
  Widget build(BuildContext context) {
    final rule = BorderSide(color: context.tones.line);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.tones.base,
        border: top ? Border(bottom: rule) : Border(top: rule),
      ),
      child: const Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: height,
          child: Row(
            children: <Widget>[
              SizedBox(width: 12),
              _Mode(),
              SizedBox(width: 12),
              Expanded(child: _Tabs()),
              SizedBox(width: 8),
              PageStatus(),
              SizedBox(width: 14),
            ],
          ),
        ),
      ),
    );
  }
}

/// The mode: its name, in its colour, as basis names a mode that is on.
class _Mode extends ConsumerWidget {
  const _Mode();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(editorModeProvider);
    return Semantics(
      label: '${mode.label} mode',
      child: ExcludeSemantics(
        child: Text(
          mode.label.toLowerCase(),
          style: Lettering.label(color: mode.colour),
        ),
      ),
    );
  }
}

/// The open tabs, numbered as Alt and a digit shows them: the one showing
/// marked, each shown by a click, closed by a middle-click or the cross on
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
  /// How large the cross that closes it is.
  static const double _closeSize = 18;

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
    final title = _TabTitle(
      number: widget.index + 1,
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
          margin: const EdgeInsets.symmetric(horizontal: 1),
          color: _hovering ? tones.veil : null,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(left: 10, right: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Flexible(child: title),
                    Opacity(
                      opacity: _hovering ? 1 : 0,
                      child: MarkButton(
                        MarkShape.close,
                        tooltip: closeTooltip,
                        size: _closeSize,
                        markSize: 9,
                        onPressed: () => _tabs.close(widget.index),
                      ),
                    ),
                  ],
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

/// A tab's number and name: its page's title, or where it is while it has
/// no page.
class _TabTitle extends ConsumerWidget {
  const _TabTitle({
    required this.number,
    required this.tab,
    required this.showing,
    this.beside = false,
  });

  final int number;
  final NoteTab tab;
  final bool showing;

  /// Whether it shows beside the one showing, the window split.
  final bool beside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageId = tab.pageId;
    final sectionId = tab.sectionId;
    final notebookId = tab.notebookId;
    final String title;
    if (tab.library) {
      title = 'Library';
    } else if (tab.chat) {
      // Named as the chat is, once it has been asked something.
      final chat = ref.watch(chatProvider.select((chat) => chat.title));
      title = chat == null || chat.isEmpty ? 'Chat' : 'Chat: $chat';
    } else if (pageId != null) {
      final page = ref.watch(pageProvider(pageId)).value;
      title = page == null ? '' : pageTitleOrPlaceholder(page.title);
    } else if (sectionId != null) {
      title = ref.watch(sectionProvider(sectionId)).value?.title ?? '';
    } else if (notebookId != null) {
      title =
          ref
              .watch(notebooksProvider)
              .value
              ?.where((notebook) => notebook.id == notebookId)
              .firstOrNull
              ?.title ??
          '';
    } else {
      title = 'New tab';
    }

    // As basis marks the workspaces: the one showing bright and semibold,
    // the one beside it in chalk, the rest dim.
    final colour = showing
        ? Chalk.bright
        : beside
        ? Chalk.chalk
        : Chalk.dim;
    // One line, cut short where there is not room for it all: the
    // numeral first, then as much of the title as fits.
    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          TextSpan(text: romanNumeral(number)),
          const TextSpan(text: '\u2002'),
          TextSpan(
            text: title,
            style: TextStyle(
              fontStyle: pageId == null && !tab.chat
                  ? FontStyle.italic
                  : FontStyle.normal,
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: Lettering.small,
        fontWeight: showing ? FontWeight.w600 : FontWeight.w400,
        color: colour,
      ),
    );
  }
}

/// [number] as a small roman numeral — i, ii, iii, iv — as basis numbers
/// workspaces and the chapters of a table of contents are numbered.
String romanNumeral(int number) {
  if (number <= 0) return '$number';
  const values = <(int, String)>[
    (1000, 'm'),
    (900, 'cm'),
    (500, 'd'),
    (400, 'cd'),
    (100, 'c'),
    (90, 'xc'),
    (50, 'l'),
    (40, 'xl'),
    (10, 'x'),
    (9, 'ix'),
    (5, 'v'),
    (4, 'iv'),
    (1, 'i'),
  ];
  final roman = StringBuffer();
  var left = number;
  for (final (value, letters) in values) {
    while (left >= value) {
      roman.write(letters);
      left -= value;
    }
  }
  return roman.toString();
}
