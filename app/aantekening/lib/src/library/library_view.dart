/// How the library's rows are drawn (ADR 63): the contents set as a book's
/// table of contents, and the recent list by day, in the chalk look.
library;

import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';

import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/cursor_list.dart';
import '../look/tones.dart';
import '../shell/status_line.dart';
import '../timeline/timeline.dart';
import 'library_contents.dart';
import 'library_rows.dart';

/// How tall a row of the library is, with words of their usual size.
const double libraryRowHeight = 30;

/// How far each level of the contents is set in.
const double _indent = 24;

/// The width a section's numeral is set in, before its title.
const double _numeralWidth = 40;

/// A row of the contents: its numeral, title, a mark after it in small
/// capitals, a dotted leader, and what is set at the right.
class LibraryRowView extends StatelessWidget {
  const LibraryRowView({
    required this.row,
    required this.cursor,
    required this.onTap,
    this.onMenu,
    super.key,
  });

  final LibraryRow row;

  /// Whether the cursor is on it.
  final bool cursor;
  final VoidCallback? onTap;

  /// Shows what can be done to it: a right-click.
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final left = row.depth * _indent;
    if (row.kind == LibraryRowKind.heading) {
      return Padding(
        padding: EdgeInsets.only(left: left + _numeralWidth + 8, top: 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            row.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Lettering.label(),
          ),
        ),
      );
    }
    final top = row.kind == LibraryRowKind.notebook && row.numeral.isEmpty;
    final strong =
        top || (row.kind == LibraryRowKind.section && row.depth == 0);
    final colour = cursor || top ? Chalk.bright : Chalk.chalk;
    final leader = switch (row.kind) {
      LibraryRowKind.page || LibraryRowKind.file || LibraryRowKind.chat => true,
      _ => false,
    };
    return _Surface(
      lit: cursor,
      onTap: onTap,
      onMenu: onMenu,
      builder: (background) => Padding(
        padding: EdgeInsets.only(left: 8 + left, right: 8),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: _numeralWidth,
              child: Text(
                row.numeral.isNotEmpty
                    ? row.numeral
                    : switch (row.unfolded) {
                        true => '−',
                        false => '+',
                        null => '',
                      },
                style: const TextStyle(
                  fontSize: Lettering.small,
                  color: Chalk.dim,
                  fontFeatures: Lettering.lining,
                ),
              ),
            ),
            Expanded(
              child: _Led(
                dotted: leader,
                background: background,
                lead: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Flexible(
                      flex: 3,
                      child: Text(
                        row.title.isEmpty ? 'Untitled' : row.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: Lettering.body,
                          fontWeight: strong
                              ? FontWeight.w600
                              : FontWeight.w400,
                          fontStyle: row.title.isEmpty
                              ? FontStyle.italic
                              : FontStyle.normal,
                          color: colour,
                        ),
                      ),
                    ),
                    if (row.mark.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          row.mark,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Lettering.label(),
                        ),
                      ),
                    ],
                  ],
                ),
                end: Text(
                  top ? '−  all notebooks' : row.detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Lettering.small,
                    color: Chalk.dim,
                    fontFeatures: top || row.kind == LibraryRowKind.section
                        ? Lettering.lining
                        : Lettering.oldStyle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row that can be pointed at and clicked: [lit] while the cursor is
/// on it, shaded while the pointer is over it, the colour it is on handed
/// to what [builder] makes, so what covers the leader matches it.
class _Surface extends StatefulWidget {
  const _Surface({
    required this.lit,
    required this.onTap,
    required this.builder,
    this.onMenu,
  });

  final bool lit;
  final VoidCallback? onTap;
  final VoidCallback? onMenu;
  final Widget Function(Color background) builder;

  @override
  State<_Surface> createState() => _SurfaceState();
}

class _SurfaceState extends State<_Surface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final tap = widget.onTap;
    final background = widget.lit
        ? tones.lift
        : _hovered && tap != null
        ? Color.lerp(tones.base, tones.lift, 0.5)!
        : tones.base;
    return Semantics(
      button: tap != null,
      child: MouseRegion(
        cursor: tap == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: tap,
          onSecondaryTap: widget.onMenu,
          onLongPress: widget.onMenu,
          child: ColoredBox(
            color: background,
            child: widget.builder(background),
          ),
        ),
      ),
    );
  }
}

