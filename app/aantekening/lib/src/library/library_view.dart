/// How the library's rows are drawn (ADR 68): the contents as a tree, with a
/// line down beside what lies in something, and the recent list by day.
library;

import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';

import '../look/band.dart';
import '../look/controls.dart';
import '../look/cursor_list.dart';
import '../look/marks.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import '../look/tree_row.dart';
import '../timeline/timeline.dart';
import 'library_contents.dart';
import 'library_rows.dart';

/// How tall a row of the library is, with words of their usual size.
const double libraryRowHeight = Sizes.row;

/// A row of the contents: its sign or icon, its title, what is said after it,
/// and what is set at the right. For a finger as for a pointer.
class LibraryRowView extends StatelessWidget {
  const LibraryRowView({
    required this.row,
    required this.level,
    required this.onTap,
    this.lineFrom = 0,
    this.onMenu,
    super.key,
  });

  final LibraryRow row;

  /// How deep it lies; and from which level on a line runs down beside what
  /// lies in it.
  final int level;
  final int lineFrom;
  final VoidCallback? onTap;

  /// Shows what can be done to it: a right-click.
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final touched = tones.touched;
    final indent = touched ? Sizes.touchIndent : Sizes.indent;
    final pad = TreeRow.marginOf(context);
    final quiet = TextStyle(
      fontSize: tones.small,
      height: Lettering.smallHeight,
      fontFeatures: Lettering.lining,
      color: tones.muted,
    );
    if (row.kind == LibraryRowKind.heading) {
      return Padding(
        padding: EdgeInsets.fromLTRB(pad + level * indent, 0, pad, 3),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Text(
            row.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: quiet,
          ),
        ),
      );
    }
    final untitled = row.title.isEmpty;
    return Band(
      onTap: onTap,
      onMenu: onMenu,
      child: TreeRow(
        thing: row.thing!,
        colour: switch (row.node) {
          final Notebook notebook => notebookColour(notebook),
          _ => null,
        },
        level: level,
        lineFrom: lineFrom,
        unfolded: row.kind == LibraryRowKind.section ? row.unfolded : null,
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: <Widget>[
              Expanded(
                child: Row(
                  children: <Widget>[
                    Flexible(
                      flex: 3,
                      child: Text(
                        untitled ? 'Untitled' : row.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: tones.body,
                          height: Lettering.bodyHeight,
                          color: untitled ? tones.muted : tones.text,
                          fontWeight: row.kind == LibraryRowKind.notebook
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (row.mark.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          row.mark,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: quiet,
                        ),
                      ),
                    ],
                    // A page with chats beneath it opens as a section does.
                    if (row.kind == LibraryRowKind.page)
                      if (row.unfolded case final open?) ...<Widget>[
                        const SizedBox(width: 8),
                        FoldMark(open: open, size: 10),
                      ],
                  ],
                ),
              ),
              if (row.isOpen || row.detail.isNotEmpty) ...<Widget>[
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.45,
                  ),
                  child: Text(
                    row.isOpen ? 'all notebooks' : row.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: quiet,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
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
    // What is in the notebook open lies in it.
    final under = rows.first.isOpen ? 1 : 0;
    return CursorList(
      itemCount: rows.length,
      itemExtent: libraryRowHeight,
      cursor: cursor,
      keys: <String>[for (final row in rows) row.key],
      itemBuilder: (context, index) {
        final row = rows[index];
        return LibraryRowView(
          row: row,
          level: row.isOpen ? 0 : row.depth + under,
          lineFrom: under,
          onTap: row.selectable ? () => onTap(index) : null,
          onMenu: row.selectable ? () => onMenu(index) : null,
        );
      },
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
    return CursorList(
      itemCount: lines.length,
      itemExtent: libraryRowHeight,
      cursor: cursor,
      itemBuilder: (context, index) {
        final (:heading, :entry) = lines[index];
        if (heading != null) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(Sizes.band, 0, Sizes.band, 3),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(heading, style: Lettering.heading),
            ),
          );
        }
        return _RecentRow(
          entry!,
          onTap: () => onTap(index),
          onMenu: () => onMenu(index),
        );
      },
    );
  }
}

/// A line of the recent list: what it is and is called, its tags, and at the
/// right what happened to it, and when.
class _RecentRow extends StatelessWidget {
  const _RecentRow(this.entry, {required this.onTap, required this.onMenu});

  final Activity entry;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final when = timelineWhen(
      entry.at,
      timelineHeading(entry.at, now: DateTime.now()),
    );
    return Band(
      onTap: onTap,
      onMenu: onMenu,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Sizes.band),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: <Widget>[
              ThingIcon(entry.thing),
              Expanded(
                child: Row(
                  children: <Widget>[
                    Flexible(
                      flex: 3,
                      child: Text(
                        entry.title.isEmpty ? 'Untitled' : entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (entry.tags.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          entry.tags.map((tag) => '#$tag').join('  '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Lettering.label(color: Palette.blueWords),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.min(180, constraints.maxWidth * 0.3),
                ),
                child: Text(
                  entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // What an agent did is to be looked at; what went into the
                  // bin is gone.
                  style: Lettering.label(
                    color: switch (entry.kind) {
                      ActivityKind.agentMade ||
                      ActivityKind.agentChanged => Palette.yellow,
                      ActivityKind.binned => Palette.red,
                      _ => Palette.quiet,
                    },
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 52),
                child: Text(
                  when,
                  maxLines: 1,
                  textAlign: TextAlign.right,
                  style: Lettering.label(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The notebooks in a line, the one [open] on a band: a click opens another.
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
      padding: const EdgeInsets.only(bottom: 7),
      children: <Widget>[
        for (final notebook in notebooks)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ViewTab(
              notebook.title,
              showing: notebook.id == open,
              onPressed: () => onOpen(notebook.id),
            ),
          ),
      ],
    ),
  );
}
