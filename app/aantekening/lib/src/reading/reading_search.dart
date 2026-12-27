/// Looking for words in the notes on a phone: the line to type in above the
/// keyboard, and over it what was found, each page as it looks there (ADR 72,
/// ADR 79).
library;

import 'dart:async';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../files/section_files.dart';
import '../layer/film.dart' show OnceSeen;
import '../layer/layer_pane.dart' show paneGap;
import '../library/library_rows.dart' show shortDay;
import '../look/controls.dart';
import '../look/fields.dart';
import '../look/line_icon.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../providers.dart';
import '../search/page_strip.dart';
import '../shell/library_actions.dart';
import '../shell/library_menu.dart';
import '../shell/recent_pages.dart';
import 'reading.dart';
import 'reading_library.dart' show openReadingPage;
import 'reading_rows.dart';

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
    return Padding(
      padding: readingMargin,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(child: query.isEmpty ? const _ReadLast() : _Found(query)),
          const SizedBox(height: paneGap),
          TypeLine(
            label: 'Search the notes',
            controller: _words,
            autofocus: _words.text.isEmpty,
            action: TextInputAction.search,
            padding: 13,
            leading: const LineIconView(LineIcon.find, size: Sizes.touchIcon),
            onChanged: _typed,
            onSubmitted: _look,
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// The pages read last, before anything is typed.
class _ReadLast extends ConsumerWidget {
  const _ReadLast();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(selectedPageProvider);
    final ids = <String>[
      for (final id in ref.watch(recentPagesProvider))
        if (id != open) id,
    ];
    if (ids.isEmpty) return const SizedBox.shrink();
    return ReadingList(
      title: 'Read last',
      onDrag: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: <Widget>[
        SliverList.builder(
          itemCount: ids.length,
          itemBuilder: (context, index) => _PageRead(ids[index]),
        ),
      ],
    );
  }
}

class _PageRead extends ConsumerWidget {
  const _PageRead(this.id);

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(pageProvider(id)).value;
    if (page == null || page.isDeleted) return const SizedBox.shrink();
    final section = ref.watch(sectionProvider(page.sectionId)).value;
    return ReadingRow(
      pictured: true,
      pageId: id,
      title: pageTitleOrPlaceholder(page.title),
      beneath: section?.title ?? '',
      onTap: () => openReadingPage(ref, id),
    );
  }
}

/// What was found: the pages, each with the piece of it the words are on, the
/// files, and the chats.
class _Found extends ConsumerWidget {
  const _Found(this.query);

  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final found = ref.watch(searchResultsProvider);
    final pages = found.value ?? const <SearchHit>[];
    final files = ref.watch(fileSearchProvider).value ?? const <FileHit>[];
    final chats = ref.watch(_chatsFoundProvider).value ?? const <ChatRef>[];
    final count = pages.length + files.length + chats.length;
    if (count == 0) {
      return SizedBox(
        height: 120,
        child: found.isLoading
            ? const Loading()
            : const EmptyMessage('Nothing found'),
      );
    }
    return ReadingList(
      title: 'Found',
      aside: '$count',
      onDrag: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: <Widget>[
        SliverList.builder(
          itemCount: pages.length,
          itemBuilder: (context, index) => _PageFound(pages[index], query),
        ),
        if (files.isNotEmpty) ...<Widget>[
          if (pages.isNotEmpty)
            const SliverToBoxAdapter(child: ReadingHeading('Files')),
          SliverList.builder(
            itemCount: files.length,
            itemBuilder: (context, index) => ReadingRow(
              thing: Thing.of(files[index].file),
              title: files[index].file.title,
              onTap: () =>
                  unawaited(openSectionFile(context, ref, files[index].file)),
            ),
          ),
        ],
        if (chats.isNotEmpty) ...<Widget>[
          if (pages.isNotEmpty || files.isNotEmpty)
            const SliverToBoxAdapter(child: ReadingHeading('Chats')),
          SliverList.builder(
            itemCount: chats.length,
            itemBuilder: (context, index) => ReadingRow(
              thing: Thing.chat,
              title: chats[index].title,
              detail: shortDay(
                DateTime.fromMillisecondsSinceEpoch(chats[index].updatedAt),
                now: DateTime.now(),
              ),
              onTap: () => ref
                  .read(readingPlacesProvider.notifier)
                  .go(ReadingChat(chats[index].id)),
            ),
          ),
        ],
      ],
    );
  }
}

class _PageFound extends ConsumerWidget {
  const _PageFound(this.hit, this.query);

  final SearchHit hit;
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sectionId = hit.sectionId;
    final section = sectionId == null
        ? null
        : ref.watch(sectionProvider(sectionId)).value;
    return ReadingRow(
      title: pageTitleOrPlaceholder(hit.title),
      detail: section?.title ?? '',
      strip: OnceSeen(
        builder: (_, {required seen}) => seen
            ? PageStrip(pageId: hit.pageId, words: query, snippet: hit.snippet)
            : const SizedBox.expand(),
      ),
      // What was looked for stays marked on the page.
      onTap: () =>
          unawaited(ref.read(libraryActionsProvider).openPageId(hit.pageId)),
    );
  }
}
