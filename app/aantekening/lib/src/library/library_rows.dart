/// The contents of a notebook as rows, for a phone (ADR 65): worked out from what
/// is in it, and which sections are unfolded.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/foundation.dart';

import '../look/dates.dart';
import '../look/thing.dart';
import 'library_contents.dart';

/// What a row of the contents is.
enum LibraryRowKind {
  notebook,

  /// A section of the notebook shown.
  section,

  /// A head over a run of rows — "Chats about the whole notebook" — which the
  /// cursor passes over.
  heading,

  page,
  file,
  chat,
}

/// One row of the contents.
@immutable
class LibraryRow {
  const LibraryRow({
    required this.kind,
    required this.key,
    required this.title,
    this.depth = 0,
    this.detail = '',
    this.mark = '',
    this.unfolded,
    this.node,
    this.chat,
  });

  final LibraryRowKind kind;

  /// Tells it apart from every other row, the cursor kept on it by this:
  /// the id of what it is, or of its head's section and what it heads.
  final String key;
  final String title;

  /// How far it is set in: 0 for a section of the notebook's own.
  final int depth;

  /// What is set at the right: a date, a time, how many things it holds.
  final String detail;

  /// What is set after the title, more quietly: what a chat did.
  final String mark;

  /// For a section: whether what is in it shows; null for a row that holds
  /// nothing to show.
  final bool? unfolded;

  /// The notebook, section, page or file it is.
  final TreeNode? node;

  /// The chat it is.
  final ChatRef? chat;

  /// Whether the cursor stops on it.
  bool get selectable => kind != LibraryRowKind.heading;

  /// What it is, for its icon; null for a head over a run of rows.
  Thing? get thing => switch (kind) {
    LibraryRowKind.notebook => Thing.notebook,
    LibraryRowKind.section => Thing.section,
    LibraryRowKind.heading => null,
    LibraryRowKind.page => Thing.page,
    LibraryRowKind.file => node == null ? Thing.otherFile : Thing.of(node!),
    LibraryRowKind.chat => Thing.chat,
  };
}

/// [date] as a row of the contents gives it: "today", "yesterday", "26
/// Nov", with the year if it is not this one's.
String shortDay(DateTime date, {required DateTime now}) {
  final today = DateTime.utc(now.year, now.month, now.day);
  final day = DateTime.utc(date.year, date.month, date.day);
  final ago = today.difference(day).inDays;
  if (ago == 0) return 'today';
  if (ago == 1) return 'yesterday';
  final dayMonth = '${date.day} ${months[date.month - 1].substring(0, 3)}';
  return date.year == now.year ? dayMonth : '$dayMonth ${date.year}';
}

/// The rows of every notebook, and the chats that touched none.
List<LibraryRow> shelfRows(ShelfContents shelf, {required DateTime now}) =>
    <LibraryRow>[
      for (final (:notebook, :counts) in shelf.notebooks)
        LibraryRow(
          kind: LibraryRowKind.notebook,
          key: notebook.id,
          title: notebook.title,
          detail: counts.words,
          node: notebook,
        ),
      if (shelf.looseChats.isNotEmpty) ...<LibraryRow>[
        const LibraryRow(
          kind: LibraryRowKind.heading,
          key: 'loose chats',
          title: 'Chats with no notebook',
        ),
        for (final chat in shelf.looseChats)
          _chatRow(ChatWork(chat), key: chat.id, depth: 0, now: now),
      ],
    ];

/// The rows of [contents]: its sections — those in [unfolded] with their pages,
/// files, chats and sections beneath — and the chats about the whole of it.
List<LibraryRow> notebookRows(
  NotebookContents contents, {
  required Set<String> unfolded,
  required DateTime now,
}) {
  final notebook = contents.notebook;
  final rows = <LibraryRow>[];
  String day(int at) =>
      shortDay(DateTime.fromMillisecondsSinceEpoch(at), now: now);
  // The depth of a section folded, what lies deeper after it being in it.
  int? folded;
  for (final (index, each) in contents.sections.indexed) {
    if (folded != null && each.depth > folded) continue;
    folded = null;
    final section = each.section;
    final within = contents.sections.elementAtOrNull(index + 1);
    final holds =
        each.pages.isNotEmpty ||
        each.files.isNotEmpty ||
        each.chats.isNotEmpty ||
        (within != null && within.depth > each.depth);
    final open = holds && unfolded.contains(section.id);
    rows.add(
      LibraryRow(
        kind: LibraryRowKind.section,
        key: section.id,
        title: section.title,
        depth: each.depth,
        // With what lies in the sections in it.
        detail: contents.within(index).short,
        unfolded: holds ? open : null,
        node: section,
      ),
    );
    if (!open) {
      folded = each.depth;
      continue;
    }
    final inner = each.depth + 1;
    rows.addAll(<LibraryRow>[
      for (final (:page, :depth) in each.pages)
        LibraryRow(
          kind: LibraryRowKind.page,
          key: page.id,
          title: page.title,
          depth: inner + depth,
          detail: day(page.createdAt),
          node: page,
        ),
      for (final file in each.files)
        LibraryRow(
          kind: LibraryRowKind.file,
          key: file.id,
          title: file.title,
          depth: inner,
          detail: day(file.contents.at),
          node: file,
        ),
      for (final work in each.chats)
        _chatRow(
          work,
          key: '${section.id}/${work.chat.id}',
          depth: inner,
          now: now,
        ),
    ]);
  }
  final whole = contents.wholeNotebookChats;
  if (whole.isNotEmpty) {
    rows.add(_heading(notebook.id, 'Chats about the whole notebook', 0));
    for (final work in whole) {
      rows.add(
        _chatRow(
          work,
          key: '${notebook.id}/${work.chat.id}',
          depth: 0,
          now: now,
        ),
      );
    }
  }
  return rows;
}

LibraryRow _heading(String under, String title, int depth) => LibraryRow(
  kind: LibraryRowKind.heading,
  key: '$under:$title',
  title: title,
  depth: depth,
);

LibraryRow _chatRow(
  ChatWork work, {
  required String key,
  required int depth,
  required DateTime now,
}) => LibraryRow(
  kind: LibraryRowKind.chat,
  key: key,
  title: work.chat.title,
  depth: depth,
  mark: work.summary,
  detail: shortDay(
    DateTime.fromMillisecondsSinceEpoch(work.chat.updatedAt),
    now: now,
  ),
  chat: work.chat,
);