/// A title and what is set at the right of it, [dotted] from one to the
/// other as a table of contents leads the eye to the page: the dots run
/// beneath the whole line, and the title, on [background], covers them.
class _Led extends StatelessWidget {
  const _Led({
    required this.lead,
    required this.end,
    required this.background,
    this.dotted = true,
  });

  final Widget lead;
  final Widget end;
  final Color background;
  final bool dotted;

  /// The most of the line what is set at the right takes.
  static const double _endWidth = 200;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Row(
      children: <Widget>[
        Expanded(
          child: Stack(
            alignment: Alignment.centerLeft,
            children: <Widget>[
              if (dotted)
                const Positioned.fill(
                  left: 4,
                  child: CustomPaint(painter: _Dots()),
                ),
              ColoredBox(
                color: background,
                child: Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: lead,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        // Two fifths of a narrow line at most, the rest the title's.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.min(_endWidth, constraints.maxWidth * 0.4),
          ),
          child: end,
        ),
      ],
    ),
  );
}

class _Dots extends CustomPainter {
  const _Dots();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Chalk.rule;
    for (var x = 0.0; x < size.width; x += 5) {
      canvas.drawRect(Rect.fromLTWH(x, size.height / 2 + 4, 1.2, 1.2), paint);
    }
  }

  @override
  bool shouldRepaint(_Dots old) => false;
}

/// The contents: every row, the cursor's kept in view.
class LibraryContentsList extends StatelessWidget {
  const LibraryContentsList({
    required this.rows,
    required this.cursor,
    required this.onTap,
    required this.onMenu,
    super.key,
  });

  final List<LibraryRow> rows;

  /// The index of the row the cursor is on, or null while it is on none or
  /// the keys are in the recent list.
  final int? cursor;
  final void Function(int index) onTap;
  final void Function(int index) onMenu;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return Center(
        child: Text(
          'Nothing here has those words.',
          style: TextStyle(color: context.tones.muted),
        ),
      );
    }
    return CursorList(
      itemCount: rows.length,
      itemExtent: CursorList.scaled(context, libraryRowHeight),
      cursor: cursor,
      itemBuilder: (context, index) => LibraryRowView(
        row: rows[index],
        cursor: index == cursor,
        onTap: rows[index].selectable ? () => onTap(index) : null,
        onMenu: rows[index].selectable ? () => onMenu(index) : null,
      ),
    );
  }
}

/// A row of the recent list: a day's heading, or a page, file or chat of
/// it.
typedef RecentLine = ({String? heading, Activity? entry});

/// [entries] under a heading for each day, week or month, as the timeline
/// heads them (ADR 55).
List<RecentLine> recentLines(List<Activity> entries, {required DateTime now}) {
  final lines = <RecentLine>[];
  String? last;
  for (final entry in entries) {
    final heading = timelineHeading(entry.at, now: now);
    if (heading != last) {
      lines.add((heading: heading, entry: null));
      last = heading;
    }
    lines.add((heading: null, entry: entry));
  }
  return lines;
}

/// The recent list: by day, each line marked with what it is.
class RecentList extends StatelessWidget {
  const RecentList({
    required this.lines,
    required this.cursor,
    required this.onTap,
    required this.onMenu,
    super.key,
  });

  final List<RecentLine> lines;

