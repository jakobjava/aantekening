/// A conversation as it is shown: what the person asked, and what the
/// agent answered, thought, called and asked leave for, in order.
library;

import 'agent_event.dart';

/// One thing in a conversation.
sealed class ChatItem {
  const ChatItem();
}

/// What the person asked.
final class ChatPrompt extends ChatItem {
  const ChatPrompt(this.text);

  final String text;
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

  /// With [text] asked.
  Transcript asked(String text) =>
      _with(<ChatItem>[...items, ChatPrompt(text)]);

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
