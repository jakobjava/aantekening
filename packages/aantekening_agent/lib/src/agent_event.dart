/// What an agent tells as it works, whichever agent it is: its answer and
/// its thoughts as they come, the tools it calls, what it asks leave for,
/// and that its turn is over.
library;

/// Something an agent tells, as it tells it.
sealed class AgentEvent {
  const AgentEvent();
}

/// A piece of its answer, to follow what came before it.
final class AgentText extends AgentEvent {
  const AgentText(this.text);

  final String text;
}

/// A piece of what it thinks before it answers.
final class AgentThought extends AgentEvent {
  const AgentThought(this.text);

  final String text;
}

/// A tool it calls, as it is called, or as the call goes on: the same
/// [ToolCall.id] again tells of the same call.
final class AgentTool extends AgentEvent {
  const AgentTool(this.call);

  final ToolCall call;
}

/// It asks leave to do something, and waits until it is answered
/// (`AgentSession.answer`).
final class AgentAsks extends AgentEvent {
  const AgentAsks(this.request);

  final PermissionRequest request;
}

/// What can be chosen about it — its model, how hard it thinks — as it is
/// now.
final class AgentOptions extends AgentEvent {
  const AgentOptions(this.options);

  final List<AgentOption> options;
}

/// Its turn is over: it has answered, been stopped, or given up.
final class AgentDone extends AgentEvent {
  const AgentDone(this.reason);

  final StopReason reason;
}

/// Something went wrong: what it said, or that it stopped running.
final class AgentFailed extends AgentEvent {
  const AgentFailed(this.message);

  final String message;
}

/// Why a turn ended.
enum StopReason {
  /// It answered.
  answered,

  /// It was stopped.
  stopped,

  /// It had said as much as it may in one answer.
  tooLong,

  /// It would not answer.
  refused,

  /// It went wrong.
  failed,
}

/// What a tool does, as far as is shown.
enum ToolKind { read, edit, delete, move, search, execute, think, fetch, other }

/// How far a tool's call has come.
enum ToolStatus {
  /// Called, not yet running: waiting for leave, say.
  waiting,
  running,
  done,
  failed,
}

/// A call of a tool: what it is called, what it is called on, and how far
/// it has come.
final class ToolCall {
  const ToolCall({
    required this.id,
    required this.title,
    this.kind = ToolKind.other,
    this.status = ToolStatus.waiting,
    this.detail,
  });

  final String id;

  /// What it does, in a few words: "Read", "list_notebooks".
  final String title;
  final ToolKind kind;
  final ToolStatus status;

  /// What it is done to: a file, a command, a search, in one line.
  final String? detail;

  ToolCall copyWith({
    String? title,
    ToolKind? kind,
    ToolStatus? status,
    String? detail,
  }) => ToolCall(
    id: id,
    title: title ?? this.title,
    kind: kind ?? this.kind,
    status: status ?? this.status,
    detail: detail ?? this.detail,
  );
}

/// What answering a request for leave does.
enum PermissionKind { allowOnce, allowAlways, rejectOnce, rejectAlways }

/// One answer a request for leave can be given.
final class PermissionChoice {
  const PermissionChoice({
    required this.id,
    required this.label,
    required this.kind,
  });

  final String id;
  final String label;
  final PermissionKind kind;

  bool get allows =>
      kind == PermissionKind.allowOnce || kind == PermissionKind.allowAlways;
}

/// The agent asks leave to call a tool, and is told by one of [choices].
final class PermissionRequest {
  const PermissionRequest({
    required this.id,
    required this.tool,
    required this.choices,
  });

  /// Which request this is, to answer it by.
  final String id;

  /// The call it asks leave for.
  final ToolCall tool;
  final List<PermissionChoice> choices;
}

/// Something about an agent that can be chosen: [id], shown as [name], is
/// [value] now, out of [choices].
final class AgentOption {
  const AgentOption({
    required this.id,
    required this.name,
    required this.value,
    required this.choices,
    this.atStart = false,
  });

  final String id;
  final String name;
  final String value;
  final List<({String value, String name})> choices;

  /// Whether it is set only as the agent starts: choosing it starts the
  /// agent again, the conversation taken up where it was.
  final bool atStart;

  /// What [value] is called; the value itself if it is not among them.
  String get valueName => choices
      .firstWhere(
        (choice) => choice.value == value,
        orElse: () => (value: value, name: value),
      )
      .name;

  AgentOption withValue(String value) => AgentOption(
    id: id,
    name: name,
    value: value,
    choices: choices,
    atStart: atStart,
  );
}
