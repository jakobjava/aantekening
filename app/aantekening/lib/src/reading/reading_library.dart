/// The ways to the notes on a phone, as its layer shows them (ADR 79): what was
/// written lately, the notebooks and what is in them, and what happened.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../files/page_picture.dart';
import '../files/section_files.dart';
import '../layer/layer_pane.dart';
import '../library/library_contents.dart';
import '../library/library_rows.dart';
import '../library/library_view.dart';
import '../library/unfolded.dart';
import '../look/band.dart';
import '../look/controls.dart';
import '../look/cursor_list.dart';
import '../look/here.dart';
import '../look/line_icon.dart';
import '../look/moving_rows.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import '../providers.dart';
import '../search/search_session.dart';
import '../settings/about_settings.dart';
import '../shell/library_actions.dart';
import '../shell/library_menu.dart';
import '../shell/tabs.dart';
import '../timeline/timeline.dart';
import 'foot_panel.dart';
import 'reading.dart';
import 'reading_rows.dart';

/// Opens page [id] from the layer, where nothing is being looked for.
void openReadingPage(WidgetRef ref, String id) {
  ref.read(searchSessionProvider.notifier).clear();
  unawaited(ref.read(libraryActionsProvider).openPageId(id));
}

// ── The way to everything ───────────────────────────────────────────────────

/// What was written lately, every notebook, and looking for words, by the
/// thumb. All three are in view however much there is: it goes on to the side,
/// up and down being the layer's own.
class ReadingShelfView extends ConsumerWidget {
  const ReadingShelfView({super.key});

  /// How many of the pages written lately are there.
  static const int _lately = 12;

  /// From how wide the notebooks are beside what was written lately; and how
  /// much of a height they need, which that gives up its pictures for.
  static const double _wide = 640;
  static const double _least = 150;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelf = ref.watch(shelfContentsProvider);
    final shown = shelf.value;
    if (shown == null) return waitingFor(context, shelf.error);
    final lately = ref.watch(latelyProvider).take(_lately).toList();
    final places = ref.read(readingPlacesProvider.notifier);
    final pages = shown.notebooks.fold(
      0,
      (sum, each) => sum + each.counts.pages,
    );
    final notebooks = LayerPane(
      title: 'Notebooks',
      aside: pages == 1 ? '1 page' : '$pages pages',
      shrinks: true,
      padding: EdgeInsets.zero,
      child: _Notebooks(shown),
    );
    LayerPane recent({required bool pictured}) => LayerPane(
      title: 'Recent',
      onHead: () => places.go(const ReadingRecent()),
      padding: EdgeInsets.zero,
      child: pictured ? _Lately(lately) : const SizedBox.shrink(),
    );
    return Padding(
      padding: readingMargin,
      child: LayoutBuilder(
        builder: (context, room) {
          // The field and the heads of both panes, with what is between them.
          final rest =
              Sizes.touch + 4 + 2 * (LayerPane.touchHead + paneGap) + 10;
          final beside = room.maxWidth >= _wide;
          final pictured =
              beside ||
              room.maxHeight - rest - _Lately.tallOf(context, lately) >=
                  CursorList.scaled(context, _least);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (lately.isEmpty)
                Flexible(child: notebooks)
              else if (beside)
                Flexible(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(child: recent(pictured: true)),
                      const SizedBox(width: paneGap),
                      Expanded(child: notebooks),
                    ],
                  ),
                )
              else ...<Widget>[
                recent(pictured: pictured),
                const SizedBox(height: paneGap),
                Flexible(child: notebooks),
              ],
              const SizedBox(height: paneGap),
              _Find(onTap: () => places.go(const ReadingSearch())),
              const SizedBox(height: 4),
            ],
          );
        },
      ),
    );
  }
}

/// The pages written on last, side by side, each drawn small over its name.
class _Lately extends ConsumerWidget {
  const _Lately(this.entries);

  final List<TimelineEntry> entries;

  /// How wide each is, and how tall it is drawn.
  static const double _wide = 126;
  static const double _tall = 80;

