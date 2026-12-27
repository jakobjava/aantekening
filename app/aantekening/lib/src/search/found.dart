/// What a few words find: the pages that have them, the pages, sections and
/// notebooks named so, files, chats and commands.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/kept_chats.dart';
import '../commands/app_command.dart';
import '../commands/fuzzy.dart';
import '../commands/shortcuts.dart';
import '../graph/note_graph.dart';
import '../providers.dart';
import '../shell/library_menu.dart' show pageTitleOrPlaceholder;
import '../shell/recent_pages.dart';

/// Typed first, only commands are looked for.
const String commandSign = '>';

/// Something found, told from the rest by its [id].
sealed class Found {
  const Found();

  String get id;
}

/// A page: one the words are on, by where it is among those the search found,
/// or one named as was typed.
class FoundPage extends Found {
  const FoundPage({
    required this.pageId,
    required this.notebookId,
    required this.sectionId,
    required this.title,
    required this.section,
    this.hit,
    this.snippet = '',
  });

  final String pageId;
  final String notebookId;
  final String sectionId;
  final String title;

  /// Its section, by name.
  final String section;

  /// Which of the search's results it is, or null for one only named so.
  final int? hit;
  final String snippet;

  @override
  String get id => 'page $pageId';
}

/// A notebook or a section.
class FoundPlace extends Found {
  const FoundPlace(this.node, {required this.within});

  final GraphNode node;

  /// The notebook a section is in, by name.
  final String within;

  @override
  String get id => 'place ${node.id}';
}

/// A file of a section.
class FoundFile extends Found {
  const FoundFile(this.hit);

  final FileHit hit;

  @override
  String get id => 'file ${hit.file.id}';
}

/// A chat with an agent, its title or what was said having the words.
class FoundChat extends Found {
  const FoundChat(this.chat);

  final ChatRef chat;

  @override
  String get id => 'chat ${chat.id}';
}

/// A command, as it can be run just now.
class FoundCommand extends Found {
  const FoundCommand(this.command, this.action);

  final AppCommand command;
  final CommandAction action;

  @override
  String get id => 'command ${command.name}';
}

/// What [typed] finds, each kind the best first; [pagesFound] is how many pages
/// have the words, of which only the first are here.
class Findings {
  const Findings({
    this.pages = const <FoundPage>[],
    this.places = const <FoundPlace>[],
    this.files = const <FoundFile>[],
    this.chats = const <FoundChat>[],
    this.commands = const <FoundCommand>[],
    this.pagesFound = 0,
  });

  final List<FoundPage> pages;
  final List<FoundPlace> places;
  final List<FoundFile> files;
  final List<FoundChat> chats;
  final List<FoundCommand> commands;
  final int pagesFound;

  List<Found> get all => <Found>[
    ...pages,
    ...places,
    ...files,
    ...chats,
    ...commands,
  ];

  /// How many of each are offered at most; and how many pages lately opened
  /// before anything is typed.
  static const int _mostPages = 24;
  static const int _mostOthers = 5;
  static const int _lately = 6;

  /// How many pages found leave out those whose names only have the letters
  /// typed somewhere, in their order.
  static const int _enough = 4;

