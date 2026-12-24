/// The library on a phone (ADR 65): the notebooks and what is in them, what
/// happened lately, and looking for words — in rows a finger can press.
library;

import 'dart:async';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../files/section_files.dart';
import '../library/library_contents.dart';
import '../library/library_pane.dart' show unfoldedSectionsProvider;
import '../library/library_rows.dart';
import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/marks.dart';
import '../look/tones.dart';
import '../providers.dart';
import '../search/search_line.dart' show highlightedSnippet;
import '../search/search_session.dart';
import '../shell/library_actions.dart';
import '../shell/library_menu.dart';
import '../timeline/timeline.dart';
import 'reading.dart';

/// Every notebook, or what happened lately in them.
class ReadingShelfView extends ConsumerStatefulWidget {
  const ReadingShelfView({super.key});

  @override
  ConsumerState<ReadingShelfView> createState() => _ReadingShelfViewState();
}

class _ReadingShelfViewState extends ConsumerState<ReadingShelfView> {
  bool _recent = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      ReadingHead(
        children: <Widget>[
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: <Widget>[
                  ReadingWord(
                    'notebooks',
                    lit: !_recent,
                    onPressed: () => setState(() => _recent = false),
                  ),
                  ReadingWord(
                    'recent',
                    lit: _recent,
                    onPressed: () => setState(() => _recent = true),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      Expanded(child: _recent ? const _Recent() : const _Shelf()),
    ],
  );
}

class _Shelf extends ConsumerWidget {
  const _Shelf();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelf = ref.watch(shelfContentsProvider);
    final shown = shelf.value;
    if (shown == null) return _waiting(shelf);
    return _Rows(shelfRows(shown, now: DateTime.now()));
  }
}

/// The contents of notebook [id], its sections unfolded by a tap.
class ReadingNotebookView extends ConsumerWidget {
  const ReadingNotebookView(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contents = ref.watch(notebookContentsProvider(id));
    final shown = contents.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ReadingHead(
          children: <Widget>[
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ReadingWord(
                  'notebooks',
                  onPressed: () =>
                      ref.read(readingPlacesProvider.notifier).toLibrary(),
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                shown?.notebook.title ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: Lettering.body,
                  color: Chalk.bright,
                ),
              ),
            ),
          ],
        ),
        Expanded(
          child: shown == null
              ? contents.isLoading || contents.hasError
                    ? _waiting(contents)
                    : const EmptyMessage('This notebook is no longer there.')
              // The notebook's own row is the head above.
              : _Rows(
                  notebookRows(
                    shown,
                    unfolded: ref.watch(unfoldedSectionsProvider),
                    now: DateTime.now(),
                  ).skip(1).toList(),
                ),
        ),
      ],
    );
  }
}

Widget _waiting(AsyncValue<Object?> value) => value.hasError
    ? EmptyMessage('The notes could not be listed.', detail: '${value.error}')
    : const Loading();

/// The rows of the library's contents.
class _Rows extends ConsumerWidget {
  const _Rows(this.rows);

  final List<LibraryRow> rows;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (rows.isEmpty) return const EmptyMessage('There is nothing here yet.');
    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) => _row(context, ref, rows[index]),
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, LibraryRow row) {
    final inset = row.depth * 16.0;
    if (row.kind == LibraryRowKind.heading) {
      return Padding(
        padding: EdgeInsets.fromLTRB(16 + inset, 14, 16, 2),
        child: Text(row.title, style: Lettering.label()),
      );
    }
    final node = row.node;
    final chat = row.chat;
    final group =
        row.kind == LibraryRowKind.notebook ||
        row.kind == LibraryRowKind.section;
    return ReadingRow(
      inset: inset,
      numeral: row.numeral,
      title: node == null ? row.title : displayTitle(node),
      bright: group,
      // What a group holds, and what a chat did, are too long to set beside
      // its name.
      beneath: group ? row.detail : row.mark,
      detail: group ? '' : row.detail,
      unfolded: row.unfolded,
      onTap: () {
        if (chat != null) {
          ref.read(readingPlacesProvider.notifier).go(ReadingChat(chat.id));
          return;
        }
        switch (node) {
          case Notebook(:final id):
            ref.read(readingPlacesProvider.notifier).go(ReadingNotebook(id));
          case Section(:final id):
            ref.read(unfoldedSectionsProvider.notifier).toggle(id);
          case PageRef():
            _openPage(ref, node.id);
          case final FileRef file:
            unawaited(openSectionFile(context, ref, file));
          case _:
            break;
        }
      },
    );
  }
}

