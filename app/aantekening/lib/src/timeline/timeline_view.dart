/// The timeline drawn: the tags along its top, to show the pages of one,
/// and beneath them the pages, the latest first, down a line marked with
/// the days and months they are dated.
library;

import 'dart:math' as math;

import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';

import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/cursor_list.dart';
import '../look/tones.dart';
import '../shell/library_menu.dart';
import 'tags_dialog.dart';
import 'timeline.dart';

/// A row of the timeline: a page, and the heading it is the first under,
/// if it is.
typedef TimelineRow = ({TimelineEntry entry, String heading, bool first});

/// [groups] as the rows the timeline lists, one for each page.
List<TimelineRow> timelineRows(List<TimelineGroup> groups) => <TimelineRow>[
  for (final (:label, :entries) in groups)
    for (final (index, entry) in entries.indexed)
      (entry: entry, heading: label, first: index == 0),
];

/// The timeline: [tags] along its top, [tag] the one chosen, if any, and
/// beneath them [rows], the one the keys are on, [cursor], lit.
class TimelineView extends StatelessWidget {
  const TimelineView({
    required this.rows,
    required this.tags,
    required this.tag,
    required this.total,
    required this.cursor,
    required this.open,
    required this.by,
    required this.onOpen,
    required this.onMenu,
    required this.onTag,
    required this.onTagMenu,
    required this.onOrder,
    super.key,
  });

  final List<TimelineRow> rows;
  final List<TagCount> tags;
  final String? tag;

  /// How many pages there are, tagged or not.
  final int total;

  /// The page the keys are on, by id.
  final String? cursor;

  /// The page the tab has open, by id.
  final String? open;
  final TimelineDate by;
  final ValueChanged<TimelineEntry> onOpen;
  final ValueChanged<TimelineEntry> onMenu;
  final ValueChanged<String?> onTag;
  final ValueChanged<String> onTagMenu;
  final VoidCallback onOrder;

  /// How tall a row is, before larger words make it taller.
  static const double rowHeight = 56;

  /// How tall the timeline is, but for its rows: the tags along its top.
  static const double chrome = 44;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final hours24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final at = rows.indexWhere((row) => row.entry.page.id == cursor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: CursorList.scaled(context, chrome),
          child: Row(
            children: <Widget>[
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                  children: <Widget>[
                    _TagButton(
                      name: 'All',
                      tag: false,
                      count: total,
                      chosen: tag == null,
                      onPressed: () => onTag(null),
                    ),
                    for (final (:name, :pages) in tags)
                      _TagButton(
                        name: name,
                        count: pages,
                        chosen: tag?.toLowerCase() == name.toLowerCase(),
                        onPressed: () => onTag(name),
                        onMenu: () => onTagMenu(name),
                      ),
                  ],
                ),
              ),
              // In a narrow window, the tags have the room before it.
              Flexible(
                child: Tooltip(
                  message: 'o  the other date',
                  child: TextButton(
                    onPressed: onOrder,
                    child: KeyHint(by.label, overflow: TextOverflow.fade),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
        Divider(height: 1, color: tones.glassRim),
        Expanded(
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    tag == null
                        ? 'No pages yet'
                        : 'No page is tagged #$tag — # on a page tags it',
                    style: TextStyle(
                      fontSize: Lettering.small,
                      color: tones.faint,
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) => _rows(
                    context,
                    narrow: constraints.maxWidth < _wide,
                    tagsWidth: constraints.maxWidth / 4,
                    at: at,
                    hours24: hours24,
                  ),
                ),
        ),
      ],
    );
  }

  /// How wide the timeline is at least for its headings to be shown
  /// whole beside it.
  static const double _wide = 560;

