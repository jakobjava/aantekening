/// Application-wide providers.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'files/notes_location.dart';
import 'preferences.dart';
import 'reading/reading.dart';
import 'shell/list_order.dart';
import 'shell/tabs.dart';

/// The notes, open: their folder, and this computer's index of it.
final storeProvider = FutureProvider<AantekeningStore>(
  (ref) async {
    final notesFolder = await ref.watch(notesFolderProvider.future);
    final indexFolder = await ref.watch(indexFolderProvider.future);
    // The notes opened from this folder last time are expected there again:
    // a folder found empty — a drive not plugged in — is not new notes.
    final preferences = await ref.read(preferencesProvider.future);
    final opened = preferences[openedNotesKey];
    final expecting =
        opened is Map<String, Object?> && opened['folder'] == notesFolder
        ? opened['identity'] as String?
        : null;
    // The notes open before are closed first: they may be these notes, moved
    // to another folder, and only one store at a time may work on them.
    final closing = ref.read(_storeClosingProvider);
    await closing.done;
    // Notes left while that was waited for — their folder changed — are
    // not opened at all.
    if (!ref.mounted) throw StateError('The notes were left unopened');
    final opening = AantekeningStore.open(
      notesFolder: notesFolder,
      indexFolder: indexFolder,
      expecting: expecting,
      reading: ref.watch(readingProvider),
    );
    // Closed when they are left, if that is while they are still opening
    // too; waited on by the next store, whatever went wrong closing this one.
    ref.onDispose(
      () => closing.done = opening
          .then((store) => store.close())
          .then<void>((_) {}, onError: (Object _) {}),
    );
    final store = await opening;
    if (store.identity != expecting) {
      unawaited(
        preferences.set(openedNotesKey, <String, Object?>{
          'folder': notesFolder,
          'identity': store.identity,
        }),
      );
    }
    return store;
  },
  // What keeps the notes from opening — another window has them, their
  // folder is gone — is said at once, for the person to deal with, rather
  // than tried again unseen for half a minute.
  retry: (_, _) => null,
);

/// Which notes were opened last, and from which folder.
const String openedNotesKey = 'notes.opened';

/// Starts new, empty notes in the folder chosen, which holds none, rather
/// than waiting for the notes opened there before to come back.
Future<void> startNewNotes(WidgetRef ref) async {
  final preferences = await ref.read(preferencesProvider.future);
  await preferences.set(openedNotesKey, null);
  ref.invalidate(storeProvider);
}

/// The store last open closing, or done closing: kept for as long as the
/// providers are, and no longer, so a window, or a test, opened afresh
/// waits on nothing an earlier one left.
final _storeClosingProvider = Provider<_Closing>((ref) => _Closing());

class _Closing {
  Future<void> done = Future<void>.value();
}

/// A count bumped after a kind of change, to refresh what depends on it.
///
/// Cheaper and more predictable than having every mutation know which queries
/// to invalidate, and it keeps the panes consistent with one another.
class Revision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

/// Bumped after any change to the notebook tree: a notebook, section or page
/// added, moved, renamed or deleted.
final libraryRevisionProvider = NotifierProvider<Revision, int>(Revision.new);

/// Bumped after what is written on a page is saved, to refresh only what
/// shows it — the page list's previews, and search results — not the
/// notebooks and sections, which are as they were, every few seconds of
/// typing.
final pageContentsRevisionProvider = NotifierProvider<Revision, int>(
  Revision.new,
);

/// The notebook, section or page the tab showing has chosen in its
/// sidebar, or null for none.
class TabSelection extends Notifier<String?> {
  TabSelection(this._choice);

  final TabChoice _choice;

  @override
  String? build() =>
      ref.watch(tabsProvider.select((tabs) => tabs.notes.chosen(_choice)));

  void select(String? id) => ref
      .read(tabsProvider.notifier)
      .updateCurrent((tab) => tab.choosing(_choice, id));
}

final selectedNotebookProvider = NotifierProvider<TabSelection, String?>(
  () => TabSelection(TabChoice.notebook),
);
final selectedSectionProvider = NotifierProvider<TabSelection, String?>(
  () => TabSelection(TabChoice.section),
);
final selectedPageProvider = NotifierProvider<TabSelection, String?>(
  () => TabSelection(TabChoice.page),
);

/// Every notebook, in display order.
final notebooksProvider = FutureProvider<List<Notebook>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final order = ref.watch(listOrderProvider(OrderedList.notebooks));
  final store = await ref.watch(storeProvider.future);
  return _ordered(
    ref,
    order,
    await store.library.listNotebooks(),
    store.library.notebookChanges,
  );
});

/// [items] in [order]; ordered by when each last changed, that is when it
/// or any page in it did, as [changes] tells.
Future<List<T>> _ordered<T extends TreeNode>(
  Ref ref,
  ListOrder order,
  List<T> items,
  Future<Map<String, int>> Function() changes,
) async {
  if (!order.byChange) return order.sort(items);
  ref.watch(pageContentsRevisionProvider);
  final changed = await changes();
  return order.sort(
    items,
    changedAt: (item) => changed[item.id] ?? item.updatedAt,
  );
}

// The notebooks' sections, and the sections' pages, by id, are each kept a
// while after nothing shows them, as pictures are (KeepAWhile), not for the
// rest of the session: every notebook, section and page ever opened would
// be otherwise.

