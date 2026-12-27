/// What happened to the notes, by day: pages made and edited, files put in,
/// chats, what agents made and changed, and what went into the bin.
library;

import 'package:flutter/material.dart';

import '../layer/field_cursor.dart';
import '../layer/film.dart';
import '../library/library_contents.dart';
import '../look/band.dart';
import '../look/cursor_list.dart';
import '../look/here.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../shell/library_menu.dart' show pageTitleOrPlaceholder;
import 'timeline.dart';

/// What happened under one heading — a day, or a month further back — of which
/// only the last lines are [shown], with how many there are in [all].
typedef HistoryPart = ({String heading, List<Activity> shown, int all});

/// How many lines of a day or a month there are at most.
const int _most = 24;

/// [entries], the latest first, under their headings.
List<HistoryPart> historyParts(
  Iterable<Activity> entries, {
  required DateTime now,
}) {
  final parts = <String, List<Activity>>{};
  for (final entry in entries) {
    (parts[timelineHeading(entry.at, now: now)] ??= <Activity>[]).add(entry);
  }
  return <HistoryPart>[
    for (final MapEntry(:key, :value) in parts.entries)
      (heading: key, shown: value.take(_most).toList(), all: value.length),
  ];
}

/// [parts] side by side, each line of them a place for the cursor, by its
/// [Activity.key].
class HistoryRows extends StatelessWidget {
  const HistoryRows({
    required this.parts,
    required this.start,
    required this.onEnter,
    super.key,
  });

  final List<HistoryPart> parts;

  /// The line the cursor starts on.
  final String? start;
  final ValueChanged<Activity> onEnter;

  static const double _wide = 372;

  @override
  Widget build(BuildContext context) => PaneStrip(
    panes: <StripPane>[
      for (final part in parts)
        (
          title: part.heading,
          aside: '${part.all}',
          width: _wide,
          builder: (_, {required narrow}) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final entry in part.shown)
                _HistoryRow(
                  entry,
                  when: timelineWhen(entry.at, part.heading),
                  starts: entry.key == start,
                  onEnter: () => onEnter(entry),
                ),
              if (part.all > part.shown.length)
                NothingHere('and ${part.all - part.shown.length} before'),
            ],
          ),
        ),
    ],
  );
}

/// A line of it: what it is and is called, and at the right what happened to it,
/// and when.
class _HistoryRow extends StatelessWidget {
  const _HistoryRow(
    this.entry, {
    required this.when,
    required this.starts,
    required this.onEnter,
  });

  final Activity entry;
  final String when;
  final bool starts;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) => CursorSpot(
    id: entry.key,
    starts: starts,
    onEnter: onEnter,
    builder: (context, {required here}) => Semantics(
      button: true,
      selected: here,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onEnter,
          canRequestFocus: false,
          hoverColor: here ? context.hereBand : Palette.raised,
          borderRadius: Corners.row,
          child: OnCursorBand(
            there: here,
            child: Builder(builder: _line),
          ),
        ),
      ),
    ),
  );

  Widget _line(BuildContext context) => Container(
    height: CursorList.scaled(context, 30),
    padding: const EdgeInsets.symmetric(horizontal: 9),
    child: Row(
      children: <Widget>[
        ThingIcon(entry.thing),
        Expanded(
          child: Text(
            pageTitleOrPlaceholder(entry.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: Text(
            entry.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // What an agent did is to be looked at; what went into the bin is
            // gone.
            style: OnCursorBand.of(context)
                ? context.aside
                : Lettering.label(
                    color: switch (entry.kind) {
                      ActivityKind.agentMade ||
                      ActivityKind.agentChanged => Palette.yellow,
                      ActivityKind.binned => Palette.redWords,
                      _ => Palette.quiet,
                    },
                  ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: CursorList.scaled(context, 46)),
          child: Text(
            when,
            maxLines: 1,
            textAlign: TextAlign.right,
            style: context.aside,
          ),
        ),
      ],
    ),
  );
}
