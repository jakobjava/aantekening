/// What the library lists (ADR 63): a notebook as a table of contents —
/// its sections, and in each its pages, its files and the chats that
/// worked there — and what happened in it recently; or all the notebooks.
library;

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/kept_chats.dart';
import '../look/thing.dart';
import '../providers.dart';
import '../timeline/timeline.dart';

/// What a chat did with a part of the notes: how many of its pages and
/// files it was given, read, made and changed.
@immutable
class ChatWork {
  const ChatWork(
    this.chat, {
    this.given = 0,
    this.read = 0,
    this.made = 0,
    this.changed = 0,
  });

  /// What [chat] did with those of [ids] it touched.
  factory ChatWork.within(ChatRef chat, Set<String> ids) {
    int count(List<String> touched) => touched.where(ids.contains).length;
    final notes = chat.notes;
    return ChatWork(
      chat,
      given: count(notes.given),
      read: count(notes.read),
      made: count(notes.made),
      changed: count(notes.edited),
    );
  }

  final ChatRef chat;
  final int given;
  final int read;
  final int made;
  final int changed;

  /// Whether it touched any of them.
  bool get touched => given + read + made + changed > 0;

  /// What it did, shortly: "read 2 · changed 1"; "asked about it" if it was
  /// only given it.
  String get summary {
    final done = <String>[
      if (read > 0) 'read $read',
      if (made > 0) 'made $made',
      if (changed > 0) 'changed $changed',
    ];
    if (done.isEmpty) return given > 0 ? 'asked about it' : '';
    return done.join(' · ');
  }
}

/// A section of a notebook as the library lists it: how deep it is, and
/// what is in it.
@immutable
class SectionContents {
  const SectionContents({
    required this.section,
    required this.depth,
    required this.pages,
    required this.files,
    required this.chats,
  });

  final Section section;

  /// How deeply it is nested: 0 for one of the notebook's own.
  final int depth;

  /// Its pages in reading order, each with how deeply it is nested.
  final List<({PageRef page, int depth})> pages;
  final List<FileRef> files;

  /// The chats that read, made or changed something in it, the latest
  /// first.
  final List<ChatWork> chats;

  /// How many pages, files and chats lie directly in it.
  Counts get counts => Counts.of(<SectionContents>[this]);
}

/// How many pages, files and chats something holds.
@immutable
class Counts {
  const Counts({this.pages = 0, this.files = 0, this.chats = 0});

  /// What [sections] hold together, a chat that worked in two counted once,
  /// with those [beside] them.
  factory Counts.of(
    Iterable<SectionContents> sections, {
    Iterable<ChatWork> beside = const <ChatWork>[],
  }) => Counts(
    pages: sections.fold(0, (sum, each) => sum + each.pages.length),
    files: sections.fold(0, (sum, each) => sum + each.files.length),
    chats: <String>{
      for (final section in sections)
        for (final work in section.chats) work.chat.id,
      for (final work in beside) work.chat.id,
    }.length,
  );

  final int pages;
  final int files;
  final int chats;

  /// "9 pages, 2 files, 5 chats", without those there are none of.
  String get words => <String>[
    for (final (count, one) in <(int, String)>[
      (pages, 'page'),
      (files, 'file'),
      (chats, 'chat'),
    ])
      if (count > 0) '$count ${count == 1 ? one : '${one}s'}',
  ].join(', ');

  /// The number of pages alone, or in words what it holds without any.
  String get short => pages > 0 ? '$pages' : words;

  @override
  bool operator ==(Object other) =>
      other is Counts &&
      other.pages == pages &&
      other.files == files &&
      other.chats == chats;

  @override
  int get hashCode => Object.hash(pages, files, chats);
}

/// What happened, as a line of the library's history says it.
enum ActivityKind {
  pageMade('new page'),
  pageEdited('edited'),
  fileAdded('new file'),
  fileReplaced('new version'),
  chat('chat'),
  agentMade('made by'),
  agentChanged('changed by'),
  binned('binned');

  const ActivityKind(this.label);

  /// What the line is marked with.
  final String label;
}

