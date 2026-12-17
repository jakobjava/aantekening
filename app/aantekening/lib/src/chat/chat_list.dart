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

import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/marks.dart';
import '../look/panel.dart';
import '../look/tones.dart';
import '../providers.dart';
import 'kept_chats.dart';

/// The chats kept, to choose one from: it gives the id of the one chosen.
/// One can be put in the bin from here, as [onForget] does.
class ChatList extends ConsumerStatefulWidget {
  const ChatList({required this.shown, required this.onForget, super.key});

  /// The chat shown now.
  final String shown;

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
    final tones = context.tones;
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
    return Center(
      child: SizedBox(
        width: 480,
        height: math.min(600, MediaQuery.sizeOf(context).height - 80),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const PaneHeader(title: 'Chats'),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 12, 6),
                child: TextField(
                  controller: _query,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: Lettering.body),
                  decoration: const InputDecoration(
                    hintText: 'Find a chat by its words',
                    isDense: true,
                  ),
                ),
              ),
              if (touched.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ChoiceRow<String?>(
                      choices: <String?>[null, ...touched],
                      selected: _notebook,
                      compact: true,
                      labelOf: (id) => id == null ? 'All' : notebooks[id]!,
                      tooltipOf: (id) => id == null
                          ? 'The chats about any notebook, or none'
                          : 'The chats that read or wrote in it',
                      onSelected: (id) => setState(() => _notebook = id),
                    ),
                  ),
                ),
              Divider(height: 1, color: tones.glassRim),
              Expanded(
                child: listed.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          chats.isLoading
                              ? ''
                              : _query.text.trim().isEmpty && _notebook == null
                              ? 'No chats are kept yet.'
                              : 'No chat is about that.',
                          style: TextStyle(
                            fontSize: Lettering.body,
                            color: tones.faint,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(4),
                        itemCount: listed.length,
                        itemBuilder: (context, index) {
                          final (:chat, notebooks: touchedHere) = listed[index];
                          final where = <String>[
                            for (final id in touchedHere) ?notebooks[id],
                          ];
                          return RowTile(
                            title: Text(
                              chat.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              <String>[
                                _agentLabel(chat.agent),
                                whenSaid(
                                  DateTime.fromMillisecondsSinceEpoch(
                                    chat.updatedAt,
                                  ),
                                ),
                                if (where.isNotEmpty) where.join(', '),
                              ].join(' · '),
                              style: TextStyle(
                                fontSize: Lettering.small,
                                color: tones.muted,
                              ),
                            ),
                            selected: chat.id == widget.shown,
                            trailing: MarkButton(
                              MarkShape.close,
                              tooltip: 'Put this chat in the bin',
                              onPressed: () =>
                                  unawaited(widget.onForget(chat.id)),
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
  String two(int n) => n.toString().padLeft(2, '0');
  final time = '${two(at.hour)}:${two(at.minute)}';
  if (at.year == now.year && at.month == now.month && at.day == now.day) {
    return 'today $time';
  }
  return '${at.day}.${at.month}.${at.year} $time';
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
