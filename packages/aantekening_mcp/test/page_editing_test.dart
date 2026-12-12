import 'dart:io';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_interchange/aantekening_interchange.dart';
import 'package:aantekening_mcp/aantekening_mcp.dart';
import 'package:aantekening_mcp/src/page_editing.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// An agent changing a page there already (ADR 59), as the app then reads
/// it: each call one change, marked as the agent's, which can be undone.
void main() {
  late Directory root;
  late AantekeningStore app;
  late AantekeningStore served;
  late McpServer server;
  late Section section;
  late PageRef forces;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('aantekening_editing_');
    final notes = p.join(root.path, 'Notes');
    app = await AantekeningStore.open(
      notesFolder: notes,
      indexFolder: p.join(root.path, 'app-index'),
      automatic: false,
    );
    final physics = await app.library.createNotebook(title: 'Physics');
    section = await app.library.createSection(
      notebookId: physics.id,
      title: 'Mechanics',
    );
    forces = await app.pages.createPage(sectionId: section.id, title: 'Forces');
    await app.pages.saveDocument(
      forces.id,
      LatexImporter.documentOf(
        LatexText.read(
          r'\section{Laws of motion}'
          '\n\n'
          r'Newton says $F = ma$ for every \textbf{body}.',
        ),
        id: forces.id,
        at: 0,
      ),
    );
    await app.pages.idle;
    await app.mirror!.flush();
    served = await AantekeningStore.open(
      notesFolder: notes,
      indexFolder: p.join(root.path, 'server-index'),
      automatic: false,
    );
    late final McpServer made;
    made = McpServer(
      name: 'aantekening',
      version: 'test',
      tools: NoteTools(served, client: () => made.clientName).tools,
    );
    server = made;
    await server.handle(<String, Object?>{
      'jsonrpc': '2.0',
      'id': 0,
      'method': 'initialize',
      'params': <String, Object?>{
        'protocolVersion': '2025-06-18',
        'clientInfo': <String, Object?>{'name': 'claude-code', 'version': '2'},
      },
    });
  });

  tearDown(() async {
    await served.close();
    await app.close();
    root.deleteSync(recursive: true);
  });

  var ids = 0;

  Future<(String, bool)> call(
    String name,
    Map<String, Object?> arguments,
  ) async {
    final answered = (await server.handle(<String, Object?>{
      'jsonrpc': '2.0',
      'id': ++ids,
      'method': 'tools/call',
      'params': <String, Object?>{'name': name, 'arguments': arguments},
    }))!;
    final result = answered['result']! as Map<String, Object?>;
    return (
      <String>[
        for (final part in result['content']! as List<Object?>)
          if (part case {'type': 'text', 'text': final String text}) text,
      ].join('\n'),
      result['isError']! as bool,
    );
  }

  /// The page [pageId] as the app reads it, once the folder is read.
  Future<PageDocument> inApp(String pageId) async {
    await app.mirror!.scan();
    return (await app.pages.loadDocument(pageId))!;
  }

  String text(PageDocument page) => page.extractSearchText();

  test('a passage replaced is marked as the agent\'s, and undone', () async {
    final (said, error) = await call('edit_page', <String, Object?>{
      'page_id': forces.id,
      'why': 'Wrote the law with momentum',
      'edits': <Object?>[
        <String, Object?>{'replace': r'$F = ma$', 'with': r'$F = \dot p$'},
      ],
    });
    expect(error, isFalse, reason: said);
    expect(said, contains('marked as yours'));

    final page = await inApp(forces.id);
    expect(text(page), contains(r'F = \dot p'));
    expect(text(page), isNot(contains('F = ma')));
    final change = page.agentChanges.single;
    expect(change.by, 'Claude Code');
    expect(change.why, 'Wrote the law with momentum');
    expect(
      text(page.withAgentChangeSwitched(change.id, on: false)),
      contains('F = ma'),
    );
  });

  test('text copied with the marks of Markdown is found', () async {
    final (said, error) = await call('edit_page', <String, Object?>{
      'page_id': forces.id,
      'why': 'Named the section',
      'edits': <Object?>[
        <String, Object?>{
          'replace': '# Laws of motion',
          'with': 'Newton\'s laws',
        },
        <String, Object?>{'replace': '**body**', 'with': 'mass'},
      ],
    });
    expect(error, isFalse, reason: said);
    final page = await inApp(forces.id);
    expect(text(page), contains("Newton's laws"));
    expect(text(page), contains('for every mass'));
  });

  test('several edits are one change; one that cannot be made, none', () async {
    final (failed, error) = await call('edit_page', <String, Object?>{
      'page_id': forces.id,
      'why': 'Two things',
      'edits': <Object?>[
        <String, Object?>{'replace': 'every', 'with': 'each'},
        <String, Object?>{'replace': 'nowhere at all', 'with': 'x'},
      ],
    });
    expect(error, isTrue);
    expect(failed, contains('Edit 2 could not be made, so none was'));
    expect((await inApp(forces.id)).agentChanges, isEmpty);

    final (said, ok) = await call('edit_page', <String, Object?>{
      'page_id': forces.id,
      'why': 'Added an example',
      'edits': <Object?>[
        <String, Object?>{'replace': 'every', 'with': 'each'},
        <String, Object?>{
          'add_after': 'Newton says',
          'content': r'For example, $m = 2$ and $a = 3$ give $F = 6$.',
        },
        <String, Object?>{'add_box': true, 'content': 'A note beneath.'},
        <String, Object?>{
          'add_plot': <String, Object?>{
            'formulas': <String>['y = 2x'],
          },
        },
      ],
    });
    expect(ok, isFalse, reason: said);
    final page = await inApp(forces.id);
    expect(page.agentChanges, hasLength(1));
    expect(text(page), contains('for each body'));
    expect(text(page), contains('For example'));
    expect(text(page), contains('A note beneath.'));
    expect(page.elements.whereType<PlotElement>(), hasLength(1));
    final undone = page.withAgentChangeSwitched(
      page.agentChanges.single.id,
      on: false,
    );
    expect(text(undone), contains('for every body'));
    expect(text(undone), isNot(contains('For example')));
    expect(text(undone), isNot(contains('A note beneath.')));
    expect(undone.elements.whereType<PlotElement>(), isEmpty);
  });

  test('read_notes names the elements and the changes agents made', () async {
    final (before, _) = await call('read_notes', <String, Object?>{
      'id': forces.id,
    });
    final box = RegExp(r'text box (\w+)').firstMatch(before)![1]!;
    final (said, error) = await call('edit_page', <String, Object?>{
      'page_id': forces.id,
      'why': 'Hid the box',
      'edits': <Object?>[
        <String, Object?>{'hide': box},
      ],
    });
    expect(error, isFalse, reason: said);
    final page = await inApp(forces.id);
    expect(page.elementById(box), isNull);
    expect(
      page
          .withAgentChangeSwitched(page.agentChanges.single.id, on: false)
          .elementById(box),
      isA<TextElement>(),
    );
    final (after, _) = await call('read_notes', <String, Object?>{
      'id': forces.id,
    });
    expect(after, contains('Changes agents made here'));
    expect(after, contains('Claude Code'));
    expect(after, contains('Hid the box'));
  });

  test('a page made is marked as made by the agent', () async {
    final (said, error) = await call('create_page', <String, Object?>{
      'section_id': section.id,
      'title': 'Summary',
      'content': 'Forces change motion.',
    });
    expect(error, isFalse, reason: said);
    final pageId = RegExp(r'\(page (\w+),').firstMatch(said)![1]!;
    final page = await inApp(pageId);
    expect(text(page), 'Forces change motion.');
    expect(page.agentChanges.single.by, 'Claude Code');
    expect(page.agentChanges.single.why, 'Made the page');
    expect(
      page
          .withAgentChangeSwitched(page.agentChanges.single.id, on: false)
          .elements,
      isEmpty,
    );
  });

  test('a page not there is said to be', () async {
    final (said, error) = await call('edit_page', <String, Object?>{
      'page_id': 'nope',
      'why': 'x',
      'edits': <Object?>[
        <String, Object?>{'hide': 'x'},
      ],
    });
    expect(error, isTrue);
    expect(said, contains('There is no page nope'));
  });

  test('Markdown read as the page shows it', () {
    expect(PageEditing.plainOf('## A **bold** step'), 'A bold step');
    expect(PageEditing.plainOf(r'- item with $$x^2$$'), r'item with $x^2$');
    expect(PageEditing.plainOf('3. ==marked== `code`'), 'marked code');
  });

  test('what agents call themselves is told as people know them', () {
    expect(NoteTools.agentNamed('claude-code'), 'Claude Code');
    expect(NoteTools.agentNamed('opencode'), 'opencode');
    expect(NoteTools.agentNamed(null), 'An agent');
    expect(NoteTools.agentNamed('some-agent'), 'some-agent');
  });
}
