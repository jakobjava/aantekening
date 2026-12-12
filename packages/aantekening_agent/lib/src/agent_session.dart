/// A conversation with an agent, whichever protocol it speaks.
library;

import 'dart:async';

import 'agent_channel.dart';
import 'agent_event.dart';

/// A conversation with an agent running on this computer: started, then
/// asked one thing at a time, what it tells coming as [events].
abstract base class AgentSession {
  AgentSession(this.channel);

  /// The line to it.
  final AgentChannel channel;

  // Told as soon as it is, so that what is told while a call is answered
  // is heard before the call's answer is.
  final StreamController<AgentEvent> _events =
      StreamController<AgentEvent>.broadcast(sync: true);

  /// What it tells, as it tells it.
  Stream<AgentEvent> get events => _events.stream;

  /// Tells [event] to those listening.
  void tell(AgentEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  /// Whether the agent has stopped running, and can be asked nothing more.
  bool get ended;

  /// What the agent knows this conversation by, to take it up again
  /// later; null until it has said, or if it cannot be taken up.
  String? get conversationId => null;

  /// Whether it took up the conversation it was started to, rather than
  /// beginning a new one.
  bool get resumed => false;

  /// Makes ready to be asked: throws [AgentUnavailable] if it cannot be.
  Future<void> start();

  /// Asks it [text] — after [context], what it is told without the person
  /// seeing it: the page open, say. Completes when its turn is over, which
  /// is also told ([AgentDone]).
  Future<void> ask(String text, {String? context});

  /// Stops what it is doing; the turn ends, as [StopReason.stopped].
  void stop();

  /// Answers [request] with the choice [choice], or, null, with none: it
  /// was stopped before it was answered.
  void answer(PermissionRequest request, String? choice);

  /// Sets its option [id] to [value].
  Future<void> choose(String id, String value);

  /// Ends the conversation, and the agent with it.
  Future<void> close() async {
    await channel.close();
    await _events.close();
  }
}

/// The agent could not be started, or stopped before it could be asked:
/// [message] says why, in words for the person.
final class AgentUnavailable implements Exception {
  const AgentUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Why an agent that stopped did, in words for the person: what it said
/// last of itself, if anything.
String stoppedRunning(String name, String said) => said.isEmpty
    ? '$name stopped running.'
    : '$name stopped running:\n${_lastLines(said)}';

String _lastLines(String text) {
  final lines = text.trim().split('\n');
  return lines.length <= 12
      ? lines.join('\n')
      : lines.sublist(lines.length - 12).join('\n');
}
