/// The timeline: every page of the notes, the latest first, in the days,
/// weeks and months they are dated, with where each is and its tags — all
/// of them, or those with one tag.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences.dart';
import '../providers.dart';

/// Which of its dates a page stands at in the timeline.
enum TimelineDate {
  /// The date beneath its title: when it was made, or the day it is about,
  /// as set there.
  page('By the page’s date'),

  /// When it was last changed.
  changed('By last changed');

  const TimelineDate(this.label);

  final String label;

  /// [page]'s date of this kind.
  DateTime of(PageRef page) => DateTime.fromMillisecondsSinceEpoch(
    this == TimelineDate.page ? page.createdAt : page.updatedAt,
  );
}

/// Which date the timeline goes by, remembered between sessions.
class TimelineDateChoice extends EnumPreference<TimelineDate> {
  @override
  String get key => 'timeline.date';

  @override
  List<TimelineDate> get values => TimelineDate.values;

  @override
  TimelineDate get initial => TimelineDate.page;

  void choose(TimelineDate date) => save(date);

  /// The other date.
  void toggle() => save(
    state == TimelineDate.page ? TimelineDate.changed : TimelineDate.page,
  );
}

final timelineDateProvider = NotifierProvider<TimelineDateChoice, TimelineDate>(
  TimelineDateChoice.new,
);

/// The tag the timeline shows the pages of, or null for every page; kept
/// for the session, so the timeline opens again as it was left.
class TimelineTag extends Notifier<String?> {
  @override
  String? build() => null;

  // ignore: use_setters_to_change_properties
  void show(String? tag) => state = tag;
}

final timelineTagProvider = NotifierProvider<TimelineTag, String?>(
  TimelineTag.new,
);

/// A page in the timeline: the page, where it is, and its tags.
@immutable
class TimelineEntry {
  const TimelineEntry({
    required this.page,
    required this.notebookId,
    required this.where,
    this.tags = const <String>[],
  });

  final PageRef page;

  /// The notebook it is in, by which it is opened.
  final String notebookId;

  /// Its notebook and section, by name: "Physics › Optics".
  final String where;

  final List<String> tags;

  /// Whether it has the tag [tag], told apart without regard to case.
  bool has(String tag) {
    final wanted = tag.toLowerCase();
    return tags.any((each) => each.toLowerCase() == wanted);
  }
}

/// A run of the timeline under one heading: a day, a week, a month.
typedef TimelineGroup = ({String label, List<TimelineEntry> entries});

/// Every page out of the bin, with where it is and its tags, in no order.
final timelineProvider = FutureProvider<List<TimelineEntry>>((ref) async {
  ref
    ..watch(libraryRevisionProvider)
    ..watch(pageContentsRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  final notebooks = await store.library.listNotebooks();
  final sections = <String, (Section, Notebook)>{
    for (final notebook in notebooks)
      for (final section in await store.library.listAllSections(notebook.id))
        section.id: (section, notebook),
  };
  final tags = await store.tags.tagsByPage();
  return <TimelineEntry>[
    for (final page in await store.pages.listAllPages())
      if (sections[page.sectionId] case (final section, final notebook))
        TimelineEntry(
          page: page,
          notebookId: notebook.id,
          where: '${notebook.title} › ${section.title}',
          tags: tags[page.id] ?? const <String>[],
        ),
  ];
});

/// Every tag on a page out of the bin, by name, with how many such pages
/// have it.
final tagsProvider = FutureProvider<List<TagCount>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  return store.tags.listTags();
});

/// The tags of a page, by name.
final pageTagsProvider = FutureProvider.autoDispose
    .family<List<String>, String>((ref, pageId) async {
      ref.watch(libraryRevisionProvider);
      final store = await ref.watch(storeProvider.future);
      return store.tags.tagsOf(pageId);
    });

/// [entries] — only those with [tag], if given — the latest first by
/// [by], under headings as far back as they lie from [now]: those dated
/// ahead of today, today, yesterday, each day of the week before, and
/// then each month.
List<TimelineGroup> timelineGroups(
  Iterable<TimelineEntry> entries, {
  required DateTime now,
  required TimelineDate by,
  String? tag,
}) {
  final shown = <TimelineEntry>[
    for (final entry in entries)
      if (tag == null || entry.has(tag)) entry,
  ];
  final dates = <TimelineEntry, DateTime>{
    for (final entry in shown) entry: by.of(entry.page),
  };
  shown.sort((a, b) {
    final byDate = dates[b]!.compareTo(dates[a]!);
    return byDate != 0 ? byDate : a.page.id.compareTo(b.page.id);
  });
  final groups = <TimelineGroup>[];
  for (final entry in shown) {
    final label = timelineHeading(dates[entry]!, now: now);
    if (groups.lastOrNull case (label: final last, :final entries)
        when last == label) {
      entries.add(entry);
    } else {
      groups.add((label: label, entries: <TimelineEntry>[entry]));
    }
  }
  return groups;
}

/// The heading [date] comes under, seen from [now].
String timelineHeading(DateTime date, {required DateTime now}) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(date.year, date.month, date.day);
  // Counted in days of the calendar, as a change of the clocks for summer
  // makes one of them 23 or 25 hours long.
  final ago = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  if (ago < 0) return 'Ahead';
  if (ago == 0) return 'Today';
  if (ago == 1) return 'Yesterday';
  if (ago < 7) return _weekdays[day.weekday - 1];
  return '${_months[day.month - 1]} ${day.year}';
}

/// How [date] is shown in a row under [heading]: the time, for a day of
/// its own; the day of the month, for a month.
String timelineWhen(DateTime date, String heading, {required bool hours24}) {
  if (_months.any(heading.startsWith)) {
    return '${_weekdays[date.weekday - 1].substring(0, 3)} ${date.day}';
  }
  if (heading == 'Ahead') {
    return '${date.day} ${_months[date.month - 1].substring(0, 3)}';
  }
  final minute = date.minute.toString().padLeft(2, '0');
  if (hours24) return '${date.hour.toString().padLeft(2, '0')}:$minute';
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  return '$hour:$minute ${date.hour < 12 ? 'AM' : 'PM'}';
}

const List<String> _weekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> _months = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