/// A line of the library's history: something that happened to a page,
/// a file or a chat in any notebook, when, and where.
@immutable
class Activity {
  const Activity({
    required this.kind,
    required this.id,
    required this.title,
    required this.at,
    this.where = '',
    this.by = '',
    this.tags = const <String>[],
    this.page,
    this.file,
    this.chat,
  });

  final ActivityKind kind;

  /// The id of what it happened to.
  final String id;
  final String title;
  final DateTime at;

  /// Its notebook and section, by name: "Physics › Optics".
  final String where;

  /// The agent it was done by, for what an agent did.
  final String by;

  /// A page's tags, by which the history is narrowed.
  final List<String> tags;

  final PageRef? page;
  final FileRef? file;
  final ChatRef? chat;

  /// Tells it apart from every other line, the same thing having happened
  /// to one page more than once.
  String get key => '${kind.name}:$id:${at.millisecondsSinceEpoch}';

  /// What it is marked with: "changed by Claude Code".
  String get label => by.isEmpty ? kind.label : '${kind.label} $by';

  /// Whether it happened to a page.
  bool get ofPage => page != null;

  /// Whether it is a page with the tag [tag], told apart without regard to
  /// case.
  bool has(String tag) {
    final wanted = tag.toLowerCase();
    return tags.any((each) => each.toLowerCase() == wanted);
  }

  /// What it happened to, for its icon.
  Thing get thing => chat != null
      ? Thing.chat
      : file != null
      ? Thing.of(file!)
      : Thing.page;
}

/// A notebook as the library lists it.
@immutable
class NotebookContents {
  const NotebookContents({
    required this.notebook,
    required this.sections,
    required this.wholeNotebookChats,
  });

  final Notebook notebook;

  /// Its sections in reading order, each followed by those beneath it.
  final List<SectionContents> sections;

  /// The chats that touched the notebook but none of its sections' pages
  /// or files.
  final List<ChatWork> wholeNotebookChats;

  /// What it holds, chats counted once.
  Counts get counts => Counts.of(sections, beside: wholeNotebookChats);

  /// What the section at [index] holds, with what lies in the sections in it.
  Counts within(int index) => Counts.of(<SectionContents>[
    sections[index],
    ...sections
        .skip(index + 1)
        .takeWhile((each) => each.depth > sections[index].depth),
  ]);
}

/// One notebook as the list of all of them shows it.
typedef NotebookSummary = ({Notebook notebook, Counts counts});

/// All the notebooks, as the library lists them above any one.
@immutable
class ShelfContents {
  const ShelfContents({required this.notebooks, required this.looseChats});

  final List<NotebookSummary> notebooks;

  /// The chats that touched no notebook.
  final List<ChatRef> looseChats;
}

/// A notebook as the library lists it, by its id; null if it is gone.
final notebookContentsProvider = FutureProvider.autoDispose
    .family<NotebookContents?, String>((ref, notebookId) async {
      ref
        ..watch(libraryRevisionProvider)
        ..watch(chatsRevisionProvider);
      final store = await ref.watch(storeProvider.future);
      final notebook = await store.library.findNotebook(notebookId);
      if (notebook == null || notebook.isDeleted) return null;
      final tree = await ref.watch(sectionTreeProvider(notebookId).future);

      final listed =
          <
            ({
              Section section,
              int depth,
              List<({PageRef page, int depth})> pages,
              List<FileRef> files,
            })
          >[];
      for (final entry in tree.walk()) {
        final pages = await ref.watch(pageTreeProvider(entry.id).future);
        listed.add((
          section: entry.item,
          depth: entry.depth,
          pages: <({PageRef page, int depth})>[
            for (final page in pages.walk())
              (page: page.item, depth: page.depth),
          ],
          files: await ref.watch(sectionFilesProvider(entry.id).future),
        ));
      }

      // Each section's own ids: itself, its pages and its files.
      final owned = <String, Set<String>>{
        for (final each in listed)
          each.section.id: <String>{
            each.section.id,
            for (final page in each.pages) page.page.id,
            for (final file in each.files) file.id,
          },
      };
      final chats = await store.chats.chatsAbout(<String>[
        notebookId,
        for (final ids in owned.values) ...ids,
      ]);

      final inSections = <String>{};
      final sections = <SectionContents>[
        for (final each in listed)
          SectionContents(
            section: each.section,
            depth: each.depth,
            pages: each.pages,
            files: each.files,
            chats: <ChatWork>[
              for (final chat in chats)
                if (ChatWork.within(chat, owned[each.section.id]!)
                    case final work when work.touched) ...<ChatWork>[work],
            ],
          ),
      ];
      for (final section in sections) {
        for (final work in section.chats) {
          inSections.add(work.chat.id);
        }
      }

      return NotebookContents(
        notebook: notebook,
        sections: sections,
        wholeNotebookChats: <ChatWork>[
          for (final chat in chats)
            if (!inSections.contains(chat.id))
              ChatWork.within(chat, <String>{notebookId}),
        ],
      );
    });

