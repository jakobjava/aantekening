/// A conversation as it is shown: what the person asked, and what the
/// agent answered, thought, called and asked leave for, in order.
library;

import 'agent_event.dart';

/// One thing in a conversation.
sealed class ChatItem {
  const ChatItem();
}

/// What the person asked, and when, in milliseconds since the epoch, if
/// that was kept.
final class ChatPrompt extends ChatItem {
  const ChatPrompt(this.text, {this.at});

  final String text;
  final int? at;
}

/// What the agent answered, in Markdown.
final class ChatAnswer extends ChatItem {
  const ChatAnswer(this.text);

  final String text;
}

/// What the agent thought before it answered.
final class ChatThinking extends ChatItem {
  const ChatThinking(this.text);

  final String text;
}

/// A tool the agent called.
final class ChatTool extends ChatItem {
  const ChatTool(this.call);

  final ToolCall call;
}

/// Leave the agent asked for: while [open], to be answered; then with the
/// [answer] given, or none if it was stopped first.
final class ChatQuestion extends ChatItem {
  const ChatQuestion(this.request, {this.open = true, this.answer});

  final PermissionRequest request;
  final bool open;
  final PermissionChoice? answer;
}

/// Something that went wrong.
final class ChatProblem extends ChatItem {
  const ChatProblem(this.message);

  final String message;
}

/// A turn ended: how long it [took], in milliseconds, why it ended, and the
/// pages and files, by id, the agent [read], [made] and [changed] in it.
final class ChatDone extends ChatItem {
  const ChatDone({
    required this.took,
    this.reason = StopReason.answered,
    this.read = const <String>[],
    this.made = const <String>[],
    this.changed = const <String>[],
  });

  final int took;
  final StopReason reason;
  final List<String> read;
  final List<String> made;
  final List<String> changed;
}

/// A turn of the conversation: what was asked, all that came of it in
/// order — what the agent said, thought and called, the leave it asked,
/// what went wrong — and how it ended, once it has.
final class ChatRound {
  const ChatRound({this.prompt, this.items = const <ChatItem>[], this.done});

  /// Null for what came before anything was asked: a problem starting.
  final ChatPrompt? prompt;
  final List<ChatItem> items;
  final ChatDone? done;

  /// What it answered, its parts joined.
  String get answer => <String>[
    for (final item in items)
      if (item is ChatAnswer && item.text.trim().isNotEmpty) item.text.trim(),
  ].join('\n\n');

  /// The tools it called, in order.
  List<ToolCall> get tools => <ToolCall>[
    for (final item in items)
      if (item is ChatTool) item.call,
  ];

  /// Whether it did anything but answer: thought, or called a tool.
  bool get worked => items.any(
    (item) => item is ChatTool || item is ChatThinking || item is ChatQuestion,
  );
}

/// A conversation, as it is shown; each change gives another.
final class Transcript {
  const Transcript([this.items = const <ChatItem>[]]);

  final List<ChatItem> items;

  bool get isEmpty => items.isEmpty;

  /// The requests for leave still to be answered.
  Iterable<PermissionRequest> get open => <PermissionRequest>[
    for (final item in items)
      if (item is ChatQuestion && item.open) item.request,
  ];

  Transcript _with(List<ChatItem> items) => Transcript(items);

  /// With [text] asked, [at] then.
  Transcript asked(String text, {int? at}) =>
      _with(<ChatItem>[...items, ChatPrompt(text, at: at)]);

  /// With the turn ended, as [done] says.
  Transcript finished(ChatDone done) => _with(<ChatItem>[...items, done]);

  /// The conversation, turn by turn.
  List<ChatRound> get rounds {
    final rounds = <ChatRound>[];
    ChatPrompt? prompt;
    var current = <ChatItem>[];
    ChatDone? done;
    void close() {
      if (prompt != null || current.isNotEmpty || done != null) {
        rounds.add(ChatRound(prompt: prompt, items: current, done: done));
      }
    }

    for (final item in items) {
      switch (item) {
        case final ChatPrompt asked:
          close();
          prompt = asked;
          current = <ChatItem>[];
          done = null;
        case final ChatDone ended:
          done = ended;
        default:
          current.add(item);
      }
    }
    close();
    return rounds;
  }

  /// With [message], a problem.
  Transcript withProblem(String message) =>
      _with(<ChatItem>[...items, ChatProblem(message)]);

  /// With what [event] tells.
  Transcript told(AgentEvent event) => switch (event) {
    AgentText(:final text) => _added(
      text,
      (item) => item is ChatAnswer ? item.text : null,
      ChatAnswer.new,
    ),
    AgentThought(:final text) => _added(
      text,
      (item) => item is ChatThinking ? item.text : null,
      ChatThinking.new,
    ),
    AgentTool(:final call) => _tool(call),
    AgentAsks(:final request) => _with(<ChatItem>[
      ...items,
      ChatQuestion(request),
    ]),
    AgentFailed(:final message) => withProblem(message),
    // A turn over leaves nothing to answer: what was asked and not answered
    // was stopped first.
    AgentDone() => open.isEmpty ? this : _closed(null),
    AgentOptions() => this,
  };

