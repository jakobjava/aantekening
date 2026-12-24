/// The notes only read, as on a phone (ADR 65): whether they are, and
/// where in them the person is.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../library/library_pane.dart' show unfoldedSectionsProvider;
import '../preferences.dart';
import '../shell/library_actions.dart';
import '../shell/tabs.dart';

/// Whether this is the window for reading: always on Android, and elsewhere
/// where `AANTEKENING_READING` is 1, to try it without a phone.
final readingProvider = Provider<bool>(
  (ref) =>
      Platform.isAndroid || Platform.environment['AANTEKENING_READING'] == '1',
);

/// A place in the window for reading.
@immutable
sealed class ReadingPlace {
  const ReadingPlace();

  /// Whether it is something read, rather than a way to it.
  bool get isRead => this is ReadingPage || this is ReadingChat;
}

/// Every notebook.
final class ReadingShelf extends ReadingPlace {
  const ReadingShelf();
}

/// What happened lately in the notebooks.
final class ReadingRecent extends ReadingPlace {
  const ReadingRecent();
}

/// The contents of notebook [id].
final class ReadingNotebook extends ReadingPlace {
  const ReadingNotebook(this.id);

  final String id;

  @override
  bool operator ==(Object other) => other is ReadingNotebook && other.id == id;

  @override
  int get hashCode => Object.hash(ReadingNotebook, id);
}

/// Page [id], and the notebook and section it was opened from.
final class ReadingPage extends ReadingPlace {
  const ReadingPage(this.id, {this.notebookId, this.sectionId});

  final String id;
  final String? notebookId;
  final String? sectionId;

  @override
  bool operator ==(Object other) => other is ReadingPage && other.id == id;

  @override
  int get hashCode => Object.hash(ReadingPage, id);
}

/// What was said in chat [id].
final class ReadingChat extends ReadingPlace {
  const ReadingChat(this.id);

  final String id;

  @override
  bool operator ==(Object other) => other is ReadingChat && other.id == id;

  @override
  int get hashCode => Object.hash(ReadingChat, id);
}

/// Looking for words in all the notes.
final class ReadingSearch extends ReadingPlace {
  const ReadingSearch();
}

/// The places gone through to where the person is, the last one showing:
/// Android's back goes to the one before it. The first is always the
/// library's list of notebooks.
///
/// It starts at the page read last, its notebook behind it.
class ReadingPlaces extends Notifier<List<ReadingPlace>> {
  /// How many places are kept to go back through.
  static const int _kept = 50;

  @override
  List<ReadingPlace> build() {
    // The page read last is known once the preferences have been read.
    ref.watch(preferencesProvider.select((read) => read.isLoading));
    final tab = ref.read(tabsProvider).notes;
    return <ReadingPlace>[
      const ReadingShelf(),
      if (tab.notebookId case final notebook?) ReadingNotebook(notebook),
      if (tab.pageId case final page?)
        ReadingPage(page, notebookId: tab.notebookId, sectionId: tab.sectionId),
    ];
  }

  void go(ReadingPlace place) {
    if (state.last == place) return;
    if (place is ReadingShelf) {
      state = const <ReadingPlace>[ReadingShelf()];
      return;
    }
    state = <ReadingPlace>[
      const ReadingShelf(),
      ...state.skip(state.length >= _kept ? 2 : 1),
      place,
    ];
  }

  /// Goes to the place before this one; false at the first.
  bool back() {
    if (state.length == 1) return false;
    state = state.sublist(0, state.length - 1);
    // Back on a page, it is the page the tab shows: the one opened next
    // time.
    if (state.last case ReadingPage(
      :final id,
      :final notebookId,
      :final sectionId,
    )) {
      ref
          .read(tabsProvider.notifier)
          .updateCurrent(
            (tab) => tab.choosingAll(
              notebookId: notebookId,
              sectionId: sectionId,
              pageId: id,
            ),
          );
    }
    return true;
  }

  /// Goes up to the library: the contents of [notebookId], or every
  /// notebook.
  void toLibrary([String? notebookId]) => state = <ReadingPlace>[
    const ReadingShelf(),
    if (notebookId != null) ReadingNotebook(notebookId),
  ];
}

final readingPlacesProvider =
    NotifierProvider<ReadingPlaces, List<ReadingPlace>>(ReadingPlaces.new);

/// Opening things while the notes are only read: as anywhere else, and the
/// window goes to them. Links, chats and the library all open through it.
class ReadingActions extends LibraryActions {
  const ReadingActions(this._reading) : super(_reading);

  final Ref _reading;

  ReadingPlaces get _places => _reading.read(readingPlacesProvider.notifier);

  @override
  void openPage({
    required String notebookId,
    required String sectionId,
    required String pageId,
  }) {
    super.openPage(
      notebookId: notebookId,
      sectionId: sectionId,
      pageId: pageId,
    );
    _places.go(
      ReadingPage(pageId, notebookId: notebookId, sectionId: sectionId),
    );
  }

  @override
  void openSection(String notebookId, String sectionId) {
    final unfolded = _reading.read(unfoldedSectionsProvider);
    if (!unfolded.contains(sectionId)) {
      _reading.read(unfoldedSectionsProvider.notifier).toggle(sectionId);
    }
    _places.go(ReadingNotebook(notebookId));
  }

  @override
  void openNotebook(String notebookId) =>
      _places.go(ReadingNotebook(notebookId));
}