/// Every section of a notebook, at any depth, in their tree, each level in
/// the order the sections are listed in.
final sectionTreeProvider = FutureProvider.autoDispose
    .family<Hierarchy<Section>, String>((ref, notebookId) async {
      ref
        ..keepAWhile()
        ..watch(libraryRevisionProvider);
      final order = ref.watch(listOrderProvider(OrderedList.sections));
      final store = await ref.watch(storeProvider.future);
      return Section.hierarchy(
        await _ordered(
          ref,
          order,
          await store.library.listAllSections(notebookId),
          () => store.library.sectionChanges(notebookId),
        ),
      );
    });

/// How many pages each section has, by section; those with none left out.
final pageCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  return store.library.pageCounts();
});

/// One section.
final sectionProvider = FutureProvider.autoDispose.family<Section?, String>((
  ref,
  sectionId,
) async {
  ref
    ..keepAWhile()
    ..watch(libraryRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  return store.library.findSection(sectionId);
});

/// The pages of a section, in their tree, each level in the order the
/// pages are listed in.
final pageTreeProvider = FutureProvider.autoDispose
    .family<Hierarchy<PageRef>, String>((ref, sectionId) async {
      ref
        ..keepAWhile()
        ..watch(libraryRevisionProvider)
        ..watch(pageContentsRevisionProvider);
      final order = ref.watch(listOrderProvider(OrderedList.pages));
      final store = await ref.watch(storeProvider.future);
      return PageRef.hierarchy(
        order.sort(await store.pages.listPages(sectionId)),
      );
    });

/// The files of a section (ADR 60), in the order they are listed in.
final sectionFilesProvider = FutureProvider.autoDispose
    .family<List<FileRef>, String>((ref, sectionId) async {
      ref
        ..keepAWhile()
        ..watch(libraryRevisionProvider);
      final order = ref.watch(listOrderProvider(OrderedList.files));
      final store = await ref.watch(storeProvider.future);
      return order.sort(await store.files.listFiles(sectionId));
    });

/// One file of a section, as it is now; null if there is none.
final fileRefProvider = FutureProvider.autoDispose.family<FileRef?, String>((
  ref,
  fileId,
) async {
  ref.watch(libraryRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  return store.files.findFile(fileId);
});

/// One page's metadata, its title and date among them.
final pageProvider = FutureProvider.autoDispose.family<PageRef?, String>((
  ref,
  pageId,
) async {
  ref
    ..keepAWhile()
    ..watch(libraryRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  return store.pages.findPage(pageId);
});

/// What the tab showing is searching for.
class SearchQuery extends Notifier<String> {
  @override
  String build() => ref.watch(tabsProvider.select((tabs) => tabs.notes.search));

  void set(String value) => ref
      .read(tabsProvider.notifier)
      .updateCurrent((tab) => tab.search == value ? tab : tab.searching(value));
}

final searchQueryProvider = NotifierProvider<SearchQuery, String>(
  SearchQuery.new,
);

/// The files of sections whose names or text match what the tab showing
/// is searching for (ADR 60), the best first.
final fileSearchProvider = FutureProvider.autoDispose<List<FileHit>>((
  ref,
) async {
  final query = ref.watch(searchQueryProvider);
  ref.watch(libraryRevisionProvider);
  if (query.trim().isEmpty) return const <FileHit>[];
  final store = await ref.watch(storeProvider.future);
  return store.files.search(query, limit: 12);
});

/// Results for the current search text.
final searchResultsProvider = FutureProvider<List<SearchHit>>((ref) async {
  final query = ref.watch(searchQueryProvider);
  if (query.trim().isEmpty) return const <SearchHit>[];

  ref
    ..watch(libraryRevisionProvider)
    ..watch(pageContentsRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  return store.search.search(query);
});

/// The bytes of an imported image or PDF.
///
/// Kept a while after it stops showing ([KeepAWhile]), so the same picture
/// placed on several pages, or scrolled away from and back to, is read from
/// disk once; but not for the rest of the session, which a notebook of
/// photographs would fill memory with.
final assetBytesProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>((ref, assetId) async {
      ref.keepAWhile();
      final store = await ref.watch(storeProvider.future);
      final bytes = await store.assets.readBytes(assetId);
      if (bytes == null) ref.lookAgainSoon();
      return bytes;
    });

/// What a provider made kept after nothing watches it any more, for a
/// while: in case it is wanted again soon, as a picture scrolled away from
/// and back to is.
extension KeepAWhile on Ref {
  void keepAWhile([Duration time = const Duration(minutes: 1)]) {
    final keep = keepAlive();
    Timer? letGo;
    onCancel(() => letGo = Timer(time, keep.close));
    onResume(() => letGo?.cancel());
    onDispose(() => letGo?.cancel());
  }

  /// Looks again in a moment for what was not there: an asset another
  /// computer added, its page come through the notes folder ahead of its
  /// file.
  void lookAgainSoon([Duration time = const Duration(seconds: 5)]) {
    final again = Timer(time, invalidateSelf);
    onDispose(again.cancel);
  }
}

/// What is known of an imported asset: its name, kind and size.
final assetRefProvider = FutureProvider.autoDispose.family<AssetRef?, String>((
  ref,
  assetId,
) async {
  ref.keepAWhile();
  final store = await ref.watch(storeProvider.future);
  final asset = await store.assets.find(assetId);
  if (asset == null) ref.lookAgainSoon();
  return asset;
});

/// The file holding an imported asset, for renderers that read from disk —
/// such as the PDF engine, which should not need a large document copied into
/// memory first.
final assetFileProvider = FutureProvider.autoDispose.family<File?, String>((
  ref,
  assetId,
) async {
  ref.keepAWhile();
  final store = await ref.watch(storeProvider.future);
  final asset = await store.assets.find(assetId);
  final file = asset == null ? null : store.assets.fileFor(asset);
  if (file != null && file.existsSync()) return file;
  ref.lookAgainSoon();
  return null;
});
