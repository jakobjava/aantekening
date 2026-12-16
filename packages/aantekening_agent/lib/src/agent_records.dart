/// What an agent keeps of a conversation, read back: for a chat that went
/// on in the agent's own app to come back to the app whole (ADR 60).
library;

import 'dart:convert';

import 'agent_event.dart';
import 'claude_code_session.dart' show claudeToolKind, toolTitle;
import 'tool_detail.dart';
import 'transcript.dart';

/// Where Claude Code keeps the conversation [conversation] it had in the
/// folder [folder], beneath its own folder [claudeHome] (`~/.claude`): in
/// `projects`, in a folder named by the folder it was had in, each
/// character but a letter or digit a dash.
String claudeCodeRecordPath(
  String claudeHome,
  String folder,
  String conversation,
) {
  final named = folder.replaceAll(RegExp('[^A-Za-z0-9]'), '-');
  return '$claudeHome/projects/$named/$conversation.jsonl';
}

/// The conversation Claude Code's record [jsonl] keeps — a line of JSON to
/// each thing that happened — as a chat shows it: what was asked, thought,
/// answered and called, in order. What it keeps of itself — requests,
/// what tools gave back, notes to itself — is left out.
List<ChatItem> claudeCodeRecord(String jsonl) {
  final items = <ChatItem>[];
  for (final line in const LineSplitter().convert(jsonl)) {
    final Object? entry;
    try {
      entry = jsonDecode(line);
    } on FormatException {
      continue;
    }
    if (entry is! Map<String, Object?>) continue;
    if (entry['isMeta'] == true || entry['isSidechain'] == true) continue;
    final message = entry['message'];
    if (message is! Map<String, Object?>) continue;
    final content = message['content'];
    switch (entry['type']) {
      case 'user':
        final said = switch (content) {
          final String text => text,
          final List<Object?> parts => <String>[
            for (final part in parts)
              if (part case {'type': 'text', 'text': final String text}) text,
          ].join('\n'),
          _ => '',
        };
        final asked = askedIn(said);
        if (asked.isNotEmpty) items.add(ChatPrompt(asked));
      case 'assistant':
        if (content is! List<Object?>) continue;
        for (final part in content) {
          switch (part) {
            case {'type': 'text', 'text': final String text}
                when text.trim().isNotEmpty:
              items.add(ChatAnswer(text));
            case {'type': 'thinking', 'thinking': final String text}
                when text.trim().isNotEmpty:
              items.add(ChatThinking(text));
            case {'type': 'tool_use', 'name': final String name}:
              items.add(
                ChatTool(
                  ToolCall(
                    id: (part['id'] as String?) ?? '',
                    title: toolTitle(name),
                    kind: claudeToolKind(name),
                    status: ToolStatus.done,
                    detail: toolDetail(part['input']),
                  ),
                ),
              );
          }
        }
    }
  }
  return items;
}

/// The conversation opencode's export of a session [json] keeps, as a
/// chat shows it — as far as it is understood: messages with a role, each
/// of parts of text, reasoning and tools.
List<ChatItem> opencodeRecord(Object? json) {
  if (json is! Map<String, Object?>) return const <ChatItem>[];
  final items = <ChatItem>[];
  for (final message in json['messages'] as List<Object?>? ?? const []) {
    if (message is! Map<String, Object?>) continue;
    final info = message['info'];
    final role = switch (info) {
      {'role': final String role} => role,
      _ => message['role'] ?? message['type'],
    };
    final parts = message['parts'];
    if (parts is! List<Object?>) continue;
    for (final part in parts) {
      if (part is! Map<String, Object?>) continue;
      switch ((role, part['type'])) {
        case ('user', 'text'):
          if (part['synthetic'] == true) continue;
          final asked = askedIn(part['text'] as String? ?? '');
          if (asked.isNotEmpty) items.add(ChatPrompt(asked));
        case ('assistant', 'text'):
          final text = part['text'] as String? ?? '';
          if (text.trim().isNotEmpty) items.add(ChatAnswer(text));
        case ('assistant', 'reasoning'):
          final text = part['text'] as String? ?? '';
          if (text.trim().isNotEmpty) items.add(ChatThinking(text));
        case ('assistant', 'tool'):
          final state = part['state'];
          final input = state is Map<String, Object?> ? state['input'] : null;
          final failed =
              state is Map<String, Object?> && state['status'] == 'error';
          items.add(
            ChatTool(
              ToolCall(
                id: (part['callID'] as String?) ?? '',
                title: toolTitle((part['tool'] as String?) ?? 'tool'),
                status: failed ? ToolStatus.failed : ToolStatus.done,
                detail: toolDetail(input),
              ),
            ),
          );
      }
    }
  }
  return items;
}

/// What the person asked in [said], without the line the app puts before
/// each question — which page is open — which the person did not see.
String askedIn(String said) => <String>[
  for (final line in said.split('\n'))
    if (!line.startsWith('[aantekening:')) line,
].join('\n').trim();

/// [kept], what the app shows of a chat, with what [record] — the agent's
/// own record of it — holds beyond it: the questions asked, and all after
/// them, past as many as [kept] holds. Nothing is changed of what was kept.
Transcript continued(Transcript kept, List<ChatItem> record) {
  final asked = kept.items.whereType<ChatPrompt>().length;
  var seen = 0;
  for (var i = 0; i < record.length; i++) {
    if (record[i] is! ChatPrompt) continue;
    if (seen == asked) {
      return Transcript(<ChatItem>[...kept.items, ...record.sublist(i)]);
    }
    seen++;
  }
  return kept;
}
