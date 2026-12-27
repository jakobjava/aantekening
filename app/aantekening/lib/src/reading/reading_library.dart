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
import '../library/library_view.dart' show LibraryRowView;
import '../look/band.dart';
import '../look/controls.dart';
import '../look/cursor_list.dart';
import '../look/fields.dart';
import '../look/moving_rows.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import '../providers.dart';
import '../search/search_line.dart' show highlightedSnippet;
import '../search/search_session.dart';
import '../settings/about_settings.dart';
import '../shell/library_actions.dart';
import '../shell/library_menu.dart';
import '../timeline/timeline.dart';
import 'foot_panel.dart';
import 'reading.dart';

/// Every notebook.
class ReadingShelfView extends ConsumerWidget {
  const ReadingShelfView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelf = ref.watch(shelfContentsProvider);
    final shown = shelf.value;
    if (shown == null) return _waiting(shelf);
    return _Rows(
      shelfRows(shown, now: DateTime.now()),
      title: 'Notebooks',
      foot: ReadingRow(
        title: 'What the app is made with …',
        onTap: () => unawaited(_showMadeWith(context)),
      ),
    );
  }
}

/// Whose work the app is made with, and under which licences.
Future<void> _showMadeWith(BuildContext context) => showFootPanel<void>(
  context: context,
  title: 'What the app is made with',
  builder: (context) => <Widget>[
    SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.list(
        children: <Widget>[
          for (final paragraph in madeWith())
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(paragraph),
            ),
        ],
      ),
    ),
  ],
);

/// The contents of notebook [id], its sections unfolded by a tap.
class ReadingNotebookView extends ConsumerWidget {
  const ReadingNotebookView(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contents = ref.watch(notebookContentsProvider(id));
    final shown = contents.value;
    if (shown == null) {
      return contents.isLoading || contents.hasError
          ? _waiting(contents)
          : const EmptyMessage('This notebook is no longer there');
    }
    return _Rows(
      // The notebook's own row is the heading.
      notebookRows(
        shown,
        unfolded: ref.watch(unfoldedSectionsProvider),
        now: DateTime.now(),
      ).skip(1).toList(),
      title: shown.notebook.title,
      aside: shown.counts.words,
    );
  }
}

/// The name of the place one is at, over what is there, and at the right how
/// much that is.
class ReadingTitle extends StatelessWidget {
  const ReadingTitle(this.title, {this.aside = '', super.key});

  final String title;
  final String aside;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Lettering.title,
          ),
        ),
        if (aside.isNotEmpty)
          Text(
            aside,
            style: Lettering.aside.copyWith(fontSize: context.tones.small),
          ),
      ],
    ),
  );
}

/// A heading on a page of the phone, between its margins.
class ReadingHeading extends StatelessWidget {
  const ReadingHeading(this.title, {this.aside = '', super.key});

  final String title;
  final String aside;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Heading(title, aside: aside),
  );
}

Widget _waiting(AsyncValue<Object?> value) => value.hasError
    ? EmptyMessage('The notes could not be listed', detail: '${value.error}')
    : const Loading();

/// The rows of the library's contents.
class _Rows extends ConsumerWidget {
  const _Rows(this.rows, {required this.title, this.aside = '', this.foot});

  final List<LibraryRow> rows;

  /// Over them, and scrolled with them.
  final String title;
  final String aside;

  /// Under them, set off from the last.
  final Widget? foot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (rows.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ReadingTitle(title),
          const Expanded(child: EmptyMessage('There is nothing here yet')),
        ],
      );
    }
    final extent = CursorList.scaled(context, Sizes.touchRow);
    return MovingRows(
      keys: <String>[for (final row in rows) row.key],
      extent: extent,
      builder: (context, mover) => CustomScrollView(
        slivers: <Widget>[
          SliverToBoxAdapter(child: ReadingTitle(title, aside: aside)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            sliver: SliverFixedExtentList.builder(
              itemCount: rows.length,
              itemExtent: extent,
              itemBuilder: (context, index) {
                final row = rows[index];
                return mover(
                  index,
                  LibraryRowView(
                    row: row,
                    level: row.depth,
                    onTap: row.selectable
                        ? () => _open(context, ref, row)
                        : null,
                  ),
                );
              },
            ),
          ),
          if (foot case final foot?)
            SliverPadding(
              padding: const EdgeInsets.only(top: Sizes.partGap),
              sliver: SliverToBoxAdapter(child: foot),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: Sizes.partGap)),
        ],
      ),
    );
  }

  void _open(BuildContext context, WidgetRef ref, LibraryRow row) {
    if (row.chat case final chat?) {
      ref.read(readingPlacesProvider.notifier).go(ReadingChat(chat.id));
      return;
    }
    switch (row.node) {
      case Notebook(:final id):
        ref.read(readingPlacesProvider.notifier).go(ReadingNotebook(id));
      case Section(:final id):
        ref.read(unfoldedSectionsProvider.notifier).toggle(id);
      case final PageRef page:
        _openPage(ref, page.id);
      case final FileRef file:
        unawaited(openSectionFile(context, ref, file));
      case _:
        break;
    }
  }
}