  Widget _rows(
    BuildContext context, {
    required bool narrow,
    required double tagsWidth,
    required int at,
    required bool hours24,
  }) => CursorList(
    cursor: at < 0 ? null : at,
    padding: const EdgeInsets.fromLTRB(0, 4, 6, 8),
    itemCount: rows.length,
    itemExtent: CursorList.scaled(context, rowHeight),
    itemBuilder: (context, index) {
      final row = rows[index];
      return _TimelineRowView(
        row: row,
        gutter: narrow ? 86 : 118,
        tagsWidth: tagsWidth,
        last: index == rows.length - 1 || rows[index + 1].first,
        when: timelineWhen(
          by.of(row.entry.page),
          row.heading,
          hours24: hours24,
        ),
        cursor: row.entry.page.id == cursor,
        open: row.entry.page.id == open,
        onTap: () => onOpen(row.entry),
        onMenu: () => onMenu(row.entry),
      );
    },
  );
}

/// A tag to show the pages of, with how many there are.
class _TagButton extends StatelessWidget {
  const _TagButton({
    required this.name,
    required this.count,
    required this.chosen,
    required this.onPressed,
    this.tag = true,
    this.onMenu,
  });

  final String name;

  /// Whether it is a tag, rather than every page.
  final bool tag;
  final int count;
  final bool chosen;
  final VoidCallback onPressed;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: GestureDetector(
      onSecondaryTap: onMenu,
      onLongPress: onMenu,
      child: TagChip(
        name,
        prefix: tag ? '#' : '',
        chosen: chosen,
        onPressed: onPressed,
        count: count,
      ),
    ),
  );
}

/// A page in the timeline: down the line at its left, the heading it is
/// first under, and a dot; then when it is dated, its title, where it is
/// and how it begins, and its tags.
class _TimelineRowView extends StatelessWidget {
  const _TimelineRowView({
    required this.row,
    required this.gutter,
    required this.tagsWidth,
    required this.last,
    required this.when,
    required this.cursor,
    required this.open,
    required this.onTap,
    required this.onMenu,
  });

  final TimelineRow row;

  /// Whether it is the last under its heading.
  final bool last;
  final String when;
  final bool cursor;
  final bool open;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  /// How wide the line and its headings are.
  final double gutter;

  /// How wide its tags are at most.
  final double tagsWidth;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final page = row.entry.page;
    final preview = page.preview.trim();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          width: gutter,
          child: CustomPaint(
            painter: _LinePainter(
              colour: tones.glassRim,
              dot: cursor ? tones.emphasis : tones.muted,
              first: row.first,
              last: last,
            ),
            child: row.first
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 26, 0),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: SmallCaps(
                        row.heading,
                        color: cursor ? tones.emphasis : tones.muted,
                      ),
                    ),
                  )
                : null,
          ),
        ),
        Expanded(
          child: GestureDetector(
            onSecondaryTap: onMenu,
            onLongPress: onMenu,
            child: RowTile(
              selected: cursor,
              onTap: onTap,
              padding: const EdgeInsets.fromLTRB(10, 4, 8, 4),
              leading: SizedBox(
                width: 54,
                child: KeyHint(when, overflow: TextOverflow.fade),
              ),
              title: Text(
                displayTitle(page),
                style: TextStyle(
                  fontWeight: cursor || open ? FontWeight.w600 : null,
                ),
              ),
              subtitle: Text(
                preview.isEmpty
                    ? row.entry.where
                    : '${row.entry.where}  ·  $preview',
              ),
              trailing: row.entry.tags.isEmpty
                  ? null
                  : ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.min(180, tagsWidth),
                      ),
                      child: Text(
                        row.entry.tags.map((tag) => '#$tag').join('  '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: Lettering.small,
                          color: tones.muted,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The timeline's line down a row, from the heading above to the next,
/// with a dot where the page is.
class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.colour,
    required this.dot,
    required this.first,
    required this.last,
  });

  final Color colour;
  final Color dot;
  final bool first;
  final bool last;

  /// How far in from the gutter's right the line runs.
  static const double inset = 12;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width - inset;
    final middle = size.height / 2;
    final line = Paint()
      ..color = colour
      ..strokeWidth = 1.5;
    // Broken between headings, so each day or month is a run of its own.
    canvas.drawLine(
      Offset(x, first ? middle : 0),
      Offset(x, last ? middle : size.height),
      line,
    );
    canvas.drawCircle(Offset(x, middle), 3.5, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.colour != colour ||
      old.dot != dot ||
      old.first != first ||
      old.last != last;
}
