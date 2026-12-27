import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late TestWorkspace workspace;
  late AantekeningStore store;

  setUp(() {
    workspace = TestWorkspace.create();
    store = workspace.store;
  });

  tearDown(() => workspace.dispose());

  group('on-disk workspace', () {
    late Directory directory;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('aantekening_disk_');
    });

    tearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });

    Future<AantekeningStore> open() => AantekeningStore.open(
      notesFolder: p.join(directory.path, 'Notes'),
      indexFolder: p.join(directory.path, 'index'),
      automatic: false,
    );

    test('creates its files and survives being reopened', () async {
      final first = await open();
      final notebook = await first.library.createNotebook(title: 'Persisted');
      final section = await first.library.createSection(
        notebookId: notebook.id,
        title: 'Section',
      );
      final page = await first.pages.createPage(sectionId: section.id);
      await first.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'written to disk'),
      );
      await first.close();

      final notes = p.join(directory.path, 'Notes');
      expect(File(p.join(notes, NotesFolder.markerName)).existsSync(), isTrue);
      expect(
        File(p.join(notes, 'pages', '${page.id}.json.gz')).existsSync(),
        isTrue,
      );
      expect(Directory(p.join(notes, 'assets')).existsSync(), isTrue);
      expect(
        Directory(p.join(directory.path, 'index'))
            .listSync()
            .where((file) => file.path.endsWith('.sqlite')),
        hasLength(1),
      );

      final second = await open();
      addTearDown(second.close);

      expect((await second.library.listNotebooks()).single.title, 'Persisted');
      expect(
        (await second.pages.loadDocument(page.id))!.extractSearchText(),
        contains('written to disk'),
      );
      expect((await second.search.search('disk')).single.pageId, page.id);
    });

    test('uses write-ahead logging for the persistent database', () async {
      final store = await open();
      addTearDown(store.close);

      final mode = store.database
          .select('PRAGMA journal_mode')
          .first
          .values
          .first;

      // WAL is what lets a read proceed while an autosave is in flight.
      expect('$mode'.toLowerCase(), 'wal');
    });
  });

  group('schema', () {
    test('migrates a fresh database to the current version', () {
      expect(store.database.raw.userVersion, Schema.version);
    });

    test('refuses a database written by a newer build', () {
      store.database.raw.userVersion = Schema.version + 1;
      expect(() => Schema.migrate(store.database.raw), throwsStateError);
    });

    test('is idempotent on an already-current database', () {
      expect(() => Schema.migrate(store.database.raw), returnsNormally);
    });

    test('a database from before the indexes of trees and the outbox opens '
        'with them, and keeps all it held', () async {
      final folder = Directory.systemTemp.createTempSync('aantekening_v5_');
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = p.join(folder.path, 'index.sqlite');

      // A database as version 5 of the schema left it: all but what 6 adds.
      final old = AantekeningDatabase.open(path);
      final oldPages = PageRepository(old);
      final oldLibrary = LibraryRepository(old, oldPages);
      final notebook = await oldLibrary.createNotebook(title: 'Physics');
      final section = await oldLibrary.createSection(
        notebookId: notebook.id,
        title: 'Waves',
      );
      final subsection = await oldLibrary.createSection(
        notebookId: notebook.id,
        title: 'Standing',
        parentId: section.id,
      );
      final page = await oldPages.createPage(sectionId: section.id);
      await oldPages.saveDocument(page.id, documentWithText(page.id, 'nodes'));
      final subpage = await oldPages.createPage(
        sectionId: section.id,
        parentId: page.id,
      );
      for (final index in const <String>[
        'idx_pages_parent',
        'idx_sections_parent',
        'idx_mirror_outbox_seq',
      ]) {
        old.raw.execute('DROP INDEX $index');
      }
      // The AI's kept items, which version 6 gave an index and 7 took out.
      old.raw.execute(
        'CREATE TABLE ai_items (id TEXT PRIMARY KEY, turn_id TEXT)',
      );
      old.raw.userVersion = 5;
      old.close();

      final opened = AantekeningDatabase.open(path);
      addTearDown(opened.close);
      final pages = PageRepository(opened);
      final library = LibraryRepository(opened, pages);

      expect(opened.raw.userVersion, Schema.version);
      expect(
        opened
            .select(
              "SELECT name FROM sqlite_master WHERE type = 'index' "
              "AND name IN ('idx_pages_parent', 'idx_sections_parent', "
              "'idx_mirror_outbox_seq') ORDER BY name",
            )
            .map((row) => row['name']),
        <String>[
          'idx_mirror_outbox_seq',
          'idx_pages_parent',
          'idx_sections_parent',
        ],
      );
      expect((await library.findNotebook(notebook.id))!.title, 'Physics');
      expect((await library.findSection(subsection.id))!.parentId, section.id);
      expect(
        (await pages.listPages(
          section.id,
          parentId: page.id,
        )).map((ref) => ref.id),
        <String>[subpage.id],
      );
      expect((await pages.loadDocument(page.id))!.extractSearchText(), 'nodes');
      expect(
        (await SearchRepository(opened).search('nodes')).single.pageId,
        page.id,
      );
    });

    test('a database from when the app had an AI opens without what it '
        'made, and without its files waiting to be written', () async {
      final folder = Directory.systemTemp.createTempSync('aantekening_v6_');
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = p.join(folder.path, 'index.sqlite');

      // A database as version 6 left it: the AI's tables, with a
      // conversation in them waiting to be written to the notes folder.
      final old = AantekeningDatabase.open(path);
      final notebook = await LibraryRepository(
        old,
        PageRepository(old),
      ).createNotebook(title: 'Physics');
      old.raw.execute("""
        CREATE TABLE ai_threads (id TEXT PRIMARY KEY);
        CREATE TABLE ai_turns (
          id TEXT PRIMARY KEY,
          thread_id TEXT REFERENCES ai_threads(id) ON DELETE CASCADE
        );
        CREATE TABLE ai_items (
          id TEXT PRIMARY KEY,
          turn_id TEXT REFERENCES ai_turns(id) ON DELETE SET NULL
        );
        CREATE TABLE ai_reviews (
          item_id TEXT REFERENCES ai_items(id) ON DELETE CASCADE
        );
        CREATE TABLE embeddings (page_id TEXT);
        INSERT INTO ai_threads VALUES ('thread');
        INSERT INTO ai_turns VALUES ('turn', 'thread');
        INSERT INTO ai_items VALUES ('item', 'turn');
        INSERT INTO ai_reviews VALUES ('item');
        INSERT INTO mirror_outbox (kind, id, seq) VALUES
          ('thread', 'thread', 100), ('item', 'item', 101);
        INSERT INTO mirror_files (path, kind, id, size, modified, digest)
        VALUES ('conversations/thread.json', 'thread', 'thread', 1, 1, 'x');
      """);
      old.raw.userVersion = 6;
      old.close();

      final opened = AantekeningDatabase.open(path);
      addTearDown(opened.close);
      expect(opened.raw.userVersion, Schema.version);
      expect(
        opened.select(
          "SELECT name FROM sqlite_master WHERE name GLOB 'ai_*' "
          "OR name = 'embeddings'",
        ),
        isEmpty,
      );
      expect(
        opened.select(
          "SELECT kind FROM mirror_outbox WHERE kind IN ('thread', 'item') "
          "UNION ALL SELECT kind FROM mirror_files WHERE kind = 'thread'",
        ),
        isEmpty,
      );
      expect(
        opened
            .select("SELECT id FROM mirror_outbox WHERE kind = 'notebook'")
            .map((row) => row['id']),
        contains(notebook.id),
        reason: 'what the notes are waits as it did',
      );
    });

    test('finds what lies beneath a page or a section, and what the outbox '
        'holds next, by an index', () {
      String plan(String sql) => store.database
          .select('EXPLAIN QUERY PLAN $sql', <Object?>[
            for (var i = 0; i < '?'.allMatches(sql).length; i++) 'x',
          ])
          .map((row) => row['detail'])
          .join('; ');

      expect(
        plan('SELECT id FROM pages WHERE parent_id = ?'),
        contains('idx_pages_parent'),
      );
      expect(
        plan('SELECT id FROM sections WHERE parent_id = ?'),
        contains('idx_sections_parent'),
      );
      expect(
        plan('SELECT MAX(seq) FROM mirror_outbox'),
        contains('idx_mirror_outbox_seq'),
      );
      expect(
        plan(
          'SELECT kind, id, seq FROM mirror_outbox '
          'WHERE (seq, kind, id) > (?, ?, ?) ORDER BY seq, kind, id LIMIT 64',
        ),
        allOf(
          contains('idx_mirror_outbox_seq'),
          isNot(contains('TEMP B-TREE')),
        ),
      );
    });

    test('walks down a tree by parent, those not in the bin and those '
        'deleted at once alike, not by when they were deleted', () {
      for (final table in const <String>['pages', 'sections']) {
        for (final (live, deleted) in const <(bool, bool)>[
          (false, false),
          (true, false),
          (false, true),
        ]) {
          final plan = store.database
              .select(
                'EXPLAIN QUERY PLAN '
                '${AantekeningDatabase.subtreeQuery(table, live: live, deleted: deleted)}',
                <Object?>['x', if (deleted) 1],
              )
              .map((row) => row['detail'])
              .join('; ');
          expect(plan, contains('idx_${table}_parent'), reason: plan);
        }
      }
    });
  });

  group('notebooks and sections', () {
    test('creates notebooks in insertion order', () async {
      await store.library.createNotebook(title: 'First');
      await store.library.createNotebook(title: 'Second');

      final notebooks = await store.library.listNotebooks();

      expect(notebooks.map((n) => n.title), <String>['First', 'Second']);
      expect(notebooks[0].position, lessThan(notebooks[1].position));
    });

    test(
      'counts the pages of each section, without what is in the bin',
      () async {
        final notebook = await store.library.createNotebook(title: 'Physics');
        final waves = await store.library.createSection(
          notebookId: notebook.id,
          title: 'Waves',
        );
        final empty = await store.library.createSection(
          notebookId: notebook.id,
          title: 'Optics',
        );
        final kept = await store.pages.createPage(sectionId: waves.id);
        final binned = await store.pages.createPage(sectionId: waves.id);
        expect(await store.library.pageCounts(), <String, int>{waves.id: 2});

        await store.pages.deletePage(binned.id);
        final counts = await store.library.pageCounts();
        expect(counts[waves.id], 1, reason: 'only ${kept.id}');
        expect(counts[empty.id], isNull);

        await store.library.deleteNotebook(notebook.id);
        expect(await store.library.pageCounts(), isEmpty);
      },
    );

    test('nests sections to arbitrary depth', () async {
      final book = await store.library.createNotebook(title: 'Physics');
      final top = await store.library.createSection(
        notebookId: book.id,
        title: 'Mechanics',
      );
      final sub = await store.library.createSection(
        notebookId: book.id,
        title: 'Kinematics',
        parentId: top.id,
      );
      await store.library.createSection(
        notebookId: book.id,
        title: 'Projectiles',
        parentId: sub.id,
      );

      final sections = await store.library.listAllSections(book.id);
      Iterable<String> under(String? parent) => sections
          .where((section) => section.parentId == parent)
          .map((section) => section.title);
      expect(under(null), <String>['Mechanics']);
      expect(under(top.id), <String>['Kinematics']);
      expect(sections, hasLength(3));
    });

    test('refuses to move a section inside its own subtree', () async {
      final book = await store.library.createNotebook(title: 'Physics');
      final parent = await store.library.createSection(
        notebookId: book.id,
        title: 'Mechanics',
      );
      final child = await store.library.createSection(
        notebookId: book.id,
        title: 'Kinematics',
        parentId: parent.id,
      );

      expect(
        () => store.library.moveSection(
          parent.id,
          notebookId: book.id,
          parentId: child.id,
        ),
        throwsArgumentError,
      );
      expect(
        () => store.library.moveSection(
          parent.id,
          notebookId: book.id,
          parentId: parent.id,
        ),
        throwsArgumentError,
      );
    });

    test('moving a section carries its subtree to the new notebook', () async {
      final from = await store.library.createNotebook(title: 'From');
      final to = await store.library.createNotebook(title: 'To');
      final parent = await store.library.createSection(
        notebookId: from.id,
        title: 'Parent',
      );
      final child = await store.library.createSection(
        notebookId: from.id,
        title: 'Child',
        parentId: parent.id,
      );

      await store.library.moveSection(parent.id, notebookId: to.id);

      expect((await store.library.findSection(child.id))!.notebookId, to.id);
      expect((await store.library.listAllSections(from.id)), isEmpty);
    });

    test('renames notebooks and sections', () async {
      final book = await store.library.createNotebook(title: 'Draft');
      final section = await store.library.createSection(
        notebookId: book.id,
        title: 'Untitled',
      );

      await store.library.renameNotebook(book.id, 'Physics');
      await store.library.renameSection(section.id, 'Optics');

      expect((await store.library.findNotebook(book.id))!.title, 'Physics');
      expect((await store.library.findSection(section.id))!.title, 'Optics');
    });

    test(
      'deleting a section takes its subsections and pages with it',
      () async {
        final book = await store.library.createNotebook(title: 'Maths');
        final parent = await store.library.createSection(
          notebookId: book.id,
          title: 'Analysis',
        );
        final child = await store.library.createSection(
          notebookId: book.id,
          title: 'Series',
          parentId: parent.id,
        );
        final page = await store.pages.createPage(sectionId: child.id);
        await store.pages.saveDocument(
          page.id,
          documentWithText(page.id, 'ratio test'),
        );

        final deleted = await store.library.deleteSection(parent.id);

        expect(deleted, unorderedEquals(<String>[parent.id, child.id]));
        expect(await store.library.listAllSections(book.id), isEmpty);
        expect(await store.search.search('ratio'), isEmpty);
        expect(await store.pages.listAllPages(), isEmpty);

        await store.library.restoreSection(parent.id);
        expect(await store.library.listAllSections(book.id), hasLength(2));
        expect(await store.search.search('ratio'), hasLength(1));
      },
    );

    test('restoring a section leaves what was deleted before it', () async {
      final book = await store.library.createNotebook(title: 'Maths');
      final parent = await store.library.createSection(
        notebookId: book.id,
        title: 'Analysis',
      );
      final gone = await store.library.createSection(
        notebookId: book.id,
        title: 'Old',
        parentId: parent.id,
      );
      await store.library.deleteSection(gone.id);
      // Deletions are told apart by when they were made.
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await store.library.deleteSection(parent.id);

      await store.library.restoreSection(parent.id);

      expect(
        (await store.library.listAllSections(book.id)).map((s) => s.title),
        <String>['Analysis'],
      );
    });

    test('copies a section with its subsections and pages', () async {
      final book = await store.library.createNotebook(title: 'Maths');
      final other = await store.library.createNotebook(title: 'Archive');
      final parent = await store.library.createSection(
        notebookId: book.id,
        title: 'Analysis',
      );
      final child = await store.library.createSection(
        notebookId: book.id,
        title: 'Series',
        parentId: parent.id,
      );
      final page = await store.pages.createPage(
        sectionId: child.id,
        title: 'Tests',
      );
      await store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'ratio test'),
      );

      final copy = await store.library.copySection(
        parent.id,
        notebookId: other.id,
      );

      final copied = await store.library.listAllSections(other.id);
      expect(copied.map((s) => s.title), <String>['Analysis', 'Series']);
      expect(copied.last.parentId, copy.id);
      final pages = await store.pages.listPages(copied.last.id);
      expect(pages.single.title, 'Tests');
      expect(pages.single.id, isNot(page.id));
      expect(
        (await store.pages.loadDocument(pages.single.id))!.id,
        pages.single.id,
      );
      expect(await store.search.search('ratio'), hasLength(2));
      // The original is untouched.
      expect(await store.library.listAllSections(book.id), hasLength(2));
    });

    test('refuses to copy a section into itself', () async {
      final book = await store.library.createNotebook(title: 'Maths');
      final parent = await store.library.createSection(
        notebookId: book.id,
        title: 'Analysis',
      );

      expect(
        () => store.library.copySection(
          parent.id,
          notebookId: book.id,
          parentId: parent.id,
        ),
        throwsArgumentError,
      );
    });

    test('soft deletion hides a notebook but keeps it recoverable', () async {
      final book = await store.library.createNotebook(title: 'Temp');

      await store.library.deleteNotebook(book.id);
      expect(await store.library.listNotebooks(), isEmpty);
      expect((await store.library.findNotebook(book.id))!.isDeleted, isTrue);

      await store.library.restoreNotebook(book.id);
      expect((await store.library.listNotebooks()).length, 1);
    });
  });

  group('loops', () {
    test('a section put beneath one beneath it goes to the top', () async {
      final book = await store.library.createNotebook(title: 'Maths');
      final outer = await store.library.createSection(
        notebookId: book.id,
        title: 'Outer',
      );
      final inner = await store.library.createSection(
        notebookId: book.id,
        title: 'Inner',
        parentId: outer.id,
      );

      // As a file moved on another computer has it.
      store.library.putSection(outer.copyWith(parentId: inner.id));

      final sections = await store.library.listAllSections(book.id);
      expect(
        sections.firstWhere((section) => section.id == outer.id).parentId,
        isNull,
      );
      expect(
        sections.firstWhere((section) => section.id == inner.id).parentId,
        outer.id,
      );
    });

    test('a loop of pages already made is deleted and copied whole', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      final subpage = await store.pages.createPage(
        sectionId: sectionId,
        parentId: page.id,
      );
      store.database.run(
        'UPDATE pages SET parent_id = ? WHERE id = ?',
        <Object?>[subpage.id, page.id],
      );

      final copy = await store.pages.copyPage(page.id, sectionId: sectionId);
      final pages = await store.pages.listPages(sectionId);
      expect(pages, hasLength(4));
      expect(PageRef.hierarchy(pages).childrenOf(copy.id), hasLength(1));
      expect(await store.pages.deletePage(page.id), <String>[
        page.id,
        subpage.id,
      ]);
    });
  });

  group('arranging', () {
    test('puts a page first, after another, or beneath another, and does '
        'not count it a change', () async {
      final sectionId = await workspace.seedSection();
      final pages = <PageRef>[
        for (final title in <String>['A', 'B', 'C'])
          await store.pages.createPage(sectionId: sectionId, title: title),
      ];
      Future<List<String>> titles() async => <String>[
        for (final page in await store.pages.listPages(sectionId))
          '${page.parentId == null ? '' : '  '}${page.title}',
      ];

      await store.pages.arrangePage(pages[2].id);
      expect(await titles(), <String>['C', 'A', 'B']);
      await store.pages.arrangePage(pages[2].id, after: pages[0].id);
      expect(await titles(), <String>['A', 'C', 'B']);
      await store.pages.arrangePage(pages[1].id, parentId: pages[0].id);
      expect(
        PageRef.hierarchy(await store.pages.listPages(sectionId))
            .childrenOf(pages[0].id)
            .map((page) => page.title),
        <String>['B'],
      );

      final after = await store.pages.findPage(pages[2].id);
      expect(after!.updatedAt, pages[2].updatedAt);
      expect(
        () => store.pages.arrangePage(pages[0].id, parentId: pages[1].id),
        throwsArgumentError,
      );
    });

    test('puts a notebook first, or after another', () async {
      final books = <Notebook>[
        for (final title in <String>['A', 'B', 'C'])
          await store.library.createNotebook(title: title),
      ];
      Future<List<String>> titles() async => <String>[
        for (final book in await store.library.listNotebooks()) book.title,
      ];

      await store.library.arrangeNotebook(books[2].id);
      expect(await titles(), <String>['C', 'A', 'B']);
      await store.library.arrangeNotebook(books[0].id, after: books[1].id);
      expect(await titles(), <String>['C', 'B', 'A']);
    });

    test('puts a section first, after another, or beneath another, and '
        'does not count it a change', () async {
      final book = await store.library.createNotebook(title: 'Book');
      final sections = <Section>[
        for (final title in <String>['A', 'B', 'C'])
          await store.library.createSection(notebookId: book.id, title: title),
      ];
      Future<List<String>> titles() async => <String>[
        for (final section in await store.library.listAllSections(book.id))
          '${section.parentId == null ? '' : '  '}${section.title}',
      ];

      await store.library.arrangeSection(sections[2].id);
      expect(await titles(), <String>['C', 'A', 'B']);
      await store.library.arrangeSection(sections[2].id, after: sections[0].id);
      expect(await titles(), <String>['A', 'C', 'B']);
      await store.library.arrangeSection(
        sections[1].id,
        parentId: sections[0].id,
      );
      expect(await titles(), contains('  B'));

      final after = await store.library.findSection(sections[2].id);
      expect(after!.updatedAt, sections[2].updatedAt);
      expect(
        () => store.library.arrangeSection(
          sections[0].id,
          parentId: sections[1].id,
        ),
        throwsArgumentError,
      );
    });

    test('a notebook and a section last changed when a page in them last '
        'changed', () async {
      final sectionId = await workspace.seedSection();
      final notebook = (await store.library.listNotebooks()).single;
      final page = await store.pages.createPage(sectionId: sectionId);
      await store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'Later'),
      );
      final saved = await store.pages.findPage(page.id);

      final changes = await store.library.notebookChanges();
      expect(changes[notebook.id], saved!.updatedAt);
      expect(saved.updatedAt, greaterThanOrEqualTo(notebook.updatedAt));
      final sections = await store.library.sectionChanges(notebook.id);
      expect(sections, <String, int>{sectionId: saved.updatedAt});
    });
  });

  group('pages', () {
    test('round-trips a document through the database', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);

      final document = documentWithText(page.id, 'The chain rule');
      await store.pages.saveDocument(page.id, document);

      final loaded = await store.pages.loadDocument(page.id);
      expect(loaded, isNotNull);
      expect(loaded!.extractSearchText(), contains('The chain rule'));
      expect(loaded.revision, document.revision);
    });

    test('compresses large bodies and reads them back identically', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);

      final long = List<String>.generate(
        400,
        (i) => 'line $i of the proof',
      ).join('\n');
      await store.pages.saveDocument(page.id, documentWithText(page.id, long));

      final encoding = store.database.select(
        'SELECT encoding FROM page_bodies WHERE page_id = ?',
        <Object?>[page.id],
      ).first['encoding'];
      expect(encoding, BodyEncoding.gzippedJson);

      final loaded = await store.pages.loadDocument(page.id);
      expect(loaded!.extractSearchText(), contains('line 399 of the proof'));
    });

    test('saves and reads a page of handwriting whole, off to one '
        'side', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      final samples = Float32List.fromList(<double>[
        for (var i = 0; i < 60000; i++) i * 0.37 % 800,
      ]);
      final ink =
          InkElement(
            id: 'ink',
            frame: const Frame(x: 0, y: 0, width: 800, height: 800),
            createdAt: 1,
            updatedAt: 1,
          ).withStrokes(<InkStroke>[
            InkStroke(
              tool: InkTool.pen,
              color: 0xFF000000,
              width: 2,
              points: samples,
            ),
          ]);
      final document = documentWithText(page.id, 'Heavy').withElementAdded(ink);
      expect(document.encode().length, greaterThan(heavyBytes));

      await store.pages.saveDocument(page.id, document);
      final loaded = await store.pages.loadDocument(page.id);
      expect(loaded!.encode(), document.encode());
    });

    test('saves in the order asked, however long each takes', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      final long = List<String>.filled(20000, 'a long line').join('\n');
      final first = store.pages.saveDocument(
        page.id,
        documentWithText(page.id, long),
      );
      final second = store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'short'),
      );
      await Future.wait(<Future<Object?>>[first, second]);

      final loaded = await store.pages.loadDocument(page.id);
      expect(loaded!.extractSearchText(), 'short');
    });

    test('stores small bodies uncompressed', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      await store.pages.saveDocument(page.id, documentWithText(page.id, 'hi'));

      final encoding = store.database.select(
        'SELECT encoding FROM page_bodies WHERE page_id = ?',
        <Object?>[page.id],
      ).first['encoding'];
      expect(encoding, BodyEncoding.json);
    });

    test('never takes a title from the text', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);

      final saved = await store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'Taylor series\nremainder term'),
      );

      expect(saved.title, isEmpty);
      expect(saved.preview, contains('remainder term'));
    });

    test('keeps a title the user set', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(
        sectionId: sectionId,
        title: 'My title',
      );

      final saved = await store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'something else entirely'),
      );

      expect(saved.title, 'My title');
    });

    test('rejects saving to a page that does not exist', () async {
      expect(
        () => store.pages.saveDocument('nope', documentWithText('nope', 'x')),
        throwsStateError,
      );
    });

    test('supports subpages under a parent page', () async {
      final sectionId = await workspace.seedSection();
      final parent = await store.pages.createPage(
        sectionId: sectionId,
        title: 'Lecture 1',
      );
      await store.pages.createPage(
        sectionId: sectionId,
        title: 'Exercises',
        parentId: parent.id,
      );

      expect(
        (await store.pages.listPages(
          sectionId,
          topLevelOnly: true,
        )).map((p) => p.title),
        <String>['Lecture 1'],
      );
      expect(
        (await store.pages.listPages(
          sectionId,
          parentId: parent.id,
        )).map((p) => p.title),
        <String>['Exercises'],
      );
    });

    test('refuses to make a page its own subpage', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      final subpage = await store.pages.createPage(
        sectionId: sectionId,
        parentId: page.id,
      );

      for (final parentId in <String>[page.id, subpage.id]) {
        expect(
          () => store.pages.movePage(
            page.id,
            sectionId: sectionId,
            parentId: parentId,
          ),
          throwsArgumentError,
        );
      }
    });

    test('moves a page with its subpages to another section', () async {
      final from = await workspace.seedSection();
      final to = await workspace.seedSection(notebook: 'Other');
      final page = await store.pages.createPage(sectionId: from);
      final subpage = await store.pages.createPage(
        sectionId: from,
        parentId: page.id,
      );

      await store.pages.movePage(page.id, sectionId: to);

      expect(await store.pages.listPages(from), isEmpty);
      expect((await store.pages.findPage(subpage.id))!.sectionId, to);
      expect((await store.pages.findPage(subpage.id))!.parentId, page.id);
    });

    test('places a page after another, before the one that followed', () async {
      final sectionId = await workspace.seedSection();
      final first = await store.pages.createPage(
        sectionId: sectionId,
        title: 'First',
      );
      await store.pages.createPage(sectionId: sectionId, title: 'Second');
      final moved = await store.pages.createPage(
        sectionId: sectionId,
        title: 'Moved',
      );

      await store.pages.movePage(
        moved.id,
        sectionId: sectionId,
        after: first.id,
      );

      expect(
        (await store.pages.listPages(sectionId)).map((p) => p.title),
        <String>['First', 'Moved', 'Second'],
      );
    });

    test('keeps the order of pages put after one page many times', () async {
      final sectionId = await workspace.seedSection();
      await store.pages.createPage(sectionId: sectionId, title: 'First');
      final second = await store.pages.createPage(
        sectionId: sectionId,
        title: 'Second',
      );
      await store.pages.createPage(sectionId: sectionId, title: 'Last');
      for (var i = 100; i > 0; i--) {
        final page = await store.pages.createPage(
          sectionId: sectionId,
          title: '$i',
        );
        await store.pages.movePage(
          page.id,
          sectionId: sectionId,
          after: second.id,
        );
      }

      expect(
        (await store.pages.listPages(sectionId)).map((p) => p.title),
        <String>[
          'First',
          'Second',
          for (var i = 1; i <= 100; i++) '$i',
          'Last',
        ],
      );
    });

    test('copies a page with its subpages under a new identity', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(
        sectionId: sectionId,
        title: 'Lecture',
      );
      await store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'Green theorem'),
      );
      await store.pages.createPage(
        sectionId: sectionId,
        title: 'Exercises',
        parentId: page.id,
      );

      final copy = await store.pages.copyPage(
        page.id,
        sectionId: sectionId,
        after: page.id,
      );

      final topLevel = await store.pages.listPages(
        sectionId,
        topLevelOnly: true,
      );
      expect(topLevel.map((p) => p.id), <String>[page.id, copy.id]);
      expect(copy.title, 'Lecture');
      expect(copy.createdAt, page.createdAt);
      expect(
        (await store.pages.listPages(
          sectionId,
          parentId: copy.id,
        )).single.title,
        'Exercises',
      );
      final document = await store.pages.loadDocument(copy.id);
      expect(document!.id, copy.id);
      expect(document.extractSearchText(), 'Green theorem');
      expect(await store.search.search('green'), hasLength(2));
    });

    for (final (words, how) in const <(int, String)>[
      (3, 'a short page'),
      (3000, 'a long page'),
    ]) {
      test('copies $how as it is, but for its identity, and a version of it '
          'kept', () async {
        final sectionId = await workspace.seedSection();
        final page = await store.pages.createPage(sectionId: sectionId);
        final picture = await store.assets.importBytes(
          Uint8List.fromList(<int>[4, 5, 6]),
          mimeType: 'image/png',
        );
        final text = <String>[for (var i = 0; i < words; i++) 'w$i'].join(' ');
        final saved = documentWithText(page.id, text).withElementAdded(
          ImageElement(
            id: Ulid.generate(),
            frame: const Frame(x: 0, y: 0, width: 10, height: 10),
            createdAt: 1,
            updatedAt: 1,
            assetId: picture.id,
          ),
        );
        await store.pages.saveDocument(page.id, saved);

        final copies = <PageRef>[
          await store.pages.copyPage(page.id, sectionId: sectionId),
          (await store.pages.keepVersion(page.id, note: 'kept'))!,
        ];

        for (final copy in copies) {
          final document = (await store.pages.loadDocument(copy.id))!;
          expect(document.id, copy.id);
          expect(document.revision, saved.revision);
          expect(
            document.encode(),
            PageDocument(
              id: copy.id,
              revision: saved.revision,
              canvas: saved.canvas,
              elements: saved.elements,
            ).encode(),
          );
          expect(
            (await store.search.search('w${words - 1}'))
                .map((hit) => hit.pageId),
            contains(copy.id),
          );
          expect(store.pages.pageFile(copy.id)!.assets.single.id, picture.id);
        }
      });
    }

    test('copies a page kept some other way by reading it', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      await store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'by hand'),
      );
      // The same contents, written as no build here writes them.
      final json = jsonDecode(
        utf8.decode(
          store.database.select(
                'SELECT body FROM page_bodies WHERE page_id = ?',
                <Object?>[page.id],
              ).first['body']
              as List<int>,
        ),
      ) as Map<String, Object?>;
      store.database.run(
        'UPDATE page_bodies SET body = ? WHERE page_id = ?',
        <Object?>[
          utf8.encode(jsonEncode(<String, Object?>{'id': json['id'], ...json})),
          page.id,
        ],
      );

      final copy = await store.pages.copyPage(page.id, sectionId: sectionId);

      final document = (await store.pages.loadDocument(copy.id))!;
      expect(document.id, copy.id);
      expect(document.extractSearchText(), 'by hand');
    });

    test('copies a page beneath one of its own subpages', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      final subpage = await store.pages.createPage(
        sectionId: sectionId,
        parentId: page.id,
      );

      final copy = await store.pages.copyPage(
        page.id,
        sectionId: sectionId,
        parentId: page.id,
        after: subpage.id,
      );

      expect(copy.parentId, page.id);
      // The page, its subpage, the copy and the copy of the subpage.
      expect(await store.pages.listPages(sectionId), hasLength(4));
    });

    test('a page opened while it is being saved opens as saved', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      await store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'before'),
      );

      // Left and opened again at once: the save is not done yet.
      final saving = store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'after'),
      );
      final opened = await store.pages.loadDocument(page.id);
      await saving;

      expect(opened!.extractSearchText(), 'after');
    });

    test('closing waits for a save under way', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);

      // Long enough to be written out on an isolate of its own, meanwhile.
      final saving = store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'x' * heavyBytes),
      );
      await store.close();

      await expectLater(saving, completes);
    });

    test(
      'copies a page in among the subpages of one of its subpages',
      () async {
        final sectionId = await workspace.seedSection();
        final page = await store.pages.createPage(sectionId: sectionId);
        final subpage = await store.pages.createPage(
          sectionId: sectionId,
          parentId: page.id,
        );
        final beneath = await store.pages.createPage(
          sectionId: sectionId,
          parentId: subpage.id,
        );

        final copy = await store.pages.copyPage(
          page.id,
          sectionId: sectionId,
          parentId: subpage.id,
          after: beneath.id,
        );

        expect(copy.parentId, subpage.id);
        final pages = await store.pages.listPages(sectionId);
        // The three pages and a copy of each, nested as they are.
        expect(pages, hasLength(6));
        final copies = PageRef.hierarchy(pages);
        final subcopy = copies.childrenOf(copy.id).single;
        expect(copies.childrenOf(subcopy.id).single.title, beneath.title);
        expect(copies.childrenOf(subpage.id), hasLength(2));
      },
    );

    test('deleting a page takes its subpages with it', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      final subpage = await store.pages.createPage(
        sectionId: sectionId,
        parentId: page.id,
      );

      final deleted = await store.pages.deletePage(page.id);

      expect(deleted, <String>[page.id, subpage.id]);
      expect(await store.pages.listPages(sectionId), isEmpty);

      await store.pages.restorePage(page.id);
      expect(await store.pages.listPages(sectionId), hasLength(2));
    });

    test('changes the date shown under the title', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      final date = DateTime(2026, 3, 14, 9, 26).millisecondsSinceEpoch;

      await store.pages.setPageDate(page.id, date);

      expect((await store.pages.findPage(page.id))!.createdAt, date);
    });

    test('lists every live page in the workspace', () async {
      final sectionId = await workspace.seedSection();
      final kept = await store.pages.createPage(sectionId: sectionId);
      final gone = await store.pages.createPage(sectionId: sectionId);
      final hidden = await store.pages.createPage(
        sectionId: await workspace.seedSection(notebook: 'Deleted'),
      );
      await store.pages.deletePage(gone.id);
      final section = await store.library.findSection(hidden.sectionId);
      await store.library.deleteNotebook(section!.notebookId);

      expect((await store.pages.listAllPages()).map((p) => p.id), <String>[
        kept.id,
      ]);
    });
  });

  group('search', () {
    late String sectionId;

    setUp(() async {
      sectionId = await workspace.seedSection();
    });

    Future<PageRef> addPage(String title, String body) async {
      final page = await store.pages.createPage(
        sectionId: sectionId,
        title: title,
      );
      return store.pages.saveDocument(page.id, documentWithText(page.id, body));
    }

    test('finds pages by a word in the body', () async {
      await addPage('Lecture 3', 'the residue theorem and contour integration');
      await addPage('Lecture 4', 'uniform convergence');

      final hits = await store.search.search('residue');

      expect(hits.map((h) => h.title), <String>['Lecture 3']);
      expect(hits.single.snippet, contains('residue'));
    });

    test('takes a pasted NUL as a space rather than failing', () async {
      await addPage('Lecture 3', 'the residue theorem');

      expect((await store.search.search('resi\u0000due "')).length, 0);
      expect((await store.search.search('residue\u0000theo')).length, 1);
    });

    test('matches a prefix so results appear while typing', () async {
      await addPage('Lecture 3', 'the residue theorem');

      expect((await store.search.search('resi')).length, 1);
      expect(
        (await store.search.search('resi', prefixLastTerm: false)),
        isEmpty,
      );
    });

    test('ranks a title match above a passing mention', () async {
      await addPage('Fourier transform', 'a short note');
      await addPage('Lecture 9', 'we mention the fourier transform once here');

      final hits = await store.search.search('fourier');

      expect(hits.first.title, 'Fourier transform');
      expect(hits.first.score, greaterThan(hits.last.score));
    });

    test('requires every term to match', () async {
      await addPage('A', 'alpha beta');
      await addPage('B', 'alpha gamma');

      final hits = await store.search.search('alpha gamma');

      expect(hits.map((h) => h.title), <String>['B']);
    });

    test('reflects edits immediately', () async {
      final page = await addPage('Notes', 'original wording');
      expect(await store.search.search('original'), isNotEmpty);

      await store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'replaced wording'),
      );

      expect(await store.search.search('original'), isEmpty);
      expect(await store.search.search('replaced'), isNotEmpty);
    });

    test('excludes deleted pages and restores them on undelete', () async {
      final page = await addPage('Notes', 'ephemeral content');

      await store.pages.deletePage(page.id);
      expect(await store.search.search('ephemeral'), isEmpty);

      await store.pages.restorePage(page.id);
      expect(await store.search.search('ephemeral'), isNotEmpty);
    });

    test('restores a page to search without reading it again', () async {
      final page = await addPage('Notes', 'ephemeral content');
      await store.pages.deletePage(page.id);
      // What it holds is not read: it could not be.
      store.database.run(
        "UPDATE page_bodies SET body = x'00' WHERE page_id = ?",
        <Object?>[page.id],
      );

      await store.pages.restorePage(page.id);

      expect((await store.search.search('ephemeral')).single.pageId, page.id);
    });

    test('restores to search a page whose deleting took it out', () async {
      final page = await addPage('Notes', 'ephemeral content');
      await store.pages.deletePage(page.id);
      // As earlier versions deleted a page, out of the index too.
      store.database.run(
        'DELETE FROM page_search WHERE rowid = '
        '(SELECT rowid FROM pages WHERE id = ?)',
        <Object?>[page.id],
      );

      await store.pages.restorePage(page.id);

      expect((await store.search.search('ephemeral')).single.pageId, page.id);
    });

    test('excludes pages whose notebook is deleted', () async {
      final page = await addPage('Notes', 'hidden by its notebook');
      final section = await store.library.findSection(page.sectionId);
      await store.library.deleteNotebook(section!.notebookId);

      expect(await store.search.search('hidden'), isEmpty);
    });

    test('filters by notebook', () async {
      await addPage('In scope', 'shared term');
      final other = await store.library.createNotebook(title: 'Other');
      final otherSection = await store.library.createSection(
        notebookId: other.id,
        title: 'Elsewhere',
      );
      final page = await store.pages.createPage(sectionId: otherSection.id);
      await store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'shared term'),
      );

      expect((await store.search.search('shared')).length, 2);

      final section = await store.library.findSection(sectionId);
      final scoped = await store.search.search(
        'shared',
        notebookId: section!.notebookId,
      );
      expect(scoped.map((h) => h.title), <String>['In scope']);
    });

    test('finds a page renamed after it was written', () async {
      final page = await addPage('Old name', 'body text');

      await store.pages.renamePage(page.id, 'Bessel functions');

      expect((await store.search.search('bessel')).single.pageId, page.id);
      expect(
        await store.search.search('body'),
        isNotEmpty,
        reason: 'renaming must not drop the indexed body',
      );
    });

    test('indexes maths source so formulas are findable', () async {
      final page = await store.pages.createPage(
        sectionId: sectionId,
        title: 'Formula',
      );
      final document = PageDocument.empty(id: page.id).withElementAdded(
        TextElement(
          id: Ulid.generate(),
          frame: const Frame(x: 0, y: 0, width: 100, height: 40),
          createdAt: 0,
          updatedAt: 0,
          blocks: const <TextBlock>[
            TextBlock(
              runs: <TextRun>[
                TextRun.math(r'\int_0^\infty e^{-x^2} dx', MathMode.latex),
              ],
            ),
          ],
        ),
      );
      await store.pages.saveDocument(page.id, document);

      expect(await store.search.search('infty'), isNotEmpty);
    });

    test('counts as many pages as it finds', () async {
      final sectionId = await workspace.seedSection();
      for (final title in <String>['Waves', 'Wave optics', 'Light']) {
        final page = await store.pages.createPage(
          sectionId: sectionId,
          title: title,
        );
        await store.pages.saveDocument(
          page.id,
          documentWithText(page.id, 'wavelength'),
        );
      }
      final binned = await workspace.seedSection(section: 'Binned');
      final page = await store.pages.createPage(sectionId: binned);
      await store.pages.saveDocument(
        page.id,
        documentWithText(page.id, 'wavelength'),
      );
      await store.library.deleteSection(binned);

      expect(await store.search.search('wavel'), hasLength(3));
      expect(await store.search.count('wavel'), 3);
      expect(await store.search.count('wavel', sectionId: sectionId), 3);
    });

    test('returns nothing for an empty query', () async {
      await addPage('Notes', 'content');
      expect(await store.search.search('  '), isEmpty);
      expect(await store.search.count('  '), 0);
    });
  });

  test('an export holds each page once, a long one whole', () async {
    final sectionId = await workspace.seedSection();
    final section = await store.library.findSection(sectionId);
    final long = await store.pages.createPage(sectionId: sectionId);
    final words = <String>[for (var i = 0; i < 60000; i++) 'word$i'];
    await store.pages.saveDocument(
      long.id,
      documentWithText(long.id, words.join(' ')),
    );
    expect(store.pages.pageFile(long.id)!.isHeavy, isTrue);
    final short = await store.pages.createPage(
      sectionId: sectionId,
      parentId: long.id,
    );
    await store.pages.saveDocument(
      short.id,
      documentWithText(short.id, 'beneath'),
    );
    final folder = Directory.systemTemp.createTempSync('aantekening_export_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final target = p.join(folder.path, 'Maths.aantekening');

    await store.exports.write(
      target,
      notebooks: <String>[section!.notebookId],
      pages: <String>[short.id],
    );

    final archive = ZipDecoder().decodeBytes(File(target).readAsBytesSync());
    final pages = <String, PageFile>{
      for (final file in archive.files)
        if (file.name.startsWith('pages/'))
          file.name: EntityFile.decode(file.content)! as PageFile,
    };
    expect(pages.keys, <String>[
      'pages/${short.id}.json.gz',
      'pages/${long.id}.json.gz',
    ]);
    expect(
      pages['pages/${long.id}.json.gz']!.document.extractSearchText(),
      words.join(' '),
    );
    expect(
      pages['pages/${short.id}.json.gz']!.document.extractSearchText(),
      'beneath',
    );
  });

  test('an export that cannot be put where it was asked to go leaves '
      'nothing beside it', () async {
    final notebook = await store.library.createNotebook(title: 'Physics');
    final folder = Directory.systemTemp.createTempSync('aantekening_export_');
    addTearDown(() => folder.deleteSync(recursive: true));
    // A folder, not empty, stands where the export is to go.
    final target = p.join(folder.path, 'Physics.aantekening');
    File(p.join(target, 'inside')).createSync(recursive: true);

    await expectLater(
      store.exports.write(target, notebooks: <String>[notebook.id]),
      throwsA(isA<FileSystemException>()),
    );
    expect(File('$target.tmp').existsSync(), isFalse);
  });

  group('assets', () {
    test('deduplicates identical content', () async {
      final bytes = Uint8List.fromList(List<int>.generate(64, (i) => i));

      final first = await store.assets.importBytes(
        bytes,
        mimeType: 'image/png',
      );
      final second = await store.assets.importBytes(
        bytes,
        mimeType: 'image/png',
      );

      expect(second.id, first.id);
      expect(await store.assets.totalBytes(), 64);
    });

    test('keeps one copy of content imported twice at once', () async {
      final bytes = Uint8List.fromList(List<int>.generate(64, (i) => i));

      final first = store.assets.importBytes(bytes, mimeType: 'image/png');
      final second = store.assets.importBytes(bytes, mimeType: 'image/png');
      // One import, its file written once: on Windows two files moved over
      // one name at once can leave the second refused.
      expect(second, same(first));
      final both = await Future.wait(<Future<AssetRef>>[first, second]);

      expect(both.last.id, both.first.id);
      expect(await store.assets.totalBytes(), 64);
    });

    test(
      'writes again the bytes of a known asset whose file is gone',
      () async {
        final bytes = Uint8List.fromList(<int>[5, 6, 7, 8]);
        final asset = await store.assets.importBytes(
          bytes,
          mimeType: 'image/png',
        );
        store.assets.fileFor(asset).deleteSync();

        final again = await store.assets.importBytes(
          bytes,
          mimeType: 'image/png',
        );

        expect(again.id, asset.id);
        expect(await store.assets.readBytes(asset.id), bytes);
      },
    );

    test('reads back what was imported', () async {
      final bytes = Uint8List.fromList(<int>[1, 2, 3, 4]);
      final asset = await store.assets.importBytes(
        bytes,
        mimeType: 'application/pdf',
        originalName: 'lecture.pdf',
      );

      expect(await store.assets.readBytes(asset.id), bytes);
      expect((await store.assets.find(asset.id))!.originalName, 'lecture.pdf');
    });

    test('collects assets no live page references', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      final asset = await store.assets.importBytes(
        Uint8List.fromList(<int>[9, 9, 9]),
        mimeType: 'image/png',
      );

      final document = PageDocument.empty(id: page.id).withElementAdded(
        ImageElement(
          id: Ulid.generate(),
          frame: const Frame(x: 0, y: 0, width: 100, height: 100),
          createdAt: 0,
          updatedAt: 0,
          assetId: asset.id,
        ),
      );
      await store.pages.saveDocument(page.id, document);

      expect(
        await store.assets.collectGarbage(),
        0,
        reason: 'the asset is still referenced',
      );

      store.bin.purgePage(page.id);

      expect(await store.assets.collectGarbage(grace: Duration.zero), 1);
      expect(await store.assets.find(asset.id), isNull);
    });

    test('saves a page showing a picture that is not here', () async {
      final sectionId = await workspace.seedSection();
      final page = await store.pages.createPage(sectionId: sectionId);
      final shown = await store.assets.importBytes(
        Uint8List.fromList(<int>[7, 7, 7]),
        mimeType: 'image/png',
      );
      ImageElement picture(String assetId) => ImageElement(
        id: Ulid.generate(),
        frame: const Frame(x: 0, y: 0, width: 100, height: 100),
        createdAt: 0,
        updatedAt: 0,
        assetId: assetId,
      );
      // A picture deleted for good since, and one a damaged page names
      // by nothing, beside one that is here.
      final document = PageDocument.empty(id: page.id)
          .withElementAdded(picture(shown.id))
          .withElementAdded(picture(Ulid.generate()))
          .withElementAdded(picture(''));

      await store.pages.saveDocument(page.id, document);

      expect((await store.pages.loadDocument(page.id))!.elements, hasLength(3));
      expect(store.pages.pageFile(page.id)!.assets.single.id, shown.id);
    });

    test('guesses media types from the file extension', () {
      expect(AssetStore.mimeTypeForPath('/tmp/a.PDF'), 'application/pdf');
      expect(AssetStore.mimeTypeForPath('/tmp/a.jpeg'), 'image/jpeg');
      expect(
        AssetStore.mimeTypeForPath('/tmp/a.xyz'),
        'application/octet-stream',
      );
    });
  });
}
