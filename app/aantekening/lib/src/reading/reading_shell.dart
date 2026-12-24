/// The window for reading the notes, as on a phone (ADR 65): the library, a
/// page or a chat filling it, and a line along its foot leading to the
/// others.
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
import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/motion.dart';
import '../look/panel.dart';
import '../look/tones.dart';
import '../providers.dart';
import '../shell/library_menu.dart';
import '../shell/tabs.dart';
import 'find_notes.dart';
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
  final GlobalKey<PageReaderState> _reader = GlobalKey<PageReaderState>();
  late final AppLifecycleListener _lifecycle;

  /// Whether the foot line shows over a page: it goes as the page is
  /// scrolled down, and comes back as it is scrolled up or tapped.
  bool _foot = true;

  @override
  void initState() {
    super.initState();
    // The notes may have been synced while the phone was put away.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_scan()));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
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

  Future<void> _contents(String pageId) async {
    final reader = _reader.currentState;
    if (reader == null) return;
    final entries = outlineOf(reader.document);
    if (entries.isEmpty) {
      context.say('This page has no headings, nor pages of a PDF.');
      return;
    }
    final chosen = await showAppDialog<OutlineEntry>(
      context: context,
      builder: (context) => PanelDialog.bare(child: _Contents(entries)),
    );
    if (chosen != null) _reader.currentState?.goTo(chosen);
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
      child: Scaffold(
        body: SafeArea(
          child: store.when(
            loading: () => const Loading(),
            error: (error, _) => switch (error) {
              NotesFolderMissing() => const FindNotes(),
              _ => EmptyMessage(
                error is NotesInUse
                    ? 'The notes are being read in another window already.'
                    : 'The notes could not be opened.',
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
            data: (_) => _place(places.last),
          ),
        ),
      ),
    );
  }

  Widget _place(ReadingPlace place) {
    if (place is ReadingPage) {
      return Stack(
        children: <Widget>[
          Positioned.fill(
            child: PageReader(
              key: _reader,
              pageId: place.id,
              underFoot: ReadingRow.height,
              onScrolled: (down) => _show(foot: !down),
              onTappedPaper: () => _show(foot: !_foot),
            ),
          ),
          if (_foot)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _FootLine(
                place: place,
                onContents: () => unawaited(_contents(place.id)),
              ),
            ),
        ],
      );
    }
    return Column(
      children: <Widget>[
        Expanded(
          child: switch (place) {
            ReadingShelf() => const ReadingShelfView(),
            ReadingNotebook(:final id) => ReadingNotebookView(
              id,
              key: ValueKey<String>(id),
            ),
            ReadingChat(:final id) => _Chat(id, key: ValueKey<String>(id)),
            ReadingSearch() => const ReadingSearchView(),
            ReadingPage() => const SizedBox.shrink(),
          },
        ),
        _FootLine(place: place),
      ],
    );
  }
}

/// The line along the foot: where else to go, as words, and the page open
/// or read last.
class _FootLine extends ConsumerWidget {
  const _FootLine({required this.place, this.onContents});

  final ReadingPlace place;

  /// Shows the page's contents; null but on a page.
  final VoidCallback? onContents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tones = context.tones;
    final places = ref.read(readingPlacesProvider.notifier);
    final tab = ref.watch(tabsProvider.select((tabs) => tabs.notes));
    final pageId = tab.pageId;
    final page = pageId == null ? null : ref.watch(pageProvider(pageId)).value;
    final here = place;
    return Container(
      height: ReadingRow.height,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Chalk.board,
        border: Border(top: BorderSide(color: tones.line)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: <Widget>[
              // Made smaller, rather than cut off, where large words leave
              // them no room.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.8,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: <Widget>[
                      ReadingWord(
                        'library',
                        lit: here is ReadingShelf || here is ReadingNotebook,
                        onPressed: () => places.toLibrary(
                          here is ReadingPage ? here.notebookId : null,
                        ),
                      ),
                      ReadingWord(
                        'search',
                        lit: here is ReadingSearch,
                        onPressed: () => places.go(const ReadingSearch()),
                      ),
                      if (onContents != null)
                        ReadingWord('contents', onPressed: onContents),
                    ],
                  ),
                ),
              ),
              // The page: where it is, or the way back to it.
              Expanded(
                child: page == null || page.isDeleted
                    ? const SizedBox.shrink()
                    : InkWell(
                        onTap: here is ReadingPage
                            ? null
                            : () => places.go(
                                ReadingPage(
                                  page.id,
                                  notebookId: tab.notebookId,
                                  sectionId: tab.sectionId,
                                ),
                              ),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              pageTitleOrPlaceholder(page.title),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: Lettering.small,
                                color: tones.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What a page holds, to go to.
class _Contents extends ConsumerWidget {
  const _Contents(this.entries);

  final List<OutlineEntry> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView.builder(
    shrinkWrap: true,
    itemCount: entries.length,
    itemBuilder: (context, index) {
      final entry = entries[index];
      final asset = entry.assetId;
      final number = entry.pdfPage;
      final name = asset == null
          ? null
          : ref.watch(assetRefProvider(asset)).value?.originalName ?? 'PDF';
      return ReadingRow(
        title: name ?? entry.title,
        detail: number == null ? '' : 'p. ${number + 1}',
        inset: entry.level * 16,
        bright: entry.level == 0,
        onTap: () => Navigator.of(context).pop(entry),
      );
    },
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
          'This chat could not be opened.',
          detail: '${kept.error}',
        );
      }
      return kept.isLoading
          ? const Loading()
          : const EmptyMessage('This chat is no longer there.');
    }
    final agent =
        AgentKind.values.asNameMap()[shown.chat.agent]?.label ??
        shown.chat.agent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ReadingHead(
          children: <Widget>[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                shown.chat.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: Lettering.body,
                  color: Chalk.bright,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(agent, style: Lettering.label()),
            const SizedBox(width: 8),
          ],
        ),
        Expanded(child: ChatReading(shown.transcript)),
      ],
    );
  }
}