/// All the notebooks as the library lists them, with the chats that
/// touched none.
final shelfContentsProvider = FutureProvider.autoDispose<ShelfContents>((
  ref,
) async {
  ref
    ..watch(libraryRevisionProvider)
    ..watch(chatsRevisionProvider);
  final notebooks = await ref.watch(notebooksProvider.future);
  final timeline = await ref.watch(timelineProvider.future);
  final store = await ref.watch(storeProvider.future);
  final chats = await store.chats.listChats();
  final chatNotebooks = await store.chats.chatNotebooks();
  final files = await store.files.listAllFiles();

  final sectionNotebook = <String, String>{};
  for (final notebook in notebooks) {
    for (final section in await store.library.listAllSections(notebook.id)) {
      sectionNotebook[section.id] = notebook.id;
    }
  }
  final pages = <String, int>{};
  for (final entry in timeline) {
    pages.update(entry.notebookId, (count) => count + 1, ifAbsent: () => 1);
  }
  final fileCounts = <String, int>{};
  for (final file in files) {
    if (sectionNotebook[file.sectionId] case final notebook?) {
      fileCounts.update(notebook, (count) => count + 1, ifAbsent: () => 1);
    }
  }
  final chatCounts = <String, int>{};
  for (final touched in chatNotebooks.values) {
    for (final notebook in touched) {
      chatCounts.update(notebook, (count) => count + 1, ifAbsent: () => 1);
    }
  }

  return ShelfContents(
    notebooks: <NotebookSummary>[
      for (final notebook in notebooks)
        (
          notebook: notebook,
          counts: Counts(
            pages: pages[notebook.id] ?? 0,
            files: fileCounts[notebook.id] ?? 0,
            chats: chatCounts[notebook.id] ?? 0,
          ),
        ),
    ],
    looseChats: <ChatRef>[
      for (final chat in chats)
        if (chatNotebooks[chat.id]?.isEmpty ?? true) chat,
    ],
  );
});

/// How many lines the history keeps: the latest, what happened longer ago
/// than them being in the contents still.
const int historyLength = 400;