  /// The index of the line the cursor is on, or null.
  final int? cursor;
  final void Function(int index) onTap;
  final void Function(int index) onMenu;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final hours24 = MediaQuery.alwaysUse24HourFormatOf(context);
    if (lines.isEmpty) {
      return Center(
        child: Text('Nothing yet.', style: TextStyle(color: tones.muted)),
      );
    }
    // The column saying what happened takes a quarter of a narrow list.
    return LayoutBuilder(
      builder: (context, constraints) {
        final labelWidth = math.min(150.0, constraints.maxWidth * 0.25);
        return CursorList(
          itemCount: lines.length,
          itemExtent: CursorList.scaled(context, libraryRowHeight),
          cursor: cursor,
          itemBuilder: (context, index) {
            final (:heading, :entry) = lines[index];
            if (heading != null) {
              return Padding(
                padding: const EdgeInsets.only(left: 8, top: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    heading,
                    style: const TextStyle(
                      fontSize: Lettering.body,
                      color: Chalk.chalk,
                    ),
                  ),
                ),
              );
            }
            final shown = entry!;
            final here = index == cursor;
            final when = timelineWhen(
              shown.at,
              timelineHeading(shown.at, now: DateTime.now()),
              hours24: hours24,
            );
            return _Surface(
              lit: here,
              onTap: () => onTap(index),
              onMenu: () => onMenu(index),
              builder: (background) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: labelWidth,
                      child: Text(
                        shown.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // What an agent did is to be looked at; what went
                        // into the bin is gone.
                        style: Lettering.label(
                          color: switch (shown.kind) {
                            ActivityKind.agentMade ||
                            ActivityKind.agentChanged => Chalk.yellow,
                            ActivityKind.binned => Chalk.red,
                            _ => Chalk.dim,
                          },
                        ),
                      ),
                    ),
                    Expanded(
                      child: _Led(
                        background: background,
                        lead: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Flexible(
                              flex: 3,
                              child: Text(
                                shown.title.isEmpty ? 'Untitled' : shown.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: Lettering.body,
                                  color: here ? Chalk.bright : Chalk.chalk,
                                ),
                              ),
                            ),
                            if (shown.tags.isNotEmpty) ...<Widget>[
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  shown.tags.map((tag) => '#$tag').join('  '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: Lettering.small,
                                    color: Chalk.teal,
                                  ),
                                ),
                              ),
                            ],
                            if (shown.where.isNotEmpty) ...<Widget>[
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  shown.where,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: Lettering.small,
                                    color: Chalk.dim,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        end: Text(
                          when,
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: Lettering.small,
                            color: Chalk.dim,
                            fontFeatures: Lettering.lining,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// The notebooks in a line, numbered as the parts of a book, the one
/// [open] bright: a click opens another.
class NotebookStrip extends StatelessWidget {
  const NotebookStrip({
    required this.notebooks,
    required this.open,
    required this.onOpen,
    super.key,
  });

  final List<Notebook> notebooks;
  final String? open;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: CursorList.scaled(context, 34),
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      children: <Widget>[
        for (final (index, notebook) in notebooks.indexed)
          Padding(
            padding: const EdgeInsets.only(right: 18),
            child: ViewTab(
              '${romanNumeral(index + 1).toUpperCase()}  ${notebook.title}',
              showing: notebook.id == open,
              onPressed: () => onOpen(notebook.id),
            ),
          ),
      ],
    ),
  );
}

/// A head over a column of the library: its name in small capitals, a
/// rule, and what it says of itself at the right.
class LibraryHead extends StatelessWidget {
  const LibraryHead(this.title, {this.trailing = '', super.key});

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
    child: LayoutBuilder(
      // What it says of itself takes two fifths of the width at most.
      builder: (context, constraints) => Row(
        children: <Widget>[
          Flexible(child: SmallCaps(title)),
          const SizedBox(width: 12),
          const Expanded(child: Divider(height: 1, color: Chalk.rule)),
          if (trailing.isNotEmpty) ...<Widget>[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.4),
              child: Text(
                trailing,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Lettering.label(),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
