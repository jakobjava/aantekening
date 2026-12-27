/// The window for reading the notes, as on a phone (ADR 65): the library, a
/// page or a chat filling it, and a bar along its foot leading to the others.
/// Where there is room for two columns, the way to things stands beside what
/// is read.
library;

import 'dart:async';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/chat_pane.dart';
import '../chat/kept_chats.dart';
import '../files/notes_location.dart';
import '../look/controls.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/tones.dart';
import '../look/turning.dart';
import '../providers.dart';
import '../shell/tabs.dart';
import 'find_notes.dart';
import 'foot_panel.dart';
import 'page_outline.dart';
import 'page_reader.dart';
import 'reading.dart';
import 'reading_library.dart';

class ReadingShell extends ConsumerStatefulWidget {
  const ReadingShell({super.key});

  @override
  ConsumerState<ReadingShell> createState() => _ReadingShellState();
}

class _ReadingShellState extends ConsumerState<ReadingShell> {
  /// The page showing; another each time one is turned to, as the one left is
  /// there still while it goes.
  GlobalKey<PageReaderState> _reader = GlobalKey<PageReaderState>();
  ReadingPlace? _last;
  late final AppLifecycleListener _lifecycle;

  /// Whether the bar shows over a page: it goes as the page is scrolled
  /// down, and comes back as it is scrolled up or tapped.
  bool _foot = true;

  /// What is said over the bar, until something else is done.
  final ValueNotifier<String?> _said = ValueNotifier<String?>(null);

  /// From how wide there are two columns, how tall it is then at least — a
  /// phone on its side has one, to read larger — and how wide the first is.
  static const double _twoColumns = 840;
  static const double _tallEnough = 480;
  static const double _firstColumn = 360;

