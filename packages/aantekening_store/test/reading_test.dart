import 'dart:io';
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support.dart';

/// The notes only read (ADR 65), as a phone reads them: everything in the
/// folder found, every change to it followed, and the folder left exactly
/// as it was, whatever happens.
void main() {
  late Directory root;
  late String notes;

  setUp(() {
    root = Directory.systemTemp.createTempSync('aantekening_reading_');
    notes = p.join(root.path, 'Notes');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Future<AantekeningStore> computer() => AantekeningStore.open(
    notesFolder: notes,
    indexFolder: p.join(root.path, 'index'),
    automatic: false,
  );

  Future<AantekeningStore> phone({bool automatic = false}) =>
      AantekeningStore.open(
        notesFolder: notes,
        indexFolder: p.join(root.path, 'phone'),
        automatic: automatic,
        reading: true,
      );

  /// Everything in the folder: each file's path, time and contents, and
  /// each folder.
  Map<String, Object> folderNow() => <String, Object>{
    for (final entity in Directory(notes).listSync(recursive: true))
      p.relative(entity.path, from: notes): entity is File
          ? '${entity.statSync().modified.microsecondsSinceEpoch} '
                '${entity.readAsBytesSync().join(',')}'
          : 'folder',
  };

  Future<({String section, String page, AssetRef asset})> seed(
    AantekeningStore store,
  ) async {
    final notebook = await store.library.createNotebook(title: 'Physics');
    final section = await store.library.createSection(
      notebookId: notebook.id,
      title: 'Mechanics',
    );
    final page = await store.pages.createPage(
      sectionId: section.id,
      title: 'Forces',
    );
    await store.pages.saveDocument(
      page.id,
      documentWithText(page.id, 'F = ma'),
    );
    final asset = await store.assets.importBytes(
      Uint8List.fromList(<int>[1, 2, 3]),
      mimeType: 'application/pdf',
      originalName: 'Exam.pdf',
    );
    await store.files.addFile(
      sectionId: section.id,
      title: 'Exam.pdf',
      asset: asset,
      text: 'question one',
    );
    await store.chats.saveChat(
      ChatRef(
        id: Ulid.generate(),
        agent: 'claudeCode',
        title: 'About forces',
        createdAt: 1,
        updatedAt: 1,
      ),
      const <Object?>[],
    );
    await store.mirror!.flush();
    return (section: section.id, page: page.id, asset: asset);
  }

  test('finds the pages, files and chats, and leaves the folder be', () async {
    final writing = await computer();
    final (:section, :page, :asset) = await seed(writing);
    await writing.close();
    final before = folderNow();

    final store = await phone(automatic: true);
    expect((await store.pages.listPages(section)).single.title, 'Forces');
    expect(
      (await store.pages.loadDocument(page))!.extractSearchText(),
      'F = ma',
    );
    expect((await store.files.listFiles(section)).single.title, 'Exam.pdf');
    expect(await store.assets.readBytes(asset.id), <int>[1, 2, 3]);
    expect((await store.chats.listChats()).single.title, 'About forces');
    expect((await store.search.search('ma')).single.pageId, page);
    await store.mirror!.scan();
    await store.close();
    expect(folderNow(), before);
  });

  test('follows what is changed and deleted elsewhere', () async {
    final writing = await computer();
    addTearDown(writing.close);
    final (:section, :page, asset: _) = await seed(writing);
    final store = await phone();
    addTearDown(store.close);

    await writing.pages.saveDocument(
      page,
      documentWithText(page, 'F = dp/dt, more fully'),
    );
    await writing.mirror!.flush();
    final changes = await store.mirror!.scan();
    expect(changes.pages, <String>{page});
    expect(
      (await store.pages.loadDocument(page))!.extractSearchText(),
      'F = dp/dt, more fully',
    );

    await writing.library.deleteSection(section);
    writing.bin.purgeSection(section);
    await writing.mirror!.flush();
    await store.mirror!.scan();
    expect(await store.pages.findPage(page), isNull);
  });

  test('writes nothing even where its own index was changed', () async {
    final writing = await computer();
    final (section: _, :page, asset: _) = await seed(writing);
    await writing.close();
    final before = folderNow();

    final store = await phone();
    await store.pages.saveDocument(page, documentWithText(page, 'by mistake'));
    await store.mirror!.flush();
    await store.close();
    expect(folderNow(), before);

    // And what the folder holds next is taken all the same.
    final again = await computer();
    await again.pages.saveDocument(page, documentWithText(page, 'on purpose'));
    await again.close();
    final reading = await phone();
    addTearDown(reading.close);
    expect(
      (await reading.pages.loadDocument(page))!.extractSearchText(),
      'on purpose',
    );
  });

  test('does not write again a file gone missing, nor lose its page', () async {
    final writing = await computer();
    final (section: _, :page, asset: _) = await seed(writing);
    await writing.close();
    final store = await phone();
    addTearDown(store.close);

    final file = File(p.join(notes, 'pages', '$page.json.gz'))..deleteSync();
    await store.mirror!.scan();
    await store.mirror!.flush();
    expect(file.existsSync(), isFalse);
    expect(await store.pages.findPage(page), isNotNull);
  });

  test("leaves a sync service's copies and unfinished writes", () async {
    final writing = await computer();
    final (section: _, :page, asset: _) = await seed(writing);
    await writing.close();
    final original = File(p.join(notes, 'pages', '$page.json.gz'));
    original.copySync(p.join(notes, 'pages', '$page-LAPTOP.json.gz'));
    File(p.join(notes, 'pages', '.old.tmp'))
      ..writeAsStringSync('half')
      ..setLastModifiedSync(DateTime(2020));
    final before = folderNow();

    final store = await phone();
    addTearDown(store.close);
    final changes = await store.mirror!.scan();
    expect(changes.damaged, isEmpty);
    expect(folderNow(), before);
  });

  test('reads a file set aside where it lies', () async {
    final writing = await computer();
    final (section: _, page: _, :asset) = await seed(writing);
    await writing.close();
    final digest = asset.sha256;
    final kept = File(p.join(notes, 'assets', digest.substring(0, 2), digest));
    final aside = File(p.join(notes, 'assets', '.removed', digest));
    aside.parent.createSync(recursive: true);
    kept.renameSync(aside.path);
    final before = folderNow();

    final store = await phone();
    addTearDown(store.close);
    expect(await store.assets.readBytes(asset.id), <int>[1, 2, 3]);
    expect(folderNow(), before);
  });

  test('takes no folder without notes for new ones', () async {
    await expectLater(phone(), throwsA(isA<NotesFolderMissing>()));
    expect(Directory(notes).existsSync(), isFalse);

    Directory(notes).createSync();
    await expectLater(phone(), throwsA(isA<NotesFolderMissing>()));
    expect(Directory(notes).listSync(), isEmpty);
  });

  test('reads beside a window working on the same notes', () async {
    // One index folder for both, as on one computer.
    final writing = await computer();
    addTearDown(writing.close);
    await seed(writing);
    final store = await AantekeningStore.open(
      notesFolder: notes,
      indexFolder: p.join(root.path, 'index'),
      automatic: false,
      reading: true,
    );
    addTearDown(store.close);
    expect((await store.library.listNotebooks()).single.title, 'Physics');
  });
}