  /// What [typed] finds just now, the search having run for it.
  factory Findings.of(WidgetRef ref, String typed) {
    final words = typed.trim();
    if (words.startsWith(commandSign)) {
      final name = words.substring(commandSign.length).trim();
      return Findings(commands: _commands(ref, name, most: 100));
    }
    final graph = ref.watch(noteGraphProvider).value;
    String label(String? id) => id == null ? '' : graph?.node(id)?.label ?? '';
    final recent = ref.watch(recentPagesProvider);
    FoundPage named(GraphNode node) => FoundPage(
      pageId: node.id,
      notebookId: node.notebookId,
      sectionId: node.sectionId!,
      title: node.label,
      section: label(node.sectionId),
    );
    if (words.isEmpty) {
      return Findings(
        pages: <FoundPage>[
          for (final id in recent)
            if (graph?.node(id) case final node?) named(node),
        ].take(_lately).toList(),
      );
    }

    final hits = ref.watch(searchResultsProvider).value ?? const <SearchHit>[];
    final rank = <String, int>{
      for (final (index, id) in recent.indexed) id: recent.length - index,
    };
    // By name: those that have it as it was typed, and those that only have its
    // letters. Of names that match alike, one opened lately comes first.
    final plain = <(int, GraphNode)>[];
    final loose = <(int, GraphNode)>[];
    final lower = words.toLowerCase();
    for (final node in graph?.nodes ?? const <GraphNode>[]) {
      final score = fuzzyScore(words, node.label);
      if (score == null) continue;
      (node.label.toLowerCase().contains(lower) ? plain : loose).add((
        score + (rank[node.id] ?? 0) * 20,
        node,
      ));
    }
    for (final each in <List<(int, GraphNode)>>[plain, loose]) {
      each.sort((a, b) => b.$1.compareTo(a.$1));
    }
    Iterable<GraphNode> of(
      List<(int, GraphNode)> scored, {
      required bool pages,
    }) => scored
        .map((each) => each.$2)
        .where((node) => (node.kind == GraphNodeKind.page) == pages);

    final hitOf = <String, int>{
      for (final (index, hit) in hits.indexed) hit.pageId: index,
    };
    final pages = <String, FoundPage>{};
    void add(String pageId, FoundPage? page) {
      if (page != null) pages.putIfAbsent(pageId, () => page);
    }

    FoundPage? found(int index) {
      final hit = hits[index];
      final (notebookId, sectionId) = (hit.notebookId, hit.sectionId);
      if (notebookId == null || sectionId == null) return null;
      return FoundPage(
        pageId: hit.pageId,
        notebookId: notebookId,
        sectionId: sectionId,
        title: pageTitleOrPlaceholder(hit.title),
        section: label(sectionId),
        hit: index,
        snippet: hit.snippet,
      );
    }

    for (final node in of(plain, pages: true)) {
      final index = hitOf[node.id];
      add(node.id, index == null ? named(node) : found(index));
    }
    for (var i = 0; i < hits.length; i++) {
      add(hits[i].pageId, found(i));
    }
    if (pages.length < _enough) {
      for (final node in of(loose, pages: true).take(_mostOthers)) {
        add(node.id, named(node));
      }
    }
    final places = <GraphNode>[
      ...of(plain, pages: false),
      if (pages.length < _enough) ...of(loose, pages: false),
    ];
    return Findings(
      pages: pages.values.take(_mostPages).toList(),
      pagesFound: pages.length,
      places: <FoundPlace>[
        for (final node in places.take(_mostOthers))
          FoundPlace(
            node,
            within: node.kind == GraphNodeKind.section
                ? label(node.notebookId)
                : '',
          ),
      ],
      files: <FoundFile>[
        for (final hit
            in (ref.watch(fileSearchProvider).value ?? const <FileHit>[]).take(
              _mostOthers,
            ))
          FoundFile(hit),
      ],
      chats: <FoundChat>[
        for (final chat
            in (ref.watch(chatSearchProvider).value ?? const <ChatRef>[]).take(
              _mostOthers,
            ))
          FoundChat(chat),
      ],
      commands: _commands(ref, words, most: _mostOthers, plainly: true),
    );
  }

  /// The commands named [name]; [plainly], only those that have it as a word,
  /// or the beginning of one, so that a few letters do not bring up half of
  /// them among the pages.
  static List<FoundCommand> _commands(
    WidgetRef ref,
    String name, {
    required int most,
    bool plainly = false,
  }) {
    final handlers = ref.read(commandHandlersProvider);
    final wanted = SearchTerms.parse(name);
    final found = <(int, FoundCommand)>[];
    for (final command in AppCommand.values) {
      final action = handlers[command];
      if (action == null ||
          command == AppCommand.commands ||
          command == AppCommand.goTo ||
          command == AppCommand.search) {
        continue;
      }
      if (plainly &&
          (name.length < 2 ||
              wanted.terms.any(
                (term) =>
                    SearchTerms.parse(term.text)
                        .matchesIn(command.label)
                        .isEmpty,
              ))) {
        continue;
      }
      final score = name.isEmpty
          ? -found.length
          : fuzzyScore(name, command.label) ??
                fuzzyScore(name, '${command.group.label} ${command.label}');
      if (score == null) continue;
      found.add((score, FoundCommand(command, action)));
    }
    found.sort((a, b) => b.$1.compareTo(a.$1));
    return <FoundCommand>[for (final (_, each) in found.take(most)) each];
  }
}
