/// A chat opened in its agent's own app, in a terminal, and taken back
/// (ADR 60): the agent's own app is a door, not a wall.
library;

import 'dart:convert';
import 'dart:io';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../preferences.dart';

/// A terminal to run a command in: its program, and what comes before the
/// command among its arguments.
typedef Terminal = ({String program, List<String> before});

/// The preference naming the terminal, as a command line the command to
/// run follows: `foot`, `alacritty -e`, `~/.config/sway/term.py`.
const String terminalKey = 'chat.terminal';

/// The terminals looked for, in order, if none is named, with what each
/// takes before a command to run.
const List<(String, List<String>)> _terminals = <(String, List<String>)>[
  ('xdg-terminal-exec', <String>[]),
  ('foot', <String>[]),
  ('kitty', <String>[]),
  ('alacritty', <String>['-e']),
  ('ghostty', <String>['-e']),
  ('wezterm', <String>['start', '--']),
  ('gnome-terminal', <String>['--']),
  ('konsole', <String>['-e']),
  ('xfce4-terminal', <String>['-x']),
  ('xterm', <String>['-e']),
];

/// The terminal to run a command in: the one [named] — a command line —
/// else, on Linux, the one `$TERMINAL` names, `xdg-terminal-exec`, or the
/// first of the usual ones there is. On macOS and Windows the system's own
/// is used ([runInTerminal]); null if none is found.
Terminal? findTerminal(String? named, {Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  List<String> words(String line) =>
      line.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  String expanded(String word) => word.startsWith('~/')
      ? p.join(env['HOME'] ?? '', word.substring(2))
      : word;
  if (named != null && named.trim().isNotEmpty) {
    final parts = words(named).map(expanded).toList();
    return (program: parts.first, before: parts.sublist(1));
  }
  List<String> flagsOf(String program) {
    final name = p.basename(program);
    for (final (known, before) in _terminals) {
      if (known == name) return before;
    }
    return const <String>['-e'];
  }

  if (env['TERMINAL'] case final terminal? when terminal.trim().isNotEmpty) {
    final parts = words(terminal).map(expanded).toList();
    final found = findProgram(parts.first, environment: env) ?? parts.first;
    return (
      program: found,
      before: parts.length > 1 ? parts.sublist(1) : flagsOf(found),
    );
  }
  for (final (name, before) in _terminals) {
    if (findProgram(name, environment: env) case final found?) {
      return (program: found, before: before);
    }
  }
  return null;
}

/// Runs [command] — its program first — in a terminal of its own, in
/// [folder], with [environment] set: in the terminal [named], or the one
/// [findTerminal] finds. Throws [ProcessException] if there is none.
Future<void> runInTerminal(
  List<String> command, {
  required String folder,
  Map<String, String> environment = const <String, String>{},
  String? named,
}) async {
  // Set by `env`, so they reach the command whatever the terminal passes
  // on of its own environment.
  final withEnvironment = <String>[
    if (environment.isNotEmpty && !Platform.isWindows) ...<String>[
      'env',
      for (final MapEntry(:key, :value) in environment.entries) '$key=$value',
    ],
    ...command,
  ];
  if (Platform.isMacOS) {
    // Terminal opens a script it is given, in a window of its own.
    final script = File(p.join(folder, 'handover.command'));
    await script.writeAsString(
      '#!/bin/sh\ncd ${_quoted(folder)}\n'
      'exec ${withEnvironment.map(_quoted).join(' ')}\n',
    );
    await Process.run('chmod', <String>['+x', script.path]);
    await Process.start('open', <String>[
      '-a',
      'Terminal',
      script.path,
    ], mode: ProcessStartMode.detached);
    return;
  }
  if (Platform.isWindows) {
    await Process.start(
      'cmd',
      <String>['/c', 'start', '', 'cmd', '/k', ...command],
      workingDirectory: folder,
      environment: environment,
      mode: ProcessStartMode.detached,
    );
    return;
  }
  final terminal = findTerminal(named);
  if (terminal == null) {
    throw const ProcessException(
      'terminal',
      <String>[],
      'No terminal was found; name one in the settings.',
    );
  }
  await Process.start(
    terminal.program,
    <String>[...terminal.before, ...withEnvironment],
    workingDirectory: folder,
    mode: ProcessStartMode.detached,
  );
}

String _quoted(String word) => "'${word.replaceAll("'", r"'\''")}'";

/// The terminal named in the settings, if one is.
String? namedTerminal(Ref ref) =>
    switch (ref.read(preferencesProvider).value?[terminalKey]) {
      final String named when named.trim().isNotEmpty => named,
      _ => null,
    };

/// What [kind] keeps of conversation [conversation], had in [folder], as
/// a chat shows it; null if it cannot be read.
Future<List<ChatItem>?> agentRecord(
  AgentKind kind, {
  required String conversation,
  required String folder,
}) async {
  try {
    switch (kind) {
      case AgentKind.claudeCode:
        final home =
            Platform.environment['CLAUDE_CONFIG_DIR'] ??
            p.join(
              Platform.environment['HOME'] ??
                  Platform.environment['USERPROFILE'] ??
                  '',
              '.claude',
            );
        final file = File(claudeCodeRecordPath(home, folder, conversation));
        if (!await file.exists()) return null;
        return claudeCodeRecord(await file.readAsString());
      case AgentKind.openCode:
        final program = findProgram(kind.program);
        if (program == null) return null;
        final exported = await Process.run(program, <String>[
          'session',
          'export',
          conversation,
        ], workingDirectory: folder).timeout(const Duration(seconds: 30));
        if (exported.exitCode != 0) return null;
        return opencodeRecord(jsonDecode(exported.stdout as String));
    }
  } on Object catch (error) {
    debugPrint('What ${kind.label} kept could not be read: $error');
    return null;
  }
}