/// Opens page [id] from the library, where nothing is being looked for.
void _openPage(WidgetRef ref, String id) {
  ref.read(searchSessionProvider.notifier).clear();
  unawaited(ref.read(libraryActionsProvider).openPageId(id));
}

/// What happened lately, under the days it did.
class _Recent extends ConsumerWidget {
  const _Recent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(activityProvider);
    final lines = activity.value;
    if (lines == null) return _waiting(activity);
    if (lines.isEmpty) return const EmptyMessage('Nothing has happened yet.');
    final now = DateTime.now();
    final hours24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final headings = <String>[
      for (final line in lines) timelineHeading(line.at, now: now),
    ];
    return ListView.builder(
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final line = lines[index];
        final row = ReadingRow(
          title: line.ofPage ? pageTitleOrPlaceholder(line.title) : line.title,
          beneath: <String>[
            line.label,
            if (line.where.isNotEmpty) line.where,
          ].join(' · '),
          detail: timelineWhen(line.at, headings[index], hours24: hours24),
          onTap: switch (line) {
            Activity(kind: ActivityKind.binned) => null,
            Activity(:final page?) => () => _openPage(ref, page.id),
            Activity(:final file?) => () => unawaited(
              openSectionFile(context, ref, file),
            ),
            Activity(:final chat?) =>
              () => ref
                  .read(readingPlacesProvider.notifier)
                  .go(ReadingChat(chat.id)),
            _ => null,
          },
        );
        if (index > 0 && headings[index] == headings[index - 1]) return row;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 2),
              child: Text(headings[index], style: Lettering.label()),
            ),
            row,
          ],
        );
      },
    );
  }
}

