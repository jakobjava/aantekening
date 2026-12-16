/// The agents that can be talked with, how each is started, and where it
/// is found on this computer.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'acp_session.dart';
import 'agent_channel.dart';
import 'agent_session.dart';
import 'claude_code_session.dart';

/// A server of tools an agent is given: the notes, say.
final class McpServerLaunch {
  const McpServerLaunch({
    required this.name,
    required this.command,
    this.arguments = const <String>[],
  });

  /// What its tools are known by: `aantekening`.
  final String name;
  final String command;
  final List<String> arguments;
}

/// What an agent is started with, whichever it is: the folder it works in
/// and the servers of tools it is given.
final class AgentSetup {
  const AgentSetup({
    required this.workingDirectory,
    this.mcpServers = const <McpServerLaunch>[],
    this.resume,
    this.effort,
  });

  final String workingDirectory;
  final List<McpServerLaunch> mcpServers;

  /// The conversation to take up again, as [AgentSession.conversationId]
  /// gave it; a new one if null, or if it cannot be.
  final String? resume;

  /// How hard it thinks, for an agent that sets that only as it starts.
  final String? effort;

  AgentSetup withoutResume() => AgentSetup(
    workingDirectory: workingDirectory,
    mcpServers: mcpServers,
    effort: effort,
  );
}

/// The protocols agents are talked with in.
enum AgentProtocol {
  /// The Agent Client Protocol, which editors talk to agents in: opencode
  /// speaks it, and Gemini CLI; Codex and others through an adapter.
  acp,

  /// Claude Code's own stream of JSON, as its SDK runs it.
  claudeCode,
}

/// An agent on this computer that can be talked with: what it is called,
/// the program it is, and how it is talked with.
///
/// Another agent that speaks the Agent Client Protocol is one more of
/// these, its program and the arguments that start it so.
enum AgentKind {
  claudeCode(
    'Claude Code',
    program: 'claude',
    protocol: AgentProtocol.claudeCode,
    site: 'https://claude.com/claude-code',
  ),
  openCode(
    'opencode',
    program: 'opencode',
    protocol: AgentProtocol.acp,
    arguments: <String>['acp'],
    site: 'https://opencode.ai',
  );

  const AgentKind(
    this.label, {
    required this.program,
    required this.protocol,
    required this.site,
    this.arguments = const <String>[],
  });

  final String label;

  /// The name of its program, as it is found on the path.
  final String program;
  final AgentProtocol protocol;

  /// Where it is told how to install it.
  final String site;

  /// What its program is started with to be talked with in [protocol],
  /// for the Agent Client Protocol.
  final List<String> arguments;

  /// The command that starts it, its program found at [executable].
  AgentCommand command(String executable, AgentSetup setup) => AgentCommand(
    executable: executable,
    workingDirectory: setup.workingDirectory,
    arguments: switch (protocol) {
      AgentProtocol.acp => arguments,
      AgentProtocol.claudeCode => <String>[
        // Its options that take many values each come before one that
        // takes none, which ends them.
        if (setup.mcpServers.isNotEmpty) ...<String>[
          '--mcp-config',
          jsonEncode(<String, Object?>{
            'mcpServers': <String, Object?>{
              for (final server in setup.mcpServers)
                server.name: <String, Object?>{
                  'type': 'stdio',
                  'command': server.command,
                  'args': server.arguments,
                },
            },
          }),
          // The notes' own tools need no leave: reading them, and making
          // pages in them, is what it is there for.
          '--allowedTools',
          for (final server in setup.mcpServers) 'mcp__${server.name}',
        ],
        if (setup.resume case final resume?) ...<String>['--resume', resume],
        if (setup.effort case final effort?) ...<String>['--effort', effort],
        '--print',
        '--verbose',
        '--input-format',
        'stream-json',
        '--output-format',
        'stream-json',
        '--include-partial-messages',
        '--permission-prompt-tool',
        'stdio',
      ],
    },
  );