  static const TextStyle _name = TextStyle(
    fontSize: Lettering.touchSmall,
    height: 20 / Lettering.touchSmall,
    color: Palette.text,
  );

  /// How tall [entries] are side by side.
  static double tallOf(BuildContext context, List<TimelineEntry> entries) =>
      _tall + 25 + CursorList.scaled(context, 20.0 * _lines(context, entries));

  /// How many lines the longest of their names takes: one or two.
  static int _lines(BuildContext context, List<TimelineEntry> entries) {
    final words = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    try {
      for (final entry in entries) {
        words
          ..text = TextSpan(
            text: entry.page.title,
            style: DefaultTextStyle.of(context).style.merge(_name),
          )
          ..layout(maxWidth: _wide);
        if (words.didExceedMaxLines) return 2;
      }
      return 1;
    } finally {
      words.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox(
    height: tallOf(context, entries),
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(6),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(width: 2),
      itemBuilder: (context, index) {
        final page = entries[index].page;
        return Band(
          onTap: () => openReadingPage(ref, page.id),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: SizedBox(
              width: _wide,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(height: _tall, child: PagePicture(page.id)),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Text(
                      pageTitleOrPlaceholder(page.title),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _name,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Every notebook as a card, and after them the chats that are in none and what
/// the app is made with: under each other and then on to the side, opened where
/// the notebook being read in is.
class _Notebooks extends ConsumerStatefulWidget {
  const _Notebooks(this.shelf);

  final ShelfContents shelf;

  @override
  ConsumerState<_Notebooks> createState() => _NotebooksState();
}

class _NotebooksState extends ConsumerState<_Notebooks> {
  /// How many are under each other at most, and how far apart they are.
  static const int _most = 4;
  static const double _gap = 5;

  /// How many columns are in view where there are more: some of the next is, for
  /// it to be seen that they go on.
  static const double _seen = 2.15;

  final GlobalKey _here = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_here.currentContext case final here?) {
        unawaited(Scrollable.ensureVisible(here, alignment: 0.5));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final here = ref.watch(selectedNotebookProvider);
    final reads = ref.watch(tabsProvider.select((tabs) => tabs.notes.pageId));
    final places = ref.read(readingPlacesProvider.notifier);
    final loose = widget.shelf.looseChats.length;
    if (widget.shelf.notebooks.isEmpty && loose == 0) {
      return const EmptyMessage('There is nothing here yet');
    }
    final cards = <Widget>[
      for (final (:notebook, :counts) in widget.shelf.notebooks)
        _Card(
          key: reads != null && notebook.id == here ? _here : null,
          sign: NotebookSign(notebookColour(notebook), size: 14),
          colour: Here.seen(notebookColour(notebook)),
          title: notebook.title.isEmpty ? 'Untitled' : notebook.title,
          beneath: switch (counts.pages) {
            0 => counts.words.isEmpty ? 'empty' : counts.words,
            1 => '1 page',
            final pages => '$pages pages',
          },
          here: reads != null && notebook.id == here,
          onTap: () => places.go(ReadingNotebook(notebook.id)),
        ),
      if (loose > 0)
        _Card(
          sign: const ThingIcon(Thing.chat),
          title: 'Other chats',
          beneath: loose == 1 ? '1 chat' : '$loose chats',
          onTap: () => places.go(const ReadingLooseChats()),
        ),
      _Card(
        sign: const LineIconView(LineIcon.about, colour: Palette.quiet),
        title: 'About',
        beneath: 'What it is made with',
        onTap: () => unawaited(_showMadeWith(context)),
      ),
    ];
    final tall = _Card.tallOf(context);
    return LayoutBuilder(
      builder: (context, room) {
        final fit = ((room.maxHeight - _gap) / (tall + _gap)).floor();
        final rows = math.min((cards.length / 2).ceil(), fit.clamp(1, _most));
        final columns = (cards.length / rows).ceil();
        final wide = columns <= 2
            ? (room.maxWidth - 3 * _gap) / 2
            : (room.maxWidth - 3 * _gap) / _seen;
        return SingleChildScrollView(
          key: const ValueKey<String>('notebooks'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(_gap),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _gap,
            children: <Widget>[
              for (var column = 0; column < columns; column++)
                SizedBox(
                  width: wide,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: _gap,
                    children: <Widget>[
                      for (final card in cards.skip(column * rows).take(rows))
                        SizedBox(height: tall, child: card),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A notebook: its colour, its name, and how much is in it. The one being read
/// in is edged with its colour. Or something else there is to go to.
class _Card extends StatelessWidget {
  const _Card({
    required this.sign,
    required this.title,
    required this.beneath,
    required this.onTap,
    this.colour,
    this.here = false,
    super.key,
  });

  final Widget sign;
  final Color? colour;
  final String title;
  final String beneath;
  final bool here;
  final VoidCallback onTap;

  /// How tall one is: two lines of words, and what is round them.
  static double tallOf(BuildContext context) =>
      math.max(56, 14 + CursorList.scaled(context, 43));

  @override
  Widget build(BuildContext context) {
    final colour = this.colour ?? context.here;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(color: here ? HereBand.edge(colour) : Palette.line),
        borderRadius: Corners.row,
      ),
      child: Here(
        colour: colour,
        child: Band(
          onTap: onTap,
          lit: here,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 25,
                  child: OverflowBox(
                    minWidth: 0,
                    maxWidth: Sizes.touchIconRoom,
                    alignment: Alignment.centerLeft,
                    child: sign,
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.tones.body,
                          height: Lettering.bodyHeight,
                          fontWeight: FontWeight.w600,
                          color: context.tones.text,
                        ),
                      ),
                      Text(
                        beneath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Lettering.aside.copyWith(
                          fontSize: 13,
                          color: here ? Palette.text : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The chats that are in no notebook.
class ReadingLooseChatsView extends ConsumerWidget {
  const ReadingLooseChatsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelf = ref.watch(shelfContentsProvider);
    final chats = shelf.value?.looseChats;
    if (chats == null) return waitingFor(context, shelf.error);
    final now = DateTime.now();
    return Padding(
      padding: readingMargin,
      child: ReadingList(
        title: 'Chats with no notebook',
        aside: '${chats.length}',
        slivers: <Widget>[
          SliverList.builder(
            itemCount: chats.length,
            itemBuilder: (context, index) => ReadingRow(
              thing: Thing.chat,
              title: chats[index].title,
              detail: shortDay(
                DateTime.fromMillisecondsSinceEpoch(chats[index].updatedAt),
                now: now,
              ),
              onTap: () => ref
                  .read(readingPlacesProvider.notifier)
                  .go(ReadingChat(chats[index].id)),
            ),
          ),
        ],
      ),
    );
  }
}

/// The field words are looked for in, which opens to be typed in.
class _Find extends StatelessWidget {
  const _Find({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.tones.control,
      border: Border.all(color: context.tones.frame),
      borderRadius: Corners.row,
    ),
    child: Band(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.touch),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          child: Row(
            children: <Widget>[
              const LineIconView(LineIcon.find, size: Sizes.touchIcon),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  'Search the notes',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: context.tones.body,
                    color: context.tones.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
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

// ── A notebook ──────────────────────────────────────────────────────────────

/// The contents of notebook [id], its sections unfolded by a tap; opened where
/// the page being read is in it.
class ReadingNotebookView extends ConsumerStatefulWidget {
  const ReadingNotebookView(this.id, {super.key});

  final String id;

  @override
  ConsumerState<ReadingNotebookView> createState() =>
      _ReadingNotebookViewState();
}

class _ReadingNotebookViewState extends ConsumerState<ReadingNotebookView> {
  final ScrollController _scroll = ScrollController();

  /// The page to bring into view, until that is done.
  String? _sought;

  @override
  void initState() {
    super.initState();
    final tab = ref.read(tabsProvider).notes;
    final (notebook, section, page) = (
      tab.notebookId,
      tab.sectionId,
      tab.pageId,
    );
    if (notebook != widget.id || section == null || page == null) return;
    _sought = page;
    // Not while the window is being built.
    unawaited(
      Future<void>.microtask(() async {
        if (mounted) await unfoldTo(ref.read, widget.id, section);
      }),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Brings row [index] into view, a third of the way down.
  void _bring(int index, double extent) {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final at = index * extent - position.viewportDimension / 3;
    position.jumpTo(math.max(0, math.min(at, position.maxScrollExtent)));
  }

  @override
  Widget build(BuildContext context) {
    final contents = ref.watch(notebookContentsProvider(widget.id));
    final shown = contents.value;
    if (shown == null) {
      return contents.isLoading || contents.hasError
          ? waitingFor(context, contents.error)
          : const EmptyMessage('This notebook is no longer there');
    }
    final rows = notebookRows(
      shown,
      unfolded: ref.watch(unfoldedSectionsProvider),
      now: DateTime.now(),
    );
    final extent = CursorList.scaled(context, Sizes.touchRow);
    final reads = ref.watch(tabsProvider.select((tabs) => tabs.notes.pageId));
    if (_sought case final sought?) {
      final index = rows.indexWhere((row) => row.key == sought);
      if (index >= 0) {
        _sought = null;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _bring(index, extent),
        );
      }
    }
    final colour = notebookColour(shown.notebook);
    return Here(
      colour: Here.seen(colour),
      child: Padding(
        padding: readingMargin,
        child: MovingRows(
          keys: <String>[for (final row in rows) row.key],
          extent: extent,
          builder: (context, mover) => ReadingList(
            title: shown.notebook.title,
            aside: shown.counts.pages == 0 ? null : '${shown.counts.pages}',
            sign: NotebookSign(colour),
            controller: _scroll,
            slivers: <Widget>[
              if (rows.isEmpty)
                const SliverToBoxAdapter(
                  child: EmptyMessage('There is nothing in it yet'),
                ),
              SliverFixedExtentList.builder(
                itemCount: rows.length,
                itemExtent: extent,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  return mover(
                    index,
                    LibraryRowView(
                      row: row,
                      level: row.depth,
                      lit: row.key == reads,
                      onTap: row.selectable ? () => _open(row) : null,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _open(LibraryRow row) {
    if (row.chat case final chat?) {
      ref.read(readingPlacesProvider.notifier).go(ReadingChat(chat.id));
      return;
    }
    switch (row.node) {
      case Section(:final id):
        ref.read(unfoldedSectionsProvider.notifier).toggle(id);
      case final PageRef page:
        openReadingPage(ref, page.id);
      case final FileRef file:
        unawaited(openSectionFile(context, ref, file));
      case _:
        break;
    }
  }
}

// ── What happened lately ────────────────────────────────────────────────────

/// What happened lately, under the days it did, each page drawn small.
class ReadingRecentView extends ConsumerWidget {
  const ReadingRecentView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(activityProvider);
    final lines = activity.value;
    if (lines == null) return waitingFor(context, activity.error);
    final now = DateTime.now();
    final headings = <String>[
      for (final line in lines) timelineHeading(line.at, now: now),
    ];
    return Padding(
      padding: readingMargin,
      child: ReadingList(
        title: 'Recent',
        slivers: <Widget>[
          if (lines.isEmpty)
            const SliverToBoxAdapter(
              child: EmptyMessage('Nothing has happened yet'),
            ),
          SliverList.builder(
            itemCount: lines.length,
            itemBuilder: (context, index) {
              final line = lines[index];
              final row = ReadingRow(
                pictured: true,
                pageId: line.page?.id,
                thing: line.thing,
                title: line.ofPage
                    ? pageTitleOrPlaceholder(line.title)
                    : line.title,
                beneath: <String>[
                  line.label,
                  if (line.where.isNotEmpty) line.where,
                ].join(', '),
                detail: timelineWhen(line.at, headings[index]),
                onTap: switch (line) {
                  Activity(kind: ActivityKind.binned) => null,
                  Activity(:final page?) => () => openReadingPage(ref, page.id),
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
              if (index > 0 && headings[index] == headings[index - 1]) {
                return row;
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[ReadingHeading(headings[index]), row],
              );
            },
          ),
        ],
      ),
    );
  }
}