  @override
  void initState() {
    super.initState();
    // The notes may have been synced while the phone was put away.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_scan()));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _said.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    try {
      await ref.read(storeProvider).value?.mirror?.scan();
    } on Object catch (error) {
      debugPrint('The notes could not be looked at again: $error');
    }
  }

  void _show({required bool foot}) {
    if (foot != _foot) setState(() => _foot = foot);
  }

  /// What the page holds, to go to, and what can be done with it.
  Future<void> _contents() async {
    final reader = _reader.currentState;
    if (reader == null) return;
    final entries = outlineOf(reader.document);
    final chosen = await showFootPanel<void Function(PageReaderState)>(
      context: context,
      title: 'Contents',
      aside: entries.isEmpty ? 'no headings' : '',
      builder: (context) => <Widget>[
        SliverList.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) => _ContentsRow(entries[index]),
        ),
        SliverList.list(
          children: <Widget>[
            const ReadingHeading('This page'),
            for (final (words, act)
                in <(String, void Function(PageReaderState))>[
                  ('Fit it to the width', (page) => page.fitWidth()),
                  (
                    'Copy the words in view …',
                    (page) => unawaited(page.copyInView()),
                  ),
                ])
              ReadingRow(
                title: words,
                onTap: () => Navigator.of(context).pop(act),
              ),
          ],
        ),
      ],
    );
    if (_reader.currentState case final page?) chosen?.call(page);
  }

  @override
  Widget build(BuildContext context) {
    // What the sync app brought shows at once.
    ref
      ..listen<AsyncValue<FolderChanges>>(folderChangesProvider, (_, next) {
        final changes = next.value;
        if (changes == null) return;
        if (changes.library || changes.pages.isNotEmpty) {
          ref.read(libraryRevisionProvider.notifier).bump();
          ref.read(pageContentsRevisionProvider.notifier).bump();
        }
        if (changes.chats) ref.read(chatsRevisionProvider.notifier).bump();
      })
      ..listen<List<ReadingPlace>>(
        readingPlacesProvider,
        (_, _) => _show(foot: true),
      );
    final store = ref.watch(storeProvider);
    final places = ref.watch(readingPlacesProvider);
    return PopScope(
      canPop: places.length == 1,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) ref.read(readingPlacesProvider.notifier).back();
      },
      child: SaidInPlace(
        say: (message) => _said.value = message,
        child: Scaffold(
          body: SafeArea(
            child: Listener(
              onPointerDown: (_) => _said.value = null,
              child: store.when(
                loading: () => const Loading(),
                error: (error, _) => switch (error) {
                  NotesFolderMissing() => const FindNotes(),
                  _ => EmptyMessage(
                    error is NotesInUse
                        ? 'The notes are being read in another window already'
                        : 'The notes could not be opened',
                    detail: '$error',
                    actions: <Widget>[
                      PillButton(
                        'Try again',
                        lit: true,
                        onPressed: () => ref.invalidate(storeProvider),
                      ),
                    ],
                  ),
                },
                data: (_) => LayoutBuilder(
                  builder: (context, room) =>
                      room.maxWidth >= _twoColumns &&
                          room.maxHeight >= _tallEnough
                      ? _both(places)
                      : _one(places.last),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The bar, and over it what is said; over a page the bar slides off the
  /// foot and back.
  Widget _bar(ReadingPlace place, {bool shown = true}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _Said(_said),
      ClipRect(
        child: AnimatedAlign(
          duration: moving(context, Motion.arrive),
          curve: Motion.ease,
          alignment: Alignment.topCenter,
          heightFactor: shown ? 1 : 0,
          child: IgnorePointer(
            ignoring: !shown,
            child: ExcludeSemantics(
              excluding: !shown,
              child: _Bar(
                place: place,
                onContents: place is ReadingPage
                    ? () => unawaited(_contents())
                    : null,
              ),
            ),
          ),
        ),
      ),
    ],
  );

  /// How deep [place] lies: what the bar leads to, a notebook, what is read.
  static int _depth(ReadingPlace place) => switch (place) {
    ReadingShelf() || ReadingRecent() || ReadingSearch() => 0,
    ReadingNotebook() => 1,
    ReadingPage() || ReadingChat() => 2,
  };

  /// [place], filling the screen.
  Widget _one(ReadingPlace place) {
    if (place != _last) {
      _last = place;
      if (place is ReadingPage) _reader = GlobalKey<PageReaderState>();
    }
    final page = place is ReadingPage;
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: Turning(
            place: place,
            depth: _depth(place),
            child: ColoredBox(
              color: context.tones.base,
              child: page
                  ? _page(
                      place,
                      underFoot: Sizes.touch,
                      onScrolled: (down) => _show(foot: !down),
                      onTappedPaper: () => _show(foot: !_foot),
                    )
                  : Padding(
                      padding: const EdgeInsets.only(bottom: Sizes.touch),
                      child: _place(place),
                    ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _bar(place, shown: _foot || !page),
        ),
      ],
    );
  }

  /// The way to things, and beside it what was opened last.
  Widget _both(List<ReadingPlace> places) {
    final way = places.lastWhere((place) => !place.isRead);
    final read = places.where((place) => place.isRead).lastOrNull;
    return Column(
      children: <Widget>[
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(width: _firstColumn, child: _place(way)),
              Expanded(
                child: switch (read) {
                  null => const EmptyMessage('No page is open'),
                  final ReadingPage page => _page(page),
                  _ => _place(read),
                },
              ),
            ],
          ),
        ),
        _bar(places.last),
      ],
    );
  }

  Widget _page(
    ReadingPage page, {
    double underFoot = 0,
    ValueChanged<bool>? onScrolled,
    VoidCallback? onTappedPaper,
  }) => PageReader(
    key: _reader,
    pageId: page.id,
    underFoot: underFoot,
    onScrolled: onScrolled,
    onTappedPaper: onTappedPaper,
  );

  Widget _place(ReadingPlace place) => switch (place) {
    ReadingShelf() => const ReadingShelfView(),
    ReadingRecent() => const ReadingRecentView(),
    ReadingNotebook(:final id) => ReadingNotebookView(
      id,
      key: ValueKey<String>(id),
    ),
    ReadingChat(:final id) => _Chat(id, key: ValueKey<String>(id)),
    ReadingSearch() => const ReadingSearchView(),
    ReadingPage() => const SizedBox.shrink(),
  };
}

/// What [said] last, over the bar.
class _Said extends StatelessWidget {
  const _Said(this.said);

  final ValueNotifier<String?> said;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
    valueListenable: said,
    builder: (context, words, _) => words == null
        ? const SizedBox.shrink()
        : Container(
            constraints: const BoxConstraints(minHeight: Sizes.touch),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: context.tones.raised,
            child: Semantics(liveRegion: true, child: Text(words)),
          ),
  );
}

/// The bar along the foot: the places there are, as words that share its
/// width, the one that is open bold, under a line that glides along
/// (grondwet A6).
class _Bar extends ConsumerWidget {
  const _Bar({required this.place, this.onContents});

  final ReadingPlace place;

