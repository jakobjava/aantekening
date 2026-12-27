/// The library's table of contents as rows (ADR 63): worked out from what
/// it lists, which sections are unfolded, and what it is narrowed to.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/foundation.dart';

import '../look/dates.dart';
import '../look/thing.dart';
import 'library_contents.dart';

/// What a row of the contents is.
enum LibraryRowKind {
  /// A notebook: the one open, at the top, or one of all of them.
  notebook,

  /// A section of the notebook open.
  section,

  /// A head over a run of rows — "Chats about the whole notebook" — which the
  /// cursor passes over.
  heading,

  page,
  file,
  chat,
}

/// What the contents are narrowed to: one kind of thing, or all.
enum LibraryKinds {
  all('All'),
  pages('Pages'),
  files('Files'),
  chats('Chats');

  const LibraryKinds(this.label);

  final String label;

  bool get showsPages => this == all || this == pages;
  bool get showsFiles => this == all || this == files;
  bool get showsChats => this == all || this == chats;
}

/// One row of the contents.
@immutable
class LibraryRow {
  const LibraryRow({
    required this.kind,
    required this.key,
    required this.title,
    this.depth = 0,
    this.isOpen = false,
    this.detail = '',
    this.mark = '',
    this.unfolded,
    this.node,
    this.chat,
    this.sectionId,
  });

  final LibraryRowKind kind;

  /// Tells it apart from every other row, the cursor kept on it by this:
  /// the id of what it is, or of its head's section and what it heads.
  final String key;
  final String title;

  /// How far it is set in: 0 for a section of the notebook's own.
  final int depth;

  /// Whether it is the notebook open, over what is in it.
  final bool isOpen;

  /// What is set at the right: a date, a time, how many things it holds.
  final String detail;

  /// What is set after the title, more quietly: what a chat did.
  final String mark;

  /// For a section or a page with chats: whether what is in it shows; null
  /// for a row that holds nothing to show.
  final bool? unfolded;

  /// The notebook, section, page or file it is.
  final TreeNode? node;

  /// The chat it is.
  final ChatRef? chat;

