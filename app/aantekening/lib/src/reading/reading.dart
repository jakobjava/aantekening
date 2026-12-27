/// The notes only read, as on a phone (ADR 65): whether they are, and
/// where in them the person is.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../library/unfolded.dart';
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

/// The way to everything: what was written lately, every notebook, and looking
/// for words.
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

/// The chats that are in no notebook.
final class ReadingLooseChats extends ReadingPlace {
  const ReadingLooseChats();
}

/// Looking for words in all the notes.
final class ReadingSearch extends ReadingPlace {
  const ReadingSearch();
}

/// What is on the page being read, to go to.
final class ReadingContents extends ReadingPlace {
  const ReadingContents();
}

/// Where the person is: at what they read, and over it, while they look for
/// something else to read, the way to that.
@immutable
class ReadingAt {
  const ReadingAt({this.read, this.way});

  /// The page or chat in view; null before the first is opened.
  final ReadingPlace? read;

  /// What the layer shows; null while it is away.
  final ReadingPlace? way;

  @override
  bool operator ==(Object other) =>
      other is ReadingAt && other.read == read && other.way == way;

  @override
  int get hashCode => Object.hash(read, way);
}

/// Where the person has been, the last being where they are: Android's back
/// goes to the one before it, a step at a time.
///
/// It starts at the page read last; or before the first, at the way to one.
class ReadingPlaces extends Notifier<List<ReadingAt>> {
  /// How many places are kept to go back through.
  static const int _kept = 50;

  @override
  List<ReadingAt> build() {
    // The page read last is known once the preferences have been read.
    ref.watch(preferencesProvider.select((read) => read.isLoading));
    final tab = ref.read(tabsProvider).notes;
    return <ReadingAt>[
      if (tab.pageId case final page?)
        ReadingAt(
          read: ReadingPage(
            page,
            notebookId: tab.notebookId,
            sectionId: tab.sectionId,
          ),
        )
      else
        const ReadingAt(way: ReadingShelf()),
    ];
  }

  /// Goes to [place]: something to read, the layer going; or in the layer, over
  /// what is being read.
  void go(ReadingPlace place) {
    final at = state.last;
    if (place.isRead && place == at.read) return putAway();
    final next = place.isRead
        ? ReadingAt(read: place)
        : ReadingAt(read: at.read, way: place);
    if (next == at) return;
    state = <ReadingAt>[...state.skip(state.length >= _kept ? 1 : 0), next];
  }

  /// Puts the layer away, to what is being read. It is not gone back to then.
  void putAway() {
    final read = state.last.read;
    if (read == null || state.last.way == null) return;
    final before = state.lastIndexWhere((at) => at.way == null);
    state = before >= 0 && state[before].read == read
        ? state.sublist(0, before + 1)
        : <ReadingAt>[ReadingAt(read: read)];
  }

  /// Goes to the place before this one; false at the first.
  bool back() {
    if (state.length == 1) return false;
    final from = state.last.read;
    state = state.sublist(0, state.length - 1);
    // Back on a page, it is the page the tab shows: the one opened next
    // time.
    if (state.last.read
        case ReadingPage(:final id, :final notebookId, :final sectionId)
        when state.last.read != from) {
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
}

final readingPlacesProvider = NotifierProvider<ReadingPlaces, List<ReadingAt>>(
  ReadingPlaces.new,
);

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
    unawaited(unfoldTo(_reading.read, notebookId, sectionId));
    _places.go(ReadingNotebook(notebookId));
  }

  @override
  void openNotebook(String notebookId) =>
      _places.go(ReadingNotebook(notebookId));
}