/// Everything that happened in every notebook — pages made and edited,
/// files put in and given new contents, chats talked in and what their
/// agents made and changed, what went into the bin — the latest first.
final activityProvider = FutureProvider.autoDispose<List<Activity>>((
  ref,
) async {
  ref
    ..watch(libraryRevisionProvider)
    ..watch(pageContentsRevisionProvider)
    ..watch(chatsRevisionProvider);
  final timeline = await ref.watch(timelineProvider.future);
  final store = await ref.watch(storeProvider.future);
  final notebooks = await ref.watch(notebooksProvider.future);
  final chats = await store.chats.listChats();
  final files = await store.files.listAllFiles();
  final binned = await store.bin.list();

  final where = <String, String>{};
  for (final notebook in notebooks) {
    for (final section in await store.library.listAllSections(notebook.id)) {
      where[section.id] = '${notebook.title} › ${section.title}';
    }
  }
  final pages = <String, TimelineEntry>{
    for (final entry in timeline) entry.page.id: entry,
  };
  final filesById = <String, FileRef>{for (final file in files) file.id: file};
  DateTime at(int time) => DateTime.fromMillisecondsSinceEpoch(time);

  /// What [chat]'s agent did to [id], as a line, if it is a page or a file
  /// still there.
  Activity? agentDid(ActivityKind kind, ChatRef chat, String id) {
    final agent = AgentKind.values.asNameMap()[chat.agent]?.label ?? chat.agent;
    if (pages[id] case final entry?) {
      return Activity(
        kind: kind,
        id: id,
        title: entry.page.title,
        at: at(chat.updatedAt),
        where: entry.where,
        by: agent,
        tags: entry.tags,
        page: entry.page,
        chat: chat,
      );
    }
    if (filesById[id] case final file?) {
      return Activity(
        kind: kind,
        id: id,
        title: file.title,
        at: at(chat.updatedAt),
        where: where[file.sectionId] ?? '',
        by: agent,
        file: file,
        chat: chat,
      );
    }
    return null;
  }

  final lines =
      <Activity>[
        for (final entry in timeline) ...<Activity>[
          Activity(
            kind: ActivityKind.pageMade,
            id: entry.page.id,
            title: entry.page.title,
            at: at(entry.page.createdAt),
            where: entry.where,
            tags: entry.tags,
            page: entry.page,
          ),
          // Edited, rather than only made: changed a while after.
          if (entry.page.updatedAt - entry.page.createdAt > _whileAfter)
            Activity(
              kind: ActivityKind.pageEdited,
              id: entry.page.id,
              title: entry.page.title,
              at: at(entry.page.updatedAt),
              where: entry.where,
              tags: entry.tags,
              page: entry.page,
            ),
        ],
        for (final file in files)
          if (where[file.sectionId] case final place?)
            ...() {
              final held = <FileContents>[...file.earlier, file.contents]
                ..sort((a, b) => a.at.compareTo(b.at));
              return <Activity>[
                for (final (index, contents) in held.indexed)
                  Activity(
                    kind: index == 0
                        ? ActivityKind.fileAdded
                        : ActivityKind.fileReplaced,
                    id: file.id,
                    title: file.title,
                    at: at(contents.at),
                    where: place,
                    by: contents.by ?? '',
                    file: file,
                  ),
              ];
            }(),
        for (final chat in chats) ...<Activity>[
          Activity(
            kind: ActivityKind.chat,
            id: chat.id,
            title: chat.title,
            at: at(chat.updatedAt),
            by: AgentKind.values.asNameMap()[chat.agent]?.label ?? '',
            chat: chat,
          ),
          for (final id in chat.notes.made)
            ?agentDid(ActivityKind.agentMade, chat, id),
          for (final id in chat.notes.edited)
            if (!chat.notes.made.contains(id))
              ?agentDid(ActivityKind.agentChanged, chat, id),
        ],
        for (final entry in binned)
          Activity(
            kind: ActivityKind.binned,
            id: entry.id,
            title: entry.title,
            at: at(entry.deletedAt),
            where: entry.place.join(' › '),
          ),
      ]..sort((a, b) {
        final byTime = b.at.compareTo(a.at);
        return byTime != 0 ? byTime : b.key.compareTo(a.key);
      });
  return lines.take(historyLength).toList();
});

/// How long after a page was made a change to it is an edit of its own in
/// the history: a minute.
const int _whileAfter = 60 * 1000;

/// The pages and files whose text holds [query], by id, in [notebookId] or
/// in every notebook; and the chats whose words do.
final libraryMatchesProvider = FutureProvider.autoDispose
    .family<Set<String>, ({String query, String? notebookId})>((
      ref,
      wanted,
    ) async {
      final query = wanted.query.trim();
      if (query.isEmpty) return const <String>{};
      ref
        ..watch(libraryRevisionProvider)
        ..watch(chatsRevisionProvider);
      final store = await ref.watch(storeProvider.future);
      final pages = await store.search.search(
        query,
        limit: 500,
        notebookId: wanted.notebookId,
      );
      final files = await store.files.search(query, limit: 200);
      final chats = await store.chats.listChats(query: query);
      return <String>{
        for (final hit in pages) hit.pageId,
        for (final hit in files) hit.file.id,
        for (final chat in chats) chat.id,
      };
    });
