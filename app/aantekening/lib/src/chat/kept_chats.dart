/// The chats kept with the notes (ADR 60): listed, found by their words
/// and by the notebooks they touched, and counted beside the notes.
library;

import 'dart:io';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../files/notes_location.dart';
import '../preferences.dart';
import '../providers.dart';

/// Bumped when a chat is kept, changed or deleted, here or elsewhere.
final chatsRevisionProvider = NotifierProvider<Revision, int>(Revision.new);

/// A chat as the list of them shows it: and the notebooks it touched.
typedef KeptChat = ({ChatRef chat, Set<String> notebooks});

/// What the list of chats is narrowed to: chats with these words, chats
/// that touched this notebook.
typedef ChatFilter = ({String query, String? notebookId});

/// The chats kept, the latest first, as [ChatFilter] narrows them.
final keptChatsProvider = FutureProvider.autoDispose
    .family<List<KeptChat>, ChatFilter>((ref, filter) async {
      ref
        ..watch(chatsRevisionProvider)
        ..watch(libraryRevisionProvider);
      final store = await ref.watch(storeProvider.future);
      await chatsMovedIn(ref);
      final query = filter.query.trim();
      final chats = await store.chats.listChats(
        query: query.isEmpty ? null : query,
        notebookId: filter.notebookId,
      );
      final notebooks = await store.chats.chatNotebooks();
      return <KeptChat>[
        for (final chat in chats)
          (chat: chat, notebooks: notebooks[chat.id] ?? const <String>{}),
      ];
    });

/// The chats with the words the tab showing is searching for, in their titles
/// or in what was said, the latest first.
final chatSearchProvider = FutureProvider.autoDispose<List<ChatRef>>((
  ref,
) async {
  final query = ref.watch(searchQueryProvider).trim();
  ref.watch(chatsRevisionProvider);
  if (query.isEmpty) return const <ChatRef>[];
  final store = await ref.watch(storeProvider.future);
  return store.chats.listChats(query: query);
});

/// How many chats touched each page, section, file or notebook any did.
final chatCountsProvider = FutureProvider.autoDispose<Map<String, int>>((
  ref,
) async {
  ref
    ..watch(chatsRevisionProvider)
    ..watch(libraryRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  return store.chats.chatCounts();
});

/// The chats out of the bin that touched any of the things [ids] names,
/// joined by commas — a page, a section and its pages.
final chatsAboutProvider = FutureProvider.autoDispose
    .family<List<ChatRef>, String>((ref, ids) async {
      ref
        ..watch(chatsRevisionProvider)
        ..watch(libraryRevisionProvider);
      final store = await ref.watch(storeProvider.future);
      return store.chats.chatsAbout(ids.split(','));
    });

/// Where `aantekening-mcp` tells the app what an agent did in chat [id]
/// (ADR 60): beside the agents' folder, this computer's own.
Future<File> touchedLog(Ref ref, String id) async =>
    File(touchedLogIn(await ref.read(supportFolderProvider.future), id));

/// Where [touchedLog] is, the app's own folder being [support].
String touchedLogIn(String support, String id) =>
    p.join(support, 'chat', 'touched', '$id.jsonl');

/// The name of this computer, as a chat kept says it was had on it.
String get thisComputer {
  try {
    return Platform.localHostname;
  } on Object {
    return 'this computer';
  }
}

/// The preference chats were kept under before they were kept with the
/// notes.
const String _oldChatsKey = 'chat.history';

/// Moves the chats once kept in the preferences into the notes, once: each
/// under a new id, as every file of the notes folder is named by one; the
/// chat shown, if it was one of them, shown still. Gives the new id of each.
Future<Map<String, String>> chatsMovedIn(Ref ref) async {
  final preferences = await ref.read(preferencesProvider.future);
  final store = await ref.read(storeProvider.future);
  return _moving[preferences] ??= _moveIn(store, preferences);
}

/// The moves under way, or done, by the preferences moved from.
final Expando<Future<Map<String, String>>> _moving =
    Expando<Future<Map<String, String>>>();

Future<Map<String, String>> _moveIn(
  AantekeningStore store,
  Preferences preferences,
) async {
  final moved = <String, String>{};
  final old = preferences[_oldChatsKey];
  if (old is! List<Object?> || old.isEmpty) return moved;
  for (final chat in old) {
    if (chat case {
      'id': final String id,
      'agent': final String agent,
      'transcript': final List<Object?> transcript,
    }) {
      final at = switch ((chat as Map<String, Object?>)['at']) {
        final int at => at,
        _ => DateTime.now().millisecondsSinceEpoch,
      };
      final kept = moved[id] = Ulid.generate();
      await store.chats.saveChat(
        ChatRef(
          id: kept,
          agent: agent,
          title: switch (chat['title']) {
            final String title => title,
            _ => 'A chat',
          },
          createdAt: at,
          updatedAt: at,
          conversation: chat['conversation'] as String?,
          computer: thisComputer,
        ),
        transcript,
      );
    }
  }
  await preferences.set(_oldChatsKey, null);
  if (moved[preferences['chat.current']] case final shown?) {
    await preferences.set('chat.current', shown);
  }
  return moved;
}
