/// The chats kept with the notes, to go back to one (ADR 60): all of them,
/// the latest first, found by their words or by the notebooks they
/// touched.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/controls.dart';
import '../look/dates.dart';
import '../look/fields.dart';
import '../look/marks.dart';
import '../look/palette.dart';
import '../look/panel.dart';
import '../look/thing_icons.dart';
import '../providers.dart';
import 'chat_news.dart';
import 'kept_chats.dart';

/// The chats kept, to choose one from: it gives the id of the one chosen.
/// One can be put in the bin from here, as [onForget] does.
class ChatList extends ConsumerStatefulWidget {
  const ChatList({required this.shown, required this.onForget, super.key});

  /// The chat in view, if one is.
  final String? shown;

  /// Puts a chat in the bin.
  final Future<void> Function(String id) onForget;

  @override
  ConsumerState<ChatList> createState() => _ChatListState();
}

class _ChatListState extends ConsumerState<ChatList> {
  final TextEditingController _query = TextEditingController();
  String? _notebook;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = (query: _query.text, notebookId: _notebook);
    final chats = ref.watch(keptChatsProvider(filter));
    final everywhere = ref.watch(
      keptChatsProvider((query: '', notebookId: null)),
    );
    final notebooks = <String, String>{
      for (final notebook
          in ref.watch(notebooksProvider).value ?? const <Notebook>[])
        notebook.id: notebook.title,
    };
    // Only the notebooks some chat touched are offered.
    final touched =
        <String>{
            for (final chat in everywhere.value ?? const <KeptChat>[])
              ...chat.notebooks,
          }.where(notebooks.containsKey).toList()
          ..sort((a, b) => notebooks[a]!.compareTo(notebooks[b]!));
    final listed = chats.value ?? const <KeptChat>[];
    final news = ref.watch(chatNewsProvider);
    return Center(
      child: SizedBox(
        width: 480,
        height: math.min(600, MediaQuery.sizeOf(context).height - 80),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TypeLine(
                label: 'Find a chat by its words',
                bare: true,
                padding: Sizes.panelPadding,
                controller: _query,
                autofocus: true,
                onChanged: (_) => setState(() {}),
              ),
              if (touched.isNotEmpty)
                Padding(
                  // A tab's words begin where the rows' do.
                  padding: const EdgeInsets.fromLTRB(7, 6, 7, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TabRow<String?>(
                      choices: <String?>[null, ...touched],
                      selected: _notebook,
                      labelOf: (id) => id == null ? 'All' : notebooks[id]!,
                      tooltipOf: (id) => id == null
                          ? 'The chats about any notebook, or none'
                          : 'The chats that read or wrote in it',
                      onSelected: (id) => setState(() => _notebook = id),
                    ),
                  ),
                ),
              Expanded(
                child: listed.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          chats.isLoading
                              ? ''
                              : _query.text.trim().isEmpty && _notebook == null
                              ? 'No chats are kept yet'
                              : 'No chat is about that',
                          style: Lettering.aside,
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(Sizes.panelRows),
                        itemCount: listed.length,
                        itemBuilder: (context, index) {
                          final (:chat, notebooks: touchedHere) = listed[index];
                          final where = <String>[
                            for (final id in touchedHere) ?notebooks[id],
                          ];
                          return RowTile(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            leading: const ThingIcon(Thing.chat),
                            title: Text(
                              chat.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              <String>[
                                _agentLabel(chat.agent),
                                ?news[chat.id]?.said,
                                whenSaid(
                                  DateTime.fromMillisecondsSinceEpoch(
                                    chat.updatedAt,
                                  ),
                                ),
                                if (where.isNotEmpty) where.join(', '),
                              ].join(' · '),
                            ),
                            selected: chat.id == widget.shown,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                ChatNewsMark(
                                  chat.id,
                                  padding: const EdgeInsets.only(right: 8),
                                ),
                                MarkButton(
                                  MarkShape.close,
                                  tooltip: 'Put this chat in the bin',
                                  onPressed: () =>
                                      unawaited(widget.onForget(chat.id)),
                                ),
                              ],
                            ),
                            onTap: () => Navigator.of(context).pop(chat.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _agentLabel(String agent) =>
      AgentKind.values.asNameMap()[agent]?.label ?? agent;
}

/// When [at] was, as the list of chats says it.
String whenSaid(DateTime at) {
  final now = DateTime.now();
  final time = timeOf(at);
  if (at.year == now.year && at.month == now.month && at.day == now.day) {
    return 'today $time';
  }
  return '${dateOf(at)}, $time';
}

/// The pages and files [ids] names that are still there, as the chat shows
/// what it made: each a page or a file, with its name.
final madeProvider = FutureProvider.autoDispose.family<List<TreeNode>, String>((
  ref,
  ids,
) async {
  ref.watch(libraryRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  final made = <TreeNode>[];
  for (final id in ids.split(',')) {
    if (id.isEmpty) continue;
    final page = await store.pages.findPage(id);
    if (page != null) {
      if (!page.isDeleted) made.add(page);
      continue;
    }
    final file = await store.files.findFile(id);
    if (file != null && !file.isDeleted) made.add(file);
  }
  return made;
});
