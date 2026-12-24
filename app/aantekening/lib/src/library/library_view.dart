/// How the library's rows are drawn (ADR 63): the contents set as a book's
/// table of contents, and the recent list by day.
library;

import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';

import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/cursor_list.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import '../shell/status_line.dart';
import '../timeline/timeline.dart';
import 'library_contents.dart';
import 'library_rows.dart';

/// How tall a row of the library is, with words of their usual size.
const double libraryRowHeight = Sizes.row;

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
        padding: EdgeInsets.only(left: left + _numeralWidth + Sizes.band),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            row.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      );
    }
    final top = row.kind == LibraryRowKind.notebook && row.numeral.isEmpty;
    final strong =
        top || (row.kind == LibraryRowKind.section && row.depth == 0);
    final leader = switch (row.kind) {
      LibraryRowKind.page || LibraryRowKind.file || LibraryRowKind.chat => true,
      _ => false,
    };
    return _Surface(
      lit: cursor,
      onTap: onTap,
      onMenu: onMenu,
      builder: (background) => Padding(
        padding: EdgeInsets.only(left: Sizes.band + left, right: Sizes.band),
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
                  color: Chalk.chalk,
                  fontFeatures: Lettering.lining,
                ),
              ),
            ),
            ?_iconOf(row),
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
                    color: Chalk.chalk,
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

/// The icon of what [row] is; none for a head over a run of rows.
Widget? _iconOf(LibraryRow row) =>
    row.thing == null ? null : ThingIcon(row.thing!);

/// A row that can be pointed at and clicked: a raised band behind it while
/// the cursor is on it, [lit], or the pointer, the colour it is on handed to
/// what [builder] makes, so what covers the leader matches it.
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
    final background = widget.lit || (_hovered && tap != null)
        ? tones.lift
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
                const Positioned.fill(child: CustomPaint(painter: _Dots())),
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

/// Dots on the line the words stand on, at the same places in every row:
/// counted from the right, where the rows end alike however far each is set
/// in.
class _Dots extends CustomPainter {
  const _Dots();

  static const double _radius = 0.055 * Lettering.body;
  static const double _apart = 0.55 * Lettering.body;

  /// How far beneath the middle of a row its words stand.
  static const double _baseline = 5.8;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Chalk.dim;
    final y = size.height / 2 + _baseline - _radius;
    for (var x = size.width - _radius; x > 0; x -= _apart) {
      canvas.drawCircle(Offset(x, y), _radius, paint);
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
      return const Center(child: Text('Nothing found', style: Lettering.aside));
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
    if (lines.isEmpty) {
      return const Center(child: Text('Nothing yet', style: Lettering.aside));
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
                padding: const EdgeInsets.only(left: Sizes.band),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    heading,
                    style: const TextStyle(
                      fontSize: Lettering.body,
                      fontWeight: FontWeight.w600,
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
            );
            return _Surface(
              lit: here,
              onTap: () => onTap(index),
              onMenu: () => onMenu(index),
              builder: (background) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sizes.band),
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
                            _ => Chalk.chalk,
                          },
                        ),
                      ),
                    ),
                    ThingIcon(shown.thing),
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
                                style: const TextStyle(
                                  fontSize: Lettering.body,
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
                                    color: Chalk.chalk,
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
                            color: Chalk.chalk,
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
    height: CursorList.scaled(context, 36),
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
