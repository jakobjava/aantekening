/// Two agents at work on the same notes, each with a server of its own, as
/// two chats of the app have them (ADR 77).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The server as an agent starts it: a program, spoken to in lines.
final class _Agent {
  _Agent._(this._process) {
    _process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          final said = jsonDecode(line) as Map<String, Object?>;
          _waiting.remove(said['id'])?.complete(said);
        });
    _process.stderr.transform(utf8.decoder).listen(_complaints.write);
  }

  static Future<_Agent> start(String notes, Directory root) async {
    final agent = _Agent._(
      await Process.start(
        Platform.resolvedExecutable,
        <String>['run', 'bin/aantekening_mcp.dart', '--notes', notes],
        environment: <String, String>{
          // Its index is made there, not beside the person's own.
          'XDG_CACHE_HOME': p.join(root.path, 'cache'),
          'LOCALAPPDATA': p.join(root.path, 'cache'),
        },
      ),
    );
    await agent.ask('initialize', <String, Object?>{
      'protocolVersion': '2025-06-18',
      'clientInfo': <String, Object?>{'name': 'claude-code', 'version': '2'},
    });
    return agent;
  }

  final Process _process;
  final StringBuffer _complaints = StringBuffer();
  final Map<Object?, Completer<Map<String, Object?>>> _waiting =
      <Object?, Completer<Map<String, Object?>>>{};
  int _asked = 0;

  Future<Map<String, Object?>> ask(String method, Map<String, Object?> what) {
    final id = _asked++;
    final answer = _waiting[id] = Completer<Map<String, Object?>>();
    _process.stdin.writeln(
      jsonEncode(<String, Object?>{
        'jsonrpc': '2.0',
        'id': id,
        'method': method,
        'params': what,
      }),
    );
    return answer.future.timeout(
      const Duration(seconds: 40),
      onTimeout: () => fail('No answer to $method: $_complaints'),
    );
  }

  /// Writes [text] in a box of its own on the page [pageId].
  Future<void> write(String pageId, String text) async {
    final answer = await ask('tools/call', <String, Object?>{
      'name': 'edit_page',
      'arguments': <String, Object?>{
        'page_id': pageId,
        'why': 'a test',
        'edits': <Object?>[
          <String, Object?>{'add_box': true, 'content': text},
        ],
      },
    });
    final result = answer['result']! as Map<String, Object?>;
    expect(result['isError'], isNot(true), reason: '$result');
  }

  Future<void> stop() async {
    await _process.stdin.close();
    await _process.exitCode;
  }
}

void main() {
  test('two agents changing one page at once both change it, and leave no '
      'other version of it', () async {
    final root = Directory.systemTemp.createTempSync('aantekening_two_');
    addTearDown(() => root.deleteSync(recursive: true));
    final notes = p.join(root.path, 'Notes');
    final app = await AantekeningStore.open(
      notesFolder: notes,
      indexFolder: p.join(root.path, 'app-index'),
      automatic: false,
    );
    addTearDown(app.close);
    final physics = await app.library.createNotebook(title: 'Physics');
    final section = await app.library.createSection(
      notebookId: physics.id,
      title: 'Mechanics',
    );
    final page = await app.pages.createPage(
      sectionId: section.id,
      title: 'Forces',
    );
    await app.pages.saveDocument(page.id, PageDocument.empty(id: page.id));
    await app.pages.idle;
    await app.mirror!.flush();

    final agents = <_Agent>[
      for (var i = 0; i < 2; i++) await _Agent.start(notes, root),
    ];
    await Future.wait(<Future<void>>[
      for (final (index, agent) in agents.indexed)
        () async {
          for (var i = 0; i < 12; i++) {
            await agent.write(page.id, 'agent$index-$i.');
          }
        }(),
    ]);
    await Future.wait(<Future<void>>[for (final agent in agents) agent.stop()]);

    await app.mirror!.scan();
    expect(
      (await app.pages.listPages(section.id)).map((page) => page.title),
      <String>['Forces'],
    );
    final text = (await app.pages.loadDocument(page.id))!.extractSearchText();
    for (var i = 0; i < 12; i++) {
      expect(text, contains('agent0-$i.'));
      expect(text, contains('agent1-$i.'));
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