  /// What goes on with the conversation [setup] names, `resume`, in the
  /// agent's own app, as it is run in a terminal (ADR 60): its arguments,
  /// and what its environment is to hold. The notes' server is given it as
  /// in a chat — to opencode in a file of its settings, written by whoever
  /// starts it at [opencodeSettings], holding [opencodeSettingsFor] —
  /// and the notes' tools need no leave there either.
  ({List<String> arguments, Map<String, String> environment}) inOwnApp(
    AgentSetup setup, {
    String? opencodeSettings,
  }) => switch (protocol) {
    AgentProtocol.claudeCode => (
      arguments: <String>[
        if (setup.resume case final resume?) ...<String>['--resume', resume],
        if (setup.effort case final effort?) ...<String>['--effort', effort],
        if (setup.mcpServers.isNotEmpty) ...<String>[
          '--mcp-config',
          jsonEncode(<String, Object?>{
            'mcpServers': <String, Object?>{
              for (final server in setup.mcpServers)
                server.name: <String, Object?>{
                  'type': 'stdio',
                  'command': server.command,
                  'args': server.arguments,
                },
            },
          }),
          '--allowedTools',
          for (final server in setup.mcpServers) 'mcp__${server.name}',
        ],
      ],
      environment: const <String, String>{},
    ),
    AgentProtocol.acp => (
      arguments: <String>[
        if (setup.resume case final resume?) ...<String>['--session', resume],
      ],
      environment: <String, String>{'OPENCODE_CONFIG': ?opencodeSettings},
    ),
  };

  /// The settings that give opencode, run as its own app, the servers
  /// [setup] names.
  static String opencodeSettingsFor(AgentSetup setup) =>
      const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        r'$schema': 'https://opencode.ai/config.json',
        'mcp': <String, Object?>{
          for (final server in setup.mcpServers)
            server.name: <String, Object?>{
              'type': 'local',
              'command': <String>[server.command, ...server.arguments],
              'enabled': true,
            },
        },
      });

  /// A conversation with it over [channel].
  AgentSession session(AgentChannel channel, AgentSetup setup) =>
      switch (protocol) {
        AgentProtocol.acp => AcpSession(
          channel,
          name: label,
          workingDirectory: setup.workingDirectory,
          mcpServers: setup.mcpServers,
          resume: setup.resume,
        ),
        AgentProtocol.claudeCode => ClaudeCodeSession(
          channel,
          resume: setup.resume,
          effort: setup.effort,
        ),
      };

  /// Starts it, and a conversation with it: throws [AgentUnavailable] if
  /// it is not installed or cannot be started.
  Future<AgentSession> launch(
    AgentSetup setup, {
    Map<String, String>? environment,
  }) async {
    final executable = findProgram(program, environment: environment);
    if (executable == null) {
      throw AgentUnavailable(
        '$label is not installed, or not where it can be found: '
        'install it from $site, or put `$program` on the path.',
      );
    }
    final AgentChannel channel;
    try {
      channel = await ProcessChannel.start(command(executable, setup));
    } on ProcessException catch (error) {
      throw AgentUnavailable('$label could not be started: ${error.message}');
    }
    final session = this.session(channel, setup);
    return session;
  }
}

/// Where the program [name] is on this computer: on the path, or where
/// its installers put it — the app may have been started from a menu,
/// which gives it less of a path than a terminal has.
String? findProgram(String name, {Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final windows = Platform.isWindows;
  final home = env['HOME'] ?? env['USERPROFILE'];
  final folders = <String>[
    ...?env['PATH']?.split(windows ? ';' : ':'),
    if (home != null) ...<String>[
      p.join(home, '.local', 'bin'),
      p.join(home, '.opencode', 'bin'),
      p.join(home, '.claude', 'local'),
      p.join(home, '.npm-global', 'bin'),
      p.join(home, '.bun', 'bin'),
    ],
    if (env['APPDATA'] case final appData?) p.join(appData, 'npm'),
    if (!windows) ...<String>[
      '/usr/local/bin',
      '/opt/homebrew/bin',
      '/usr/bin',
    ],
  ];
  final names = windows
      ? <String>['$name.exe', '$name.cmd', '$name.bat']
      : <String>[name];
  for (final folder in folders) {
    if (folder.isEmpty) continue;
    for (final file in names) {
      final path = p.join(folder, file);
      if (FileSystemEntity.isFileSync(path)) return path;
    }
  }
  return null;
}
