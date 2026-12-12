import 'dart:io';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  const setup = AgentSetup(
    workingDirectory: '/work',
    mcpServers: <McpServerLaunch>[
      McpServerLaunch(
        name: 'aantekening',
        command: '/bin/aantekening-mcp',
        arguments: <String>['--notes', '/notes'],
      ),
    ],
  );

  test('opencode is started to speak the Agent Client Protocol', () {
    final command = AgentKind.openCode.command('/bin/opencode', setup);
    expect(command.executable, '/bin/opencode');
    expect(command.arguments, <String>['acp']);
    expect(command.workingDirectory, '/work');
    expect(
      AgentKind.openCode.session(_Silent(), setup),
      isA<AcpSession>().having((s) => s.mcpServers, 'servers', hasLength(1)),
    );
  });

  test('Claude Code is given the notes, their tools allowed', () {
    final arguments = AgentKind.claudeCode
        .command('/bin/claude', setup)
        .arguments;
    final config = arguments[arguments.indexOf('--mcp-config') + 1];
    expect(
      config,
      '{"mcpServers":{"aantekening":{"type":"stdio",'
      '"command":"/bin/aantekening-mcp","args":["--notes","/notes"]}}}',
    );
    final allowed = arguments.indexOf('--allowedTools');
    expect(arguments[allowed + 1], 'mcp__aantekening');
    // What takes many values is ended by what takes none.
    expect(arguments[allowed + 2], '--print');
    expect(
      arguments,
      containsAllInOrder(<String>['--permission-prompt-tool', 'stdio']),
    );
    expect(
      AgentKind.claudeCode.session(_Silent(), setup),
      isA<ClaudeCodeSession>(),
    );
  });

  test('Claude Code takes up a conversation, at the effort chosen', () {
    final arguments = AgentKind.claudeCode
        .command(
          '/bin/claude',
          AgentSetup(
            workingDirectory: setup.workingDirectory,
            mcpServers: setup.mcpServers,
            resume: 'abc',
            effort: 'max',
          ),
        )
        .arguments;
    expect(arguments, containsAllInOrder(<String>['--resume', 'abc']));
    expect(arguments, containsAllInOrder(<String>['--effort', 'max']));
    expect(
      AgentKind.claudeCode.command('/bin/claude', setup).arguments,
      isNot(contains('--resume')),
    );
  });

  group('a program is found', () {
    late Directory root;

    setUp(() => root = Directory.systemTemp.createTempSync('agent_kind_'));
    tearDown(() => root.deleteSync(recursive: true));

    String make(String folder, String name) {
      final file = File(p.join(root.path, folder, name))
        ..createSync(recursive: true);
      return file.path;
    }

    final program = Platform.isWindows ? 'agent.exe' : 'agent';

    test('on the path', () {
      final found = make('bin', program);
      expect(
        findProgram(
          'agent',
          environment: <String, String>{
            'PATH': p.join(root.path, 'bin'),
            'HOME': p.join(root.path, 'home'),
          },
        ),
        found,
      );
    });

    test('where its installer puts it, off the path', () {
      final found = make(p.join('home', '.local', 'bin'), program);
      expect(
        findProgram(
          'agent',
          environment: <String, String>{
            'PATH': p.join(root.path, 'elsewhere'),
            'HOME': p.join(root.path, 'home'),
            'USERPROFILE': p.join(root.path, 'home'),
          },
        ),
        found,
      );
    });

    test('nowhere', () {
      expect(
        findProgram(
          'aantekening-no-such-agent',
          environment: <String, String>{'PATH': root.path},
        ),
        isNull,
      );
    });
  });

  test('a program not found is said to be', () async {
    await expectLater(
      AgentKind.openCode.launch(
        setup,
        environment: const <String, String>{'PATH': '/nowhere'},
      ),
      throwsA(
        isA<AgentUnavailable>().having(
          (error) => error.message,
          'message',
          contains('install it from https://opencode.ai'),
        ),
      ),
    );
  }, skip: _onPath('opencode') ? 'opencode is installed system-wide' : null);

  test('a program run talks over its lines', () async {
    final script = p.join(
      Directory.systemTemp.createTempSync('agent_echo_').path,
      'echo.dart',
    );
    File(script).writeAsStringSync('''
import 'dart:io';
void main() {
  stderr.writeln('starting');
  stdin.listen((bytes) => stdout.add(bytes));
}
''');
    final channel = await ProcessChannel.start(
      AgentCommand(
        executable: Platform.resolvedExecutable,
        arguments: <String>[script],
        workingDirectory: p.dirname(script),
      ),
    );
    final first = channel.lines.first;
    channel.send('{"hello":1}');
    expect(await first, '{"hello":1}');
    for (var i = 0; i < 100 && channel.said.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(channel.said, 'starting');
    await channel.close();
    File(script).parent.deleteSync(recursive: true);
  });
}

bool _onPath(String program) =>
    !Platform.isWindows &&
    <String>[
      '/usr/bin',
      '/usr/local/bin',
      '/opt/homebrew/bin',
    ].any((folder) => File(p.join(folder, program)).existsSync());

/// A channel nothing comes over.
final class _Silent implements AgentChannel {
  @override
  Stream<String> get lines => const Stream<String>.empty();

  @override
  String get said => '';

  @override
  void send(String line) {}

  @override
  Future<void> close() async {}
}
