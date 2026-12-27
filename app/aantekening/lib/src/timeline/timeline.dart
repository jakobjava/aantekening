/// The pages of the notes with where each is and its tags, which the
/// library's history is made from (ADR 63), the tag it is narrowed to,
/// and the headings it is set under: the days, weeks and months.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/dates.dart';
import '../providers.dart';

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
    required this.section,
    this.tags = const <String>[],
  });

  final PageRef page;

  /// The notebook it is in, by which it is opened.
  final String notebookId;

  /// Its notebook and section, by name: "Physics › Optics".
  final String where;

  /// Its section, by name.
  final String section;

  final List<String> tags;

  /// The date it is of, as it says beneath its title; and when it was last
  /// written on.
  DateTime get date => DateTime.fromMillisecondsSinceEpoch(page.createdAt);
  DateTime get written => DateTime.fromMillisecondsSinceEpoch(page.updatedAt);

  /// Whether it has the tag [tag], told apart without regard to case.
  bool has(String tag) {
    final wanted = tag.toLowerCase();
    return tags.any((each) => each.toLowerCase() == wanted);
  }
}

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
          section: section.title,
          tags: tags[page.id] ?? const <String>[],
        ),
  ];
});

/// The pages written on, the last first.
final latelyProvider = Provider<List<TimelineEntry>>((ref) {
  final entries = ref.watch(timelineProvider).value;
  return <TimelineEntry>[...?entries]
    ..sort((a, b) => b.page.updatedAt.compareTo(a.page.updatedAt));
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
  if (ago < 7) return weekdays[day.weekday - 1];
  return '${months[day.month - 1]} ${day.year}';
}

/// How [date] is shown in a row under [heading]: the time, for a day of
/// its own; the day of the month, for a month.
String timelineWhen(DateTime date, String heading) {
  if (months.any(heading.startsWith)) {
    return '${weekdays[date.weekday - 1].substring(0, 3)} ${date.day}';
  }
  if (heading == 'Ahead') {
    return '${date.day} ${months[date.month - 1].substring(0, 3)}';
  }
  return timeOf(date);
}