/// Opens page [id] from the library, where nothing is being looked for.
void _openPage(WidgetRef ref, String id) {
  ref.read(searchSessionProvider.notifier).clear();
  unawaited(ref.read(libraryActionsProvider).openPageId(id));
}

/// What happened lately, under the days it did.
class ReadingRecentView extends ConsumerWidget {
  const ReadingRecentView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(activityProvider);
    final lines = activity.value;
    if (lines == null) return _waiting(activity);
    if (lines.isEmpty) return const EmptyMessage('Nothing has happened yet');
    final now = DateTime.now();
    final headings = <String>[
      for (final line in lines) timelineHeading(line.at, now: now),
    ];
    return ListView.builder(
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final line = lines[index];
        final row = ReadingRow(
          thing: line.thing,
          title: line.ofPage ? pageTitleOrPlaceholder(line.title) : line.title,
          beneath: <String>[
            line.label,
            if (line.where.isNotEmpty) line.where,
          ].join(', '),
          detail: timelineWhen(line.at, headings[index]),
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
            if (index == 0)
              const ReadingTitle('Recent')
            else
              const SizedBox(height: Sizes.groupGap),
            ReadingHeading(headings[index]),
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
    final query = ref.watch(searchQueryProvider).trim();
    final found = ref.watch(searchResultsProvider);
    final pages = found.value ?? const <SearchHit>[];
    final files = ref.watch(fileSearchProvider).value ?? const <FileHit>[];
    final chats = ref.watch(_chatsFoundProvider).value ?? const <ChatRef>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const ReadingTitle('Search'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TypeLine(
            label: 'Search the notes',
            controller: _words,
            autofocus: _words.text.isEmpty,
            action: TextInputAction.search,
            padding: 12,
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
                    : const EmptyMessage('Nothing found')
              : ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: <Widget>[
                    if (pages.isNotEmpty) const ReadingHeading('Pages'),
                    for (final hit in pages)
                      ReadingRow(
                        thing: Thing.page,
                        title: pageTitleOrPlaceholder(hit.title),
                        snippet: hit.snippet,
                        // What was looked for stays marked on the page.
                        onTap: () => unawaited(
                          ref
                              .read(libraryActionsProvider)
                              .openPageId(hit.pageId),
                        ),
                      ),
                    if (files.isNotEmpty) const ReadingHeading('Files'),
                    for (final hit in files)
                      ReadingRow(
                        thing: Thing.of(hit.file),
                        title: hit.file.title,
                        snippet: hit.snippet,
                        onTap: () =>
                            unawaited(openSectionFile(context, ref, hit.file)),
                      ),
                    if (chats.isNotEmpty) const ReadingHeading('Chats'),
                    for (final chat in chats)
                      ReadingRow(
                        thing: Thing.chat,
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

/// A row to press with a finger, outside the contents: a name, what is said
/// about it beneath, or at the right.
class ReadingRow extends StatelessWidget {
  const ReadingRow({
    required this.title,
    required this.onTap,
    this.thing,
    this.inset = 0,
    this.beneath = '',
    this.snippet = '',
    this.detail = '',
    super.key,
  });

  final String title;

  /// What it is, for its icon.
  final Thing? thing;

  /// Null for a row of something that cannot be opened.
  final VoidCallback? onTap;

  /// How far it is set in.
  final double inset;
  final String beneath;

  /// Text it was found by, the words found marked, in place of [beneath].
  final String snippet;
  final String detail;

  /// What a finger is sure to hit across the screen, and a row with a second
  /// line.
  static const double height = Sizes.touchRow;
  static const double twoLines = Sizes.touchTwoLines;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final quiet = TextStyle(
      fontSize: tones.small,
      height: Lettering.smallHeight,
      color: tones.muted,
      fontFeatures: Lettering.lining,
    );
    final second = beneath.isNotEmpty || snippet.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Band(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: second ? twoLines : height),
          child: Padding(
            padding: EdgeInsets.fromLTRB(10 + inset, 7, 10, 7),
            child: Row(
              // What is beside a name stands by its first line.
              crossAxisAlignment: second
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: <Widget>[
                if (thing case final thing?)
                  Padding(
                    padding: EdgeInsets.only(top: second ? 3 : 0),
                    child: ThingIcon(thing),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: tones.body,
                          height: Lettering.bodyHeight,
                          color: tones.text,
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
                  Padding(
                    padding: EdgeInsets.only(top: second ? 3 : 0),
                    child: Text(detail, style: quiet),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
