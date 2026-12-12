import 'dart:async';
import 'dart:convert';

import 'package:aantekening_agent/aantekening_agent.dart';

/// An agent played by the test: what the session sends is kept in [sent],
/// and what the agent says is said with [say].
final class FakeChannel implements AgentChannel {
  final StreamController<String> _lines = StreamController<String>.broadcast();

  /// Each message sent, decoded.
  final List<Map<String, Object?>> sent = <Map<String, Object?>>[];

  /// Answers to what is sent, as the agent would, before anything else.
  void Function(Map<String, Object?> message)? onSent;

  bool closed = false;

  @override
  Stream<String> get lines => _lines.stream;

  @override
  String said = '';

  @override
  void send(String line) {
    final message = jsonDecode(line) as Map<String, Object?>;
    sent.add(message);
    onSent?.call(message);
  }

  /// The agent writes [message].
  void say(Map<String, Object?> message) => _lines.add(jsonEncode(message));

  /// The agent stops running.
  Future<void> stopRunning() => _lines.close();

  @override
  Future<void> close() async {
    closed = true;
    if (!_lines.isClosed) await _lines.close();
  }

  /// The messages sent with [method].
  Iterable<Map<String, Object?>> calls(String method) =>
      sent.where((message) => message['method'] == method);
}

/// Lets what is under way run.
Future<void> settle() => Future<void>.delayed(Duration.zero);
