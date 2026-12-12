/// The line an agent is talked with over: its standard input and output,
/// one JSON message to a line.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Lines to and from an agent.
abstract interface class AgentChannel {
  /// What it writes, a line at a time; done when it stops.
  Stream<String> get lines;

  /// Writes [line] to it.
  void send(String line);

  /// The last of what it said of itself on the way — its standard error —
  /// to show why it stopped.
  String get said;

  /// Stops it.
  Future<void> close();
}

/// How an agent is started: the program, its arguments, and the folder it
/// works in.
final class AgentCommand {
  const AgentCommand({
    required this.executable,
    required this.arguments,
    required this.workingDirectory,
    this.environment = const <String, String>{},
  });

  final String executable;
  final List<String> arguments;
  final String workingDirectory;
  final Map<String, String> environment;

  @override
  String toString() => <String>[executable, ...arguments].join(' ');
}

/// An agent run as a program of its own on this computer.
final class ProcessChannel implements AgentChannel {
  ProcessChannel._(this._process) {
    lines = _process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .where((line) => line.trim().isNotEmpty)
        .asBroadcastStream();
    _errors = _process.stderr
        .transform(utf8.decoder)
        .listen(_keep, onError: (Object _) {});
  }

  /// Starts [command]; throws [ProcessException] if it cannot be.
  static Future<ProcessChannel> start(AgentCommand command) async {
    final process = await Process.start(
      command.executable,
      command.arguments,
      workingDirectory: command.workingDirectory,
      environment: command.environment,
      // A script of npm's on Windows (claude.cmd) runs only in a shell.
      runInShell:
          Platform.isWindows &&
          !command.executable.toLowerCase().endsWith('.exe'),
    );
    return ProcessChannel._(process);
  }

  final Process _process;
  late final StreamSubscription<String> _errors;
  String _said = '';
  bool _closed = false;

  /// How much of its standard error is kept.
  static const int _kept = 4000;

  void _keep(String text) {
    final all = _said + text;
    _said = all.length > _kept ? all.substring(all.length - _kept) : all;
  }

  @override
  late final Stream<String> lines;

  @override
  String get said => _said.trim();

  @override
  void send(String line) {
    if (_closed) return;
    try {
      _process.stdin.writeln(line);
    } on Object {
      // It has stopped; its lines end, and that is told.
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _process.stdin.close();
    } on Object {
      // Closed already.
    }
    // Let go of gently, then less so: an agent in the middle of a turn
    // finishes it before it reads that its input has ended.
    Future<bool> exits(int milliseconds) => _process.exitCode
        .then((_) => true)
        .timeout(Duration(milliseconds: milliseconds), onTimeout: () => false);
    if (!await exits(300)) {
      _process.kill();
      if (!await exits(1500)) _process.kill(ProcessSignal.sigkill);
    }
    await _errors.cancel();
  }
}
