import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_interchange/aantekening_interchange.dart';
import 'package:aantekening_mcp/aantekening_mcp.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The server and the app on one notes folder, each with its own index, as
/// they are on a computer: what one writes, the other reads.
void main() {
  late Directory root;
  late String notes;
  late AantekeningStore app;
  late AantekeningStore served;
  late McpServer server;
  late Notebook physics;
  late Section mechanics;
  late Section waves;
  late PageRef forces;

  /// Writes [latex] on page [pageId] as the app keeps it.
  Future<void> write(String pageId, String latex) => app.pages.saveDocument(
    pageId,
    LatexImporter.documentOf(LatexText.read(latex), id: pageId, at: 0),
  );

  setUp(() async {
    root = Directory.systemTemp.createTempSync('aantekening_mcp_');
    notes = p.join(root.path, 'Notes');
    app = await AantekeningStore.open(
      notesFolder: notes,
      indexFolder: p.join(root.path, 'app-index'),
      automatic: false,
    );
    physics = await app.library.createNotebook(title: 'Physics');
    mechanics = await app.library.createSection(
      notebookId: physics.id,
      title: 'Mechanics',
    );
    waves = await app.library.createSection(
      notebookId: physics.id,
      title: 'Waves',
      parentId: mechanics.id,
    );
    forces = await app.pages.createPage(
      sectionId: mechanics.id,
      title: 'Forces',
    );
    await write(forces.id, r'Newton says $F = ma$ for every body.');
    final strings = await app.pages.createPage(
      sectionId: waves.id,
      title: 'Strings',
    );
    await write(strings.id, r'A string vibrates at $f = \frac{v}{2L}$.');
    await app.pages.idle;
    await app.mirror!.flush();

    served = await AantekeningStore.open(
      notesFolder: notes,
      indexFolder: p.join(root.path, 'server-index'),
      automatic: false,
    );
    server = McpServer(
      name: 'aantekening',
      version: 'test',
      tools: NoteTools(served).tools,
      instructions: NoteTools.instructions,
    );
  });

  tearDown(() async {
    await served.close();
    await app.close();
    root.deleteSync(recursive: true);
  });

  var ids = 0;

  /// The answer to a request [method] with [params].
  Future<Map<String, Object?>> ask(
    String method, [
    Map<String, Object?> params = const <String, Object?>{},
  ]) async => (await server.handle(<String, Object?>{
    'jsonrpc': '2.0',
    'id': ++ids,
    'method': method,
    'params': params,
  }))!;

  /// The parts of what calling the tool [name] with [arguments] answers,
  /// text and pictures, and whether it answers that something went wrong.
  Future<(List<Map<String, Object?>>, bool)> answer(
    String name, [
    Map<String, Object?> arguments = const <String, Object?>{},
  ]) async {
    final answered = await ask('tools/call', <String, Object?>{
      'name': name,
      'arguments': arguments,
    });
    final result = answered['result']! as Map<String, Object?>;
    return (
      <Map<String, Object?>>[
        for (final part in result['content']! as List<Object?>)
          part! as Map<String, Object?>,
      ],
      result['isError']! as bool,
    );
  }

  /// What calling the tool [name] with [arguments] answers, its text, and
  /// whether it answers that something went wrong.
  Future<(String, bool)> call(
    String name, [
    Map<String, Object?> arguments = const <String, Object?>{},
  ]) async {
    final (parts, error) = await answer(name, arguments);
    return (
      <String>[
        for (final part in parts)
          if (part['type'] == 'text') part['text']! as String,
      ].join('\n'),
      error,
    );
  }

  group('the protocol', () {
    test('starts in the version the client asks for, with its tools', () async {
      final started = await ask('initialize', <String, Object?>{
        'protocolVersion': '2025-06-18',
        'capabilities': <String, Object?>{},
        'clientInfo': <String, Object?>{'name': 'test', 'version': '1'},
      });
      final result = started['result']! as Map<String, Object?>;
      expect(result['protocolVersion'], '2025-06-18');
      expect(result['capabilities'], contains('tools'));
      expect(result['instructions'], NoteTools.instructions);

      final listed = await ask('tools/list');
      final tools = (listed['result']! as Map<String, Object?>)['tools']!;
      expect(
        <Object?>[
          for (final tool in tools as List<Object?>)
            (tool! as Map<String, Object?>)['name'],
        ],
        <String>[
          'list_notebooks',
          'list_pages',
          'search_notes',
          'list_tags',
          'read_notes',
          'create_page',
          'edit_page',
          'add_file',
        ],
      );
    });

    test('a version it does not know is answered with its newest', () async {
      final started = await ask('initialize', <String, Object?>{
        'protocolVersion': '1999-01-01',
      });
      expect(
        (started['result']! as Map<String, Object?>)['protocolVersion'],
        McpServer.protocolVersions.first,
      );
    });

    test('notifications are answered by nothing, and an unknown method by '
        'an error', () async {
      expect(
        await server.handle(<String, Object?>{
          'jsonrpc': '2.0',
          'method': 'notifications/initialized',
        }),
        isNull,
      );
      final unknown = await ask('resources/list');
      expect((unknown['error']! as Map<String, Object?>)['code'], -32601);
    });

    test('an unknown tool is an error of the request', () async {
      final answer = await ask('tools/call', <String, Object?>{
        'name': 'delete_everything',
      });
      expect((answer['error']! as Map<String, Object?>)['code'], -32602);
    });
  });

  group('the notes', () {
    test('notebooks are listed with their sections nested and their pages '
        'counted', () async {
      final (text, error) = await call('list_notebooks');
      expect(error, isFalse);
      expect(
        text,
        'Physics  (notebook ${physics.id})\n'
        '  Mechanics  (section ${mechanics.id}, 1 page)\n'
        '    Waves  (section ${waves.id}, 1 page)\n',
      );
    });

    test('a section\'s pages are listed with their ids', () async {
      final (text, _) = await call('list_pages', <String, Object?>{
        'section_id': mechanics.id,
      });
      expect(text, contains('Pages of Physics › Mechanics:'));
      expect(text, contains('- Forces  (page ${forces.id}, '));
    });

    test('a search finds the page with the words, and its id', () async {
      final (text, _) = await call('search_notes', <String, Object?>{
        'query': 'vibrates',
      });
      expect(text, contains('Strings — Physics › Mechanics › Waves'));
      expect(text, contains('**vibrates**'));
      final (nothing, error) = await call('search_notes', <String, Object?>{
        'query': 'thermodynamics',
      });
      expect(error, isFalse);
      expect(nothing, contains('Nothing was found'));
    });

    test('a page is read under its title, its formulas as LaTeX', () async {
      final (text, error) = await call('read_notes', <String, Object?>{
        'id': forces.id,
      });
      expect(error, isFalse);
      expect(text, startsWith('# Forces\nPhysics › Mechanics · '));
      expect(text, contains('aantekening://page/${forces.id}'));
      expect(text, contains(r'Newton says $F = ma$ for every body.'));
    });

    test('a section is read with the pages of its subsections', () async {
      final (text, _) = await call('read_notes', <String, Object?>{
        'id': mechanics.id,
      });
      expect(text, contains('The section Physics › Mechanics: 2 pages'));
      expect(text.indexOf('# Forces'), lessThan(text.indexOf('# Strings')));
      expect(text, contains(r'$f = \frac{v}{2L}$'));
    });

    test(
      'a long notebook is read in parts, saying where to go on from',
      () async {
        for (final name in <String>['One', 'Two', 'Three']) {
          final page = await app.pages.createPage(
            sectionId: mechanics.id,
            title: name,
          );
          await write(page.id, 'Text. ' * 4000);
        }
        await app.pages.idle;
        await app.mirror!.flush();

        final (first, _) = await call('read_notes', <String, Object?>{
          'id': physics.id,
        });
        expect(first, contains('The notebook Physics: 5 pages; 1 to'));
        final start = RegExp(r'start (\d+) goes on').firstMatch(first);
        expect(start, isNotNull);
        final (rest, _) = await call('read_notes', <String, Object?>{
          'id': physics.id,
          'start': int.parse(start!.group(1)!),
        });
        expect(rest, contains('# Strings'));
        expect(rest, isNot(contains('goes on')));
      },
    );

    test('an id that names nothing is said to', () async {
      final (text, error) = await call('read_notes', <String, Object?>{
        'id': 'nothing',
      });
      expect(error, isTrue);
      expect(text, contains('No page, section, notebook or file has the id'));
    });

    test('the tags the app gives pages are listed, with their pages, and '
        'read with them', () async {
      await app.tags.setTags(forces.id, <String>['exam', 'Newton']);
      await app.mirror!.flush();

      final (tags, _) = await call('list_tags');
      expect(tags, '#exam  (1 page)\n#Newton  (1 page)');
      final (tagged, _) = await call('list_tags', <String, Object?>{
        'tag': '#Exam',
      });
      expect(tagged, contains('Pages tagged #exam'));
      expect(
        tagged,
        contains('- Forces — Physics › Mechanics  (page ${forces.id}'),
      );
      expect(tagged, isNot(contains('Strings')));
      final (none, error) = await call('list_tags', <String, Object?>{
        'tag': 'optics',
      });
      expect(error, isFalse);
      expect(none, 'No page is tagged #optics.');

      final (pages, _) = await call('list_pages', <String, Object?>{
        'section_id': mechanics.id,
      });
      expect(pages, contains('#exam #Newton)'));
      final (read, _) = await call('read_notes', <String, Object?>{
        'id': forces.id,
      });
      expect(read, contains(' · #exam #Newton · '));
    });

    test('what the app writes after the server opened is read', () async {
      final later = await app.pages.createPage(
        sectionId: mechanics.id,
        title: 'Friction',
      );
      await write(later.id, 'Friction opposes sliding.');
      await app.pages.idle;
      await app.mirror!.flush();

      final (text, _) = await call('search_notes', <String, Object?>{
        'query': 'friction',
      });
      expect(text, contains('(page ${later.id})'));
    });
  });

  group('a page made', () {
    test('is an ordinary page the app reads, its formulas typeset', () async {
      final (text, error) = await call('create_page', <String, Object?>{
        'section_id': mechanics.id,
        'title': 'Summary',
        'content':
            r'\section{Forces}'
            '\n'
            r'Newton: $F = ma$.'
            '\n'
            r'\begin{itemize}\item Mass \item Acceleration\end{itemize}',
      });
      expect(error, isFalse);
      final id = RegExp(r'page (\w+),').firstMatch(text)!.group(1)!;
      expect(text, contains('Physics › Mechanics'));

      // Written to the folder as the app writes a page.
      expect(File(p.join(notes, 'pages', '$id.json.gz')).existsSync(), isTrue);
      await app.mirror!.scan();
      final page = (await app.pages.findPage(id))!;
      expect(page.title, 'Summary');
      expect(page.sectionId, mechanics.id);
      expect(
        (await app.pages.listPages(mechanics.id)).last.id,
        id,
        reason: 'at the end of the section',
      );
      final document = (await app.pages.loadDocument(id))!;
      final blocks = (document.elements.single as TextElement).blocks;
      expect(blocks.first.kind, TextBlockKind.heading1);
      expect(
        blocks.expand((block) => block.runs).where((run) => run.isMath),
        isNotEmpty,
      );
      expect(
        blocks.where((block) => block.kind == TextBlockKind.bulleted),
        hasLength(2),
      );
    });

    test('is given the tags asked for', () async {
      final (text, _) = await call('create_page', <String, Object?>{
        'section_id': mechanics.id,
        'title': 'Revision',
        'content': 'Everything for the exam.',
        'tags': <Object?>['exam', 'summary'],
      });
      final id = RegExp(r'page (\w+),').firstMatch(text)!.group(1)!;
      await app.mirror!.scan();
      expect(await app.tags.tagsOf(id), <String>['exam', 'summary']);
    });

    test('holds the plots asked for, beside its text, read back as their '
        'formulas', () async {
      final (text, error) = await call('create_page', <String, Object?>{
        'section_id': mechanics.id,
        'title': 'Parabolas',
        'content': r'A parabola: $y = ax^2$.',
        'plots': <Object?>[
          <String, Object?>{
            'formulas': <Object?>['y = a x^2', 'a = 2'],
            'x': <Object?>[-4, 4],
          },
          <String, Object?>{
            'formulas': <Object?>['z = x^2 - y^2'],
            'in_space': true,
            'z': <Object?>[-10, 10],
          },
        ],
      });
      expect(error, isFalse, reason: text);
      expect(text, contains('with 2 plots'));
      final id = RegExp(r'page (\w+),').firstMatch(text)!.group(1)!;
      await app.mirror!.scan();
      final document = (await app.pages.loadDocument(id))!;
      final box = document.elements.whereType<TextElement>().single;
      final plots = document.elements.whereType<PlotElement>().toList();
      expect(plots, hasLength(2));

      final plane = plots.first;
      expect(plane.plot.inSpace, isFalse);
      expect(
        <String>[for (final entry in plane.plot.entries) entry.latex],
        <String>['y = a x^2', 'a = 2'],
      );
      expect(
        plane.plot.entries.first.color,
        isNot(plane.plot.entries[1].color),
      );
      expect(plane.plot.window.xMin, -4);
      expect(plane.plot.window.xMax, 4);
      // At the standard view's proportions about 0, and as tall on the
      // page.
      expect(plane.plot.window.yMax, closeTo(2.4, 1e-9));
      expect(plane.frame.height / plane.frame.width, closeTo(0.6, 1e-9));
      // Beside the text, which grows downward; the second beneath it.
      expect(plane.frame.x, greaterThan(box.frame.x + box.frame.width));
      expect(plots[1].frame.y, greaterThan(plane.frame.y + plane.frame.height));

      final space = plots[1];
      expect(space.plot.inSpace, isTrue);
      expect(space.plot.box.zMax, 10);
      expect(space.plot.box.xMax, PlotBox.standard.xMax);

      // Read back by an agent as their formulas.
      final (read, _) = await call('read_notes', <String, Object?>{'id': id});
      expect(read, contains('y = a x^2'));
      expect(read, contains('z = x^2 - y^2'));
    });

    test('is not made for a plot without formulas, or with a range back '
        'to front', () async {
      for (final plot in <Map<String, Object?>>[
        <String, Object?>{'formulas': <Object?>[]},
        <String, Object?>{
          'formulas': <Object?>['y = x'],
          'x': <Object?>[3, 1],
        },
      ]) {
        final (text, error) = await call('create_page', <String, Object?>{
          'section_id': mechanics.id,
          'title': 'Wrong',
          'content': 'Text.',
          'plots': <Object?>[plot],
        });
        expect(error, isTrue);
        expect(text, contains('Plot 1'));
      }
      await app.mirror!.scan();
      expect(
        (await app.pages.listPages(mechanics.id)).map((page) => page.title),
        isNot(contains('Wrong')),
      );
    });

    test('goes beneath a page of the section as its subpage', () async {
      final (text, _) = await call('create_page', <String, Object?>{
        'section_id': mechanics.id,
        'parent_page_id': forces.id,
        'title': 'In short',
        'content': 'Forces change motion.',
      });
      final id = RegExp(r'page (\w+),').firstMatch(text)!.group(1)!;
      await app.mirror!.scan();
      expect((await app.pages.findPage(id))!.parentId, forces.id);
    });

    test('is not made where there is no section, nor of nothing', () async {
      final (nowhere, error) = await call('create_page', <String, Object?>{
        'section_id': 'nowhere',
        'title': 'Lost',
        'content': 'Text.',
      });
      expect(error, isTrue);
      expect(nowhere, contains('No section has the id nowhere'));

      final (empty, emptyError) = await call('create_page', <String, Object?>{
        'section_id': mechanics.id,
        'title': 'Empty',
        'content': '%  only a comment',
      });
      expect(emptyError, isTrue);
      expect(empty, contains('nothing to put on a page'));

      final (missing, missingError) = await call(
        'create_page',
        <String, Object?>{'section_id': mechanics.id, 'title': 'No content'},
      );
      expect(missingError, isTrue);
      expect(missing, contains('content is missing'));
      expect(await app.pages.listPages(mechanics.id), hasLength(1));
    });
  });

  group('files', () {
    test('an agent adds a file, which the app reads, and lists, finds and '
        'reads it', () async {
      final (added, failed) = await call('add_file', <String, Object?>{
        'section_id': mechanics.id,
        'name': 'Kräfte.html',
        'content': '<h1>Kräfte</h1><p>Newton &amp; Hooke</p>',
      });
      expect(failed, isFalse, reason: added);
      expect(added, contains('Added the file Kräfte.html'));

      await app.mirror!.scan();
      final file = (await app.files.listFiles(mechanics.id)).single;
      expect(file.title, 'Kräfte.html');
      expect(file.mimeType, 'text/html');
      expect(file.contents.by, 'An agent');
      expect(
        utf8.decode((await app.assets.readBytes(file.contents.asset.id))!),
        '<h1>Kräfte</h1><p>Newton &amp; Hooke</p>',
      );

      final (listed, _) = await call('list_pages', <String, Object?>{
        'section_id': mechanics.id,
      });
      expect(listed, contains('Kräfte.html  (file ${file.id}, text/html'));
      final (found, _) = await call('search_notes', <String, Object?>{
        'query': 'hooke',
      });
      expect(found, contains('(file ${file.id})'));
      final (read, _) = await call('read_notes', <String, Object?>{
        'id': file.id,
      });
      expect(read, contains('Kräfte\nNewton & Hooke'));
    });

    test('replacing a file keeps what it held, and the chat is told', () async {
      final log = File(p.join(root.path, 'touched.jsonl'));
      server = McpServer(
        name: 'aantekening',
        version: 'test',
        tools: NoteTools(served, trace: ChatTrace('chat-1', log: log)).tools,
      );
      final mine = await app.files.addFile(
        sectionId: mechanics.id,
        title: 'Blatt.txt',
        asset: await app.assets.importBytes(
          Uint8List.fromList(utf8.encode('mine')),
          mimeType: 'text/plain',
        ),
      );
      await app.mirror!.flush();

      await call('read_notes', <String, Object?>{'id': forces.id});
      final (replaced, failed) = await call('add_file', <String, Object?>{
        'file_id': mine.id,
        'content': 'the agent\'s',
      });
      expect(failed, isFalse, reason: replaced);
      await app.mirror!.scan();
      final file = (await app.files.findFile(mine.id))!;
      expect(file.contents.chat, 'chat-1');
      expect(file.earlier.single.isPersons, isTrue);
      expect(
        ChatTrace.read(log).map((done) => '${done.how} ${done.id}'),
        <String>['read ${forces.id}', 'edited ${mine.id}'],
      );
    });

    test('content and a path are not both given', () async {
      final (text, failed) = await call('add_file', <String, Object?>{
        'section_id': mechanics.id,
        'name': 'a.txt',
        'content': 'x',
        'path': '/etc/hostname',
      });
      expect(failed, isTrue);
      expect(text, contains('either content or path'));
    });
  });
}
