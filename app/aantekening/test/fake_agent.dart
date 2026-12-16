/// An agent played by a test: started at once, answering as it is told
/// to, and keeping what it was asked, told and set.
library;

import 'dart:async';

import 'package:aantekening/src/chat/chat.dart';
import 'package:aantekening_agent/aantekening_agent.dart';

/// What a [FakeAgent] does when asked [text]: tells what it answers, and
/// ends its turn — by default, at once, saying it was asked.
typedef FakeTurn = Future<void> Function(
  FakeAgent agent,
  String text,
  String? context,
);

final class FakeAgent extends AgentSession {
  FakeAgent({
    this.options = const <AgentOption>[],
    FakeTurn? turn,
    this.kind = AgentKind.claudeCode,
  }) : _turn = turn ?? _answerAtOnce,
       super(_NoChannel());

  final AgentKind kind;
  List<AgentOption> options;
  final FakeTurn _turn;

  /// What it was asked, with what it was told beside.
  final List<({String text, String? context})> asked =
      <({String text, String? context})>[];
  final List<(PermissionRequest, String?)> answers =
      <(PermissionRequest, String?)>[];
  final List<(String, String)> chosen = <(String, String)>[];
  bool started = false;

  /// The conversation it was started to take up; it takes it up unless
  /// [cannotResume].
  String? resuming;
  bool cannotResume = false;

  /// What it calls its conversation: the one taken up, or its own.
  late final String _conversation =
      (cannotResume ? null : resuming) ??
      'conversation-${identityHashCode(this)}';

  @override
  String? get conversationId => _conversation;

  @override
  bool get resumed => resuming != null && !cannotResume;
  bool stopped = false;
  bool closed = false;

  /// Completed when it is stopped: for a turn that lasts until it is.
  Completer<void> stopping = Completer<void>();

  static Future<void> _answerAtOnce(
    FakeAgent agent,
    String text,
    String? context,
  ) async {
    agent
      ..tell(AgentText('You asked: $text'))
      ..tell(const AgentDone(StopReason.answered));
  }

  @override
  bool get ended => false;

  @override
  Future<void> start() async {
    started = true;
    if (options.isNotEmpty) tell(AgentOptions(options));
  }

  @override
  Future<void> ask(String text, {String? context}) async {
    asked.add((text: text, context: context));
    await _turn(this, text, context);
  }

  @override
  void stop() {
    stopped = true;
    if (!stopping.isCompleted) stopping.complete();
  }

  @override
  void answer(PermissionRequest request, String? choice) =>
      answers.add((request, choice));

  @override
  Future<void> choose(String id, String value) async {
    chosen.add((id, value));
    options = <AgentOption>[
      for (final option in options)
        option.id == id ? option.withValue(value) : option,
    ];
    tell(AgentOptions(options));
  }

  @override
  Future<void> close() async {
    closed = true;
    await super.close();
  }
}

/// Starts [FakeAgent]s, made by [make], keeping each started.
final class FakeAgents {
  FakeAgents([FakeAgent Function(AgentKind kind)? make])
    : _make = make ?? ((kind) => FakeAgent(kind: kind));

  final FakeAgent Function(AgentKind kind) _make;
  final List<FakeAgent> launched = <FakeAgent>[];

  /// What starting one throws instead, while set.
  AgentUnavailable? unavailable;

  /// What the person is told of how it was started.
  String? warning;

  /// What each was started to take up, and with what effort.
  final List<({String? resume, String? effort})> setups =
      <({String? resume, String? effort})>[];

  /// The chat each agent was started for.
  final List<String?> chats = <String?>[];

  AgentLauncher get launcher => (kind, {resume, effort, chat}) async {
    if (unavailable case final unavailable?) throw unavailable;
    final agent = _make(kind)..resuming = resume;
    launched.add(agent);
    setups.add((resume: resume, effort: effort));
    chats.add(chat);
    return (session: agent, warning: warning);
  };
}

/// A model to choose, with a name long enough to be laid out at length.
const AgentOption longModels = AgentOption(
  id: 'model',
  name: 'Model',
  value: 'requesty/very-long-provider-name/a-model-with-a-long-name-2026',
  choices: <({String value, String name})>[
    (
      value: 'requesty/very-long-provider-name/a-model-with-a-long-name-2026',
      name: 'Requesty / A model with a very long name indeed (2026 edition)',
    ),
    (value: 'anthropic/claude-haiku', name: 'Anthropic / Claude Haiku'),
  ],
);

final class _NoChannel implements AgentChannel {
  @override
  Stream<String> get lines => const Stream<String>.empty();

  @override
  String get said => '';

  @override
  void send(String line) {}

  @override
  Future<void> close() async {}
}