  /// The section it is in, or is, for a row of the notebook open.
  final String? sectionId;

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

/// What the rows are narrowed to: a kind of thing, and the words typed
/// with the things whose text holds them.
typedef LibraryFilter = ({
  LibraryKinds kinds,
  String query,
  Set<String> matches,
});

const LibraryFilter noFilter = (
  kinds: LibraryKinds.all,
  query: '',
  matches: <String>{},
);

bool _matches(LibraryFilter filter, String id, String title) {
  final query = filter.query.trim().toLowerCase();
  if (query.isEmpty) return true;
  return filter.matches.contains(id) || title.toLowerCase().contains(query);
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
List<LibraryRow> shelfRows(
  ShelfContents shelf, {
  LibraryFilter filter = noFilter,
  required DateTime now,
}) {
  final query = filter.query.trim().isNotEmpty;
  final rows = <LibraryRow>[
    for (final (:notebook, :counts) in shelf.notebooks)
      if (!query || _matches(filter, notebook.id, notebook.title))
        LibraryRow(
          kind: LibraryRowKind.notebook,
          key: notebook.id,
          title: notebook.title,
          detail: counts.words,
          node: notebook,
        ),
  ];
  if (filter.kinds.showsChats) {
    final chats = <ChatRef>[
      for (final chat in shelf.looseChats)
        if (_matches(filter, chat.id, chat.title)) chat,
    ];
    if (chats.isNotEmpty) {
      rows.add(
        const LibraryRow(
          kind: LibraryRowKind.heading,
          key: 'loose chats',
          title: 'Chats with no notebook',
        ),
      );
      for (final chat in chats) {
        rows.add(_chatRow(ChatWork(chat), key: chat.id, depth: 0, now: now));
      }
    }
  }
  return rows;
}

/// The rows of [contents]: the notebook, its sections — those in
/// [unfolded] with their pages, files, chats and sections beneath — and the chats
/// about the whole of it. A page in [pagesWithChats] has the chats that
/// touched it beneath it. Narrowed by words, the sections holding what
/// has them are unfolded, and the rest go.
List<LibraryRow> notebookRows(
  NotebookContents contents, {
  required Set<String> unfolded,
  Set<String> pagesWithChats = const <String>{},
  LibraryFilter filter = noFilter,
  required DateTime now,
}) {
  final query = filter.query.trim().isNotEmpty;
  final kinds = filter.kinds;
  final notebook = contents.notebook;
  final rows = <LibraryRow>[
    LibraryRow(
      kind: LibraryRowKind.notebook,
      key: notebook.id,
      title: notebook.title,
      detail: contents.counts.words,
      node: notebook,
      isOpen: true,
    ),
  ];
  // The depth of a section folded, what lies deeper after it being in it.
  int? folded;
  for (final (index, each) in contents.sections.indexed) {
    if (folded != null && each.depth > folded) continue;
    folded = null;
    final section = each.section;
    final pages = <({PageRef page, int depth})>[
      if (kinds.showsPages)
        for (final entry in each.pages)
          if (_matches(filter, entry.page.id, entry.page.title)) entry,
    ];
    final files = <FileRef>[
      if (kinds.showsFiles)
        for (final file in each.files)
          if (_matches(filter, file.id, file.title)) file,
    ];
    final chats = <ChatWork>[
      if (kinds.showsChats)
        for (final work in each.chats)
          if (_matches(filter, work.chat.id, work.chat.title)) work,
    ];
    final within = contents.sections.elementAtOrNull(index + 1);
    final holds =
        pages.isNotEmpty ||
        files.isNotEmpty ||
        chats.isNotEmpty ||
        // The sections in it are gone through one by one while looking.
        (!query && within != null && within.depth > each.depth);
    if (query && !holds && !_matches(filter, section.id, section.title)) {
      continue;
    }
    final open = holds && (unfolded.contains(section.id) || query);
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
        sectionId: section.id,
      ),
    );
    if (!open) {
      if (!query) folded = each.depth;
      continue;
    }
    final inner = each.depth + 1;
    if (pages.isNotEmpty) {
      for (final (:page, :depth) in pages) {
        final about = <ChatWork>[
          for (final work in each.chats)
            if (work.chat.notes.all.contains(page.id))
              ChatWork.within(work.chat, <String>{page.id}),
        ];
        final shown = about.isNotEmpty && pagesWithChats.contains(page.id);
        rows.add(
          LibraryRow(
            kind: LibraryRowKind.page,
            key: page.id,
            title: page.title,
            depth: inner + depth,
            detail: shortDay(
              DateTime.fromMillisecondsSinceEpoch(page.createdAt),
              now: now,
            ),
            unfolded: about.isEmpty ? null : shown,
            node: page,
            sectionId: section.id,
          ),
        );
        if (shown) {
          for (final work in about) {
            rows.add(
              _chatRow(
                work,
                key: '${page.id}/${work.chat.id}',
                depth: inner + depth + 1,
                now: now,
                sectionId: section.id,
              ),
            );
          }
        }
      }
    }
    if (files.isNotEmpty) {
      for (final file in files) {
        rows.add(
          LibraryRow(
            kind: LibraryRowKind.file,
            key: file.id,
            title: file.title,
            depth: inner,
            detail: shortDay(
              DateTime.fromMillisecondsSinceEpoch(file.contents.at),
              now: now,
            ),
            node: file,
            sectionId: section.id,
          ),
        );
      }
    }
    if (chats.isNotEmpty) {
      for (final work in chats) {
        rows.add(
          _chatRow(
            work,
            key: '${section.id}/${work.chat.id}',
            depth: inner,
            now: now,
            sectionId: section.id,
          ),
        );
      }
    }
  }
  if (kinds.showsChats) {
    final whole = <ChatWork>[
      for (final work in contents.wholeNotebookChats)
        if (_matches(filter, work.chat.id, work.chat.title)) work,
    ];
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
  String? sectionId,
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
  sectionId: sectionId,
);