  /// With [text] added to the last item, if [textOf] gives its text, or
  /// else as a new one, [make].
  Transcript _added(
    String text,
    String? Function(ChatItem item) textOf,
    ChatItem Function(String text) make,
  ) {
    final last = items.isEmpty ? null : textOf(items.last);
    return _with(<ChatItem>[
      if (last == null) ...items else ...items.take(items.length - 1),
      make((last ?? '') + text),
    ]);
  }

  Transcript _tool(ToolCall call) {
    for (var i = items.length - 1; i >= 0; i--) {
      final item = items[i];
      if (item is ChatTool && item.call.id == call.id) {
        return _with(<ChatItem>[...items]..[i] = ChatTool(call));
      }
    }
    return _with(<ChatItem>[...items, ChatTool(call)]);
  }

  /// With [request] answered [choice].
  Transcript answered(PermissionRequest request, PermissionChoice? choice) =>
      _with(<ChatItem>[
        for (final item in items)
          item is ChatQuestion && identical(item.request, request)
              ? ChatQuestion(request, open: false, answer: choice)
              : item,
      ]);

  /// With every request still open closed, answered [choice].
  Transcript _closed(PermissionChoice? choice) => _with(<ChatItem>[
    for (final item in items)
      item is ChatQuestion && item.open
          ? ChatQuestion(item.request, open: false, answer: choice)
          : item,
  ]);
}

/// A conversation kept between runs of the app: as JSON, and back.
///
/// What is kept is what is shown. A tool still running, or a request for
/// leave still open, is kept as it was ended: by the app closing.
abstract final class TranscriptJson {
  /// How many items are kept at most, the latest.
  static const int kept = 400;

  static List<Object?> encode(Transcript transcript) => <Object?>[
    for (final item
        in transcript.items.length > kept
            ? transcript.items.skip(transcript.items.length - kept)
            : transcript.items)
      switch (item) {
        ChatPrompt(:final text, :final at) => <String, Object?>{
          'prompt': text,
          'at': ?at,
        },
        ChatDone(
          :final took,
          :final reason,
          :final read,
          :final made,
          :final changed,
        ) =>
          <String, Object?>{
            'done': took,
            if (reason != StopReason.answered) 'reason': reason.name,
            if (read.isNotEmpty) 'read': read,
            if (made.isNotEmpty) 'made': made,
            if (changed.isNotEmpty) 'changed': changed,
          },
        ChatAnswer(:final text) => <String, Object?>{'answer': text},
        ChatThinking(:final text) => <String, Object?>{'thinking': text},
        ChatProblem(:final message) => <String, Object?>{'problem': message},
        ChatTool(:final call) => <String, Object?>{'tool': _call(call)},
        ChatQuestion(:final request, :final answer) => <String, Object?>{
          'question': _call(request.tool),
          'chosen': ?answer?.label,
        },
      },
  ];

  static Map<String, Object?> _call(ToolCall call) => <String, Object?>{
    'id': call.id,
    'title': call.title,
    'kind': call.kind.name,
    'status': call.status.name,
    'detail': ?call.detail,
  };

  /// The conversation [json] keeps; what is not understood is left out.
  static Transcript decode(Object? json) {
    if (json is! List<Object?>) return const Transcript();
    return Transcript(<ChatItem>[for (final raw in json) ?_item(raw)]);
  }

  static ChatItem? _item(Object? raw) => switch (raw) {
    {'prompt': final String text} => ChatPrompt(
      text,
      at: switch (raw['at']) {
        final int at => at,
        _ => null,
      },
    ),
    {'done': final int took} => ChatDone(
      took: took,
      reason:
          StopReason.values.asNameMap()[raw['reason']] ?? StopReason.answered,
      read: _ids(raw['read']),
      made: _ids(raw['made']),
      changed: _ids(raw['changed']),
    ),
    {'answer': final String text} => ChatAnswer(text),
    {'thinking': final String text} => ChatThinking(text),
    {'problem': final String message} => ChatProblem(message),
    {'tool': final Object? call} => switch (_toolOf(call)) {
      final call? => ChatTool(
        call.status == ToolStatus.waiting || call.status == ToolStatus.running
            ? call.copyWith(status: ToolStatus.failed)
            : call,
      ),
      null => null,
    },
    {'question': final Object? call} => switch (_toolOf(call)) {
      final call? => ChatQuestion(
        PermissionRequest(
          id: '',
          tool: call,
          choices: const <PermissionChoice>[],
        ),
        open: false,
        answer: switch (raw['chosen']) {
          final String label => PermissionChoice(
            id: '',
            label: label,
            kind: PermissionKind.allowOnce,
          ),
          _ => null,
        },
      ),
      null => null,
    },
    _ => null,
  };

  static List<String> _ids(Object? raw) => <String>[
    if (raw is List<Object?>) ...raw.whereType<String>(),
  ];

  static ToolCall? _toolOf(Object? raw) => switch (raw) {
    {'id': final String id, 'title': final String title} => ToolCall(
      id: id,
      title: title,
      kind: ToolKind.values.asNameMap()[raw['kind']] ?? ToolKind.other,
      status: ToolStatus.values.asNameMap()[raw['status']] ?? ToolStatus.done,
      detail: raw['detail'] as String?,
    ),
    _ => null,
  };
}