  /// Shows the page's contents; null but on a page.
  final VoidCallback? onContents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = ref.read(readingPlacesProvider.notifier);
    final tab = ref.watch(tabsProvider.select((tabs) => tabs.notes));
    final pageId = tab.pageId;
    final page = pageId == null ? null : ref.watch(pageProvider(pageId)).value;
    final here = place;
    final words = <(String, VoidCallback?)>[
      (
        'Library',
        () => places.toLibrary(here is ReadingPage ? here.notebookId : null),
      ),
      ('Recent', () => places.go(const ReadingRecent())),
      ('Search', () => places.go(const ReadingSearch())),
      if (onContents != null)
        ('Contents', onContents)
      else if (page != null && !page.isDeleted)
        // Back to the page read last.
        (
          'Page',
          () => places.go(
            ReadingPage(
              page.id,
              notebookId: tab.notebookId,
              sectionId: tab.sectionId,
            ),
          ),
        ),
    ];
    final at = switch (here) {
      ReadingShelf() || ReadingNotebook() => 0,
      ReadingRecent() => 1,
      ReadingSearch() => 2,
      ReadingPage() => 3,
      ReadingChat() => null,
    };
    return ColoredBox(
      color: context.tones.pane,
      child: SizedBox(
        height: Sizes.touch,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Stack(
            children: <Widget>[
              if (at != null && at < words.length)
                AnimatedAlign(
                  duration: moving(context, Motion.slide),
                  curve: Motion.ease,
                  alignment: Alignment(-1 + 2 * at / (words.length - 1), -1),
                  child: FractionallySizedBox(
                    widthFactor: 1 / words.length,
                    child: const Center(
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Palette.blue,
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(2),
                          ),
                        ),
                        child: SizedBox(width: 56, height: 2),
                      ),
                    ),
                  ),
                ),
              // Larger words than these would not fit beside each other.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Row(
                  children: <Widget>[
                    for (final (index, (word, go)) in words.indexed)
                      Expanded(
                        child: _BarWord(word, lit: index == at, onPressed: go),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A word of the bar: a place to go to, [lit] if it is where one is.
class _BarWord extends StatelessWidget {
  const _BarWord(this.word, {required this.onPressed, this.lit = false});

  final String word;
  final VoidCallback? onPressed;
  final bool lit;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: lit,
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: SizedBox(
        height: Sizes.touch,
        child: Center(
          child: Text(
            word,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: Lettering.touchSmall,
              height: Lettering.smallHeight,
              fontWeight: lit ? FontWeight.w700 : FontWeight.w400,
              color: lit ? Palette.text : Palette.quiet,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A heading of the page, or a page of a PDF on it, to go to.
class _ContentsRow extends ConsumerWidget {
  const _ContentsRow(this.entry);

  final OutlineEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asset = entry.assetId;
    final number = entry.pdfPage;
    final name = asset == null
        ? null
        : ref.watch(assetRefProvider(asset)).value?.originalName ?? 'PDF';
    return ReadingRow(
      title: name ?? entry.title,
      detail: number == null ? '' : 'p. ${number + 1}',
      inset: entry.level * Sizes.touchIndent,
      onTap: () =>
          Navigator.of(context).pop((PageReaderState page) => page.goTo(entry)),
    );
  }
}

/// A chat as it is kept, and what was said in it; null if it is gone.
final _chatProvider = FutureProvider.autoDispose
    .family<({ChatRef chat, Transcript transcript})?, String>((ref, id) async {
      ref.watch(chatsRevisionProvider);
      final store = await ref.watch(storeProvider.future);
      final kept = store.chats.chatFile(id);
      if (kept == null || kept.chat.isDeleted) return null;
      return (
        chat: kept.chat,
        transcript: TranscriptJson.decode(kept.transcript),
      );
    });

/// Chat [id], to be read.
class _Chat extends ConsumerWidget {
  const _Chat(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kept = ref.watch(_chatProvider(id));
    final shown = kept.value;
    if (shown == null) {
      if (kept.hasError) {
        return EmptyMessage(
          'This chat could not be opened',
          detail: '${kept.error}',
        );
      }
      return kept.isLoading
          ? const Loading()
          : const EmptyMessage('This chat is no longer there');
    }
    final agent =
        AgentKind.values.asNameMap()[shown.chat.agent]?.label ??
        shown.chat.agent;
    return ChatReading(
      shown.transcript,
      heading: Heading(shown.chat.title, aside: agent),
    );
  }
}