/// The chats whose words hold what is looked for.
final _chatsFoundProvider = FutureProvider.autoDispose<List<ChatRef>>((
  ref,
) async {
  final query = ref.watch(searchQueryProvider).trim();
  if (query.isEmpty) return const <ChatRef>[];
  ref.watch(libraryRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  return store.chats.listChats(query: query);
});

/// Looking for words in the pages, files and chats.
class ReadingSearchView extends ConsumerStatefulWidget {
  const ReadingSearchView({super.key});

  @override
  ConsumerState<ReadingSearchView> createState() => _ReadingSearchViewState();
}

class _ReadingSearchViewState extends ConsumerState<ReadingSearchView> {
  late final TextEditingController _words = TextEditingController(
    text: ref.read(searchQueryProvider),
  );
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    _words.dispose();
    super.dispose();
  }

  void _typed(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 200), () => _look(text));
  }

  void _look(String text) {
    _typing?.cancel();
    ref.read(searchQueryProvider.notifier).set(text);
  }

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final query = ref.watch(searchQueryProvider).trim();
    final found = ref.watch(searchResultsProvider);
    final pages = found.value ?? const <SearchHit>[];
    final files = ref.watch(fileSearchProvider).value ?? const <FileHit>[];
    final chats = ref.watch(_chatsFoundProvider).value ?? const <ChatRef>[];
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
      child: Text(title, style: Lettering.label()),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          color: tones.lift,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: TextField(
            controller: _words,
            autofocus: _words.text.isEmpty,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: Lettering.line),
            decoration: const InputDecoration.collapsed(
              hintText: 'Look in the notes',
            ),
            onChanged: _typed,
            onSubmitted: _look,
          ),
        ),
        Expanded(
          child: query.isEmpty
              ? const SizedBox.shrink()
              : pages.isEmpty && files.isEmpty && chats.isEmpty
              ? found.isLoading
                    ? const Loading()
                    : const EmptyMessage('Nothing was found.')
              : ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: <Widget>[
                    if (pages.isNotEmpty) heading('pages'),
                    for (final hit in pages)
                      ReadingRow(
                        title: pageTitleOrPlaceholder(hit.title),
                        snippet: hit.snippet,
                        // What was looked for stays marked on the page.
                        onTap: () => unawaited(
                          ref
                              .read(libraryActionsProvider)
                              .openPageId(hit.pageId),
                        ),
                      ),
                    if (files.isNotEmpty) heading('files'),
                    for (final hit in files)
                      ReadingRow(
                        title: hit.file.title,
                        snippet: hit.snippet,
                        onTap: () =>
                            unawaited(openSectionFile(context, ref, hit.file)),
                      ),
                    if (chats.isNotEmpty) heading('chats'),
                    for (final chat in chats)
                      ReadingRow(
                        title: chat.title,
                        detail: shortDay(
                          DateTime.fromMillisecondsSinceEpoch(chat.updatedAt),
                          now: DateTime.now(),
                        ),
                        onTap: () => ref
                            .read(readingPlacesProvider.notifier)
                            .go(ReadingChat(chat.id)),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// A row to press with a finger: a name, over as many as two lines; what is
/// said about it beneath, or at the right.
class ReadingRow extends StatelessWidget {
  const ReadingRow({
    required this.title,
    required this.onTap,
    this.inset = 0,
    this.numeral = '',
    this.beneath = '',
    this.snippet = '',
    this.detail = '',
    this.bright = false,
    this.unfolded,
    super.key,
  });

  final String title;

  /// Null for a row of something that cannot be opened.
  final VoidCallback? onTap;

  /// How far it is set in.
  final double inset;
  final String numeral;
  final String beneath;

  /// Text it was found by, the words found marked, in place of [beneath].
  final String snippet;
  final String detail;

  /// Whether it is a notebook or a section, set brighter than what they
  /// hold.
  final bool bright;

  /// Whether what it holds shows; null if it holds nothing to show.
  final bool? unfolded;

  /// The least a finger is sure to hit.
  static const double height = 48;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final quiet = TextStyle(
      fontSize: Lettering.small,
      height: Lettering.smallHeight,
      color: tones.muted,
      fontFeatures: Lettering.lining,
    );
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: height),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16 + inset, 8, 16, 8),
          child: Row(
            // What is beside a name stands by its first line.
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              if (numeral.isNotEmpty)
                SizedBox(
                  width: 36,
                  child: Text(numeral, style: Lettering.label()),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: Lettering.body,
                        color: bright ? Chalk.bright : tones.text,
                      ),
                    ),
                    if (snippet.isNotEmpty)
                      Text.rich(
                        highlightedSnippet(snippet, tones),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: quiet,
                      )
                    else if (beneath.isNotEmpty)
                      Text(
                        beneath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: quiet,
                      ),
                  ],
                ),
              ),
              if (detail.isNotEmpty) ...<Widget>[
                const SizedBox(width: 12),
                Text(detail, style: quiet),
              ],
              if (unfolded case final open?) ...<Widget>[
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Mark(
                    open ? MarkShape.chevronDown : MarkShape.chevronRight,
                    size: 12,
                    color: tones.muted,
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

/// The line along the top of the library and of a chat.
class ReadingHead extends StatelessWidget {
  const ReadingHead({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: ReadingRow.height),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.tones.line)),
    ),
    child: Row(children: children),
  );
}

/// A word to press: where it leads, in small capitals.
class ReadingWord extends StatelessWidget {
  const ReadingWord(
    this.word, {
    required this.onPressed,
    this.lit = false,
    super.key,
  });

  final String word;
  final VoidCallback? onPressed;

  /// Whether it is where the person is.
  final bool lit;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onPressed,
    child: ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: ReadingRow.height,
        minWidth: ReadingRow.height,
      ),
      child: Center(
        widthFactor: 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            word,
            style: Lettering.heading(color: lit ? Chalk.bright : Chalk.dim),
          ),
        ),
      ),
    ),
  );
}
