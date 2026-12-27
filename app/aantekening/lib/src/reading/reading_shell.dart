/// The window for reading the notes, as on a phone (ADR 65): a page or a chat
/// filling it, the bar along its foot, and the layer that comes up from there
/// with the ways to the rest (ADR 79). Where there is room for two columns, the
/// layer stands beside what is read.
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
import '../library/library_contents.dart';
import '../look/controls.dart';
import '../look/frame.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/tones.dart';
import '../look/turning.dart';
import '../providers.dart';
import '../timeline/timeline.dart';
import 'find_notes.dart';
import 'page_reader.dart';
import 'reading.dart';
import 'reading_bar.dart';
import 'reading_contents.dart';
import 'reading_frame.dart';
import 'reading_library.dart';
import 'reading_search.dart';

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

  /// Whether what is read now was turned to from the layer, or uncovered by it.
  bool _uncovered = true;

  /// What is said over the bar, until something else is done.
  final ValueNotifier<String?> _said = ValueNotifier<String?>(null);

  /// From how wide there are two columns, how tall it is then at least — a
  /// phone on its side has one, to read larger — and how wide the first is.
  static const double _twoColumns = 840;
  static const double _tallEnough = 480;
  static const double _firstColumn = 360;

  ReadingPlaces get _places => ref.read(readingPlacesProvider.notifier);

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
      ..listen<List<ReadingAt>>(readingPlacesProvider, (before, next) {
        _uncovered = before?.last.way != null || next.last.way != null;
        _show(foot: true);
      });
    final store = ref.watch(storeProvider);
    if (store.hasValue) _keepReady();
    final places = ref.watch(readingPlacesProvider);
    return PopScope(
      canPop: places.length == 1,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _places.back();
      },
      child: SaidInPlace(
        say: (message) => _said.value = message,
        child: Scaffold(
          body: CustomPaint(
            painter: const FrameGround(),
            child: SafeArea(
              bottom: false,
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
                        : _one(places),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What is read filling the screen, the layer coming over it from the foot.
  Widget _one(List<ReadingAt> places) {
    final at = places.last;
    final page = at.read is ReadingPage;
    final away = at.read == null ? null : _places.putAway;
    return ReadingFrame(
      barShown: _foot || !page || at.way != null,
      whole: at.way is ReadingSearch,
      place: at.way,
      layer: switch (at.way) {
        null => null,
        final way => _way(way),
      },
      onCall: () => _places.go(const ReadingShelf()),
      onAway: away,
      bar: ReadingBar(at, onAway: away),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Turning(
            place: at.read ?? const ReadingShelf(),
            depth: places.length,
            atOnce: _uncovered,
            child: _read(
              at.read,
              foot: ReadingFrame.footOf(context),
              onScrolled: (down) => _show(foot: !down),
              onTappedPaper: () => _show(foot: !_foot),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: _foot || !page ? ReadingFrame.footOf(context) : 0,
            child: _Said(_said),
          ),
        ],
      ),
    );
  }

  /// Has what the layer opens with, and the notebook being read in, there
  /// before they are asked for: the layer comes up with them in it.
  void _keepReady() {
    ref
      ..listen(shelfContentsProvider, (_, _) {})
      ..listen(latelyProvider, (_, _) {});
    if (ref.watch(selectedNotebookProvider) case final id?) {
      ref.listen(notebookContentsProvider(id), (_, _) {});
    }
  }

  /// The layer standing at the left for good, and beside it what is read.
  Widget _both(List<ReadingAt> places) {
    final at = places.last;
    final notebook = ref.watch(selectedNotebookProvider);
    final way =
        at.way ??
        places.reversed
            .map((each) => each.way)
            .where((way) => way != null && way is! ReadingContents)
            .firstOrNull ??
        (notebook == null ? const ReadingShelf() : ReadingNotebook(notebook));
    return Column(
      children: <Widget>[
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: _firstColumn,
                child: Material(
                  type: MaterialType.transparency,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: _way(way),
                  ),
                ),
              ),
              Expanded(
                child: CustomPaint(
                  painter: const SheetShadow(_Beside(), 0),
                  child: ClipRRect(
                    clipper: const SheetClip(_Beside()),
                    child: _read(at.read),
                  ),
                ),
              ),
            ],
          ),
        ),
        _Said(_said),
        SizedBox(
          height: ReadingFrame.footOf(context),
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: ReadingFrame.tall,
              child: ReadingBar(
                ReadingAt(read: at.read, way: way),
                onAway: null,
                beside: true,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// What is read, or that nothing is as yet.
  Widget _read(
    ReadingPlace? place, {
    double foot = 0,
    ValueChanged<bool>? onScrolled,
    VoidCallback? onTappedPaper,
  }) {
    if (place != _last) {
      _last = place;
      if (place is ReadingPage) _reader = GlobalKey<PageReaderState>();
    }
    return ColoredBox(
      color: context.tones.base,
      child: switch (place) {
        ReadingPage(:final id) => PageReader(
          key: _reader,
          pageId: id,
          underFoot: foot,
          onScrolled: onScrolled,
          onTappedPaper: onTappedPaper,
        ),
        ReadingChat(:final id) => Padding(
          padding: EdgeInsets.only(bottom: foot),
          child: _Chat(id, key: ValueKey<String>(id)),
        ),
        _ => const SizedBox.expand(),
      },
    );
  }

  /// What the layer shows of [place].
  Widget _way(ReadingPlace place) => switch (place) {
    ReadingRecent() => const ReadingRecentView(),
    ReadingLooseChats() => const ReadingLooseChatsView(),
    ReadingNotebook(:final id) => ReadingNotebookView(
      id,
      key: ValueKey<String>(id),
    ),
    ReadingSearch() => const ReadingSearchView(),
    ReadingContents() => _contents(),
    _ => const ReadingShelfView(),
  };

  Widget _contents() {
    final reader = _reader.currentState;
    if (reader == null) return const SizedBox.shrink();
    // Done on the page, the layer going from over it.
    void then(void Function(PageReaderState page) act) {
      _places.putAway();
      act(reader);
    }

    return ReadingContentsView(
      pageId: reader.widget.pageId,
      document: reader.document,
      onGo: (entry) => then((page) => page.goTo(entry)),
      onFit: () => then((page) => page.fitWidth()),
      onCopy: () => then((page) => unawaited(page.copyInView())),
    );
  }
}

/// What is read beside the layer: a sheet that goes on past the window's other
/// sides.
class _Beside extends SheetShape {
  const _Beside();

  @override
  RRect within(Size size) => Corners.page.toRRect(Offset.zero & size);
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
