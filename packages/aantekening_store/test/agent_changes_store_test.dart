import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A page an agent changed (ADR 59) is kept whole wherever a page goes:
/// in the index, in its file in the notes folder — of the next format, so
/// that an older build leaves it alone — read by another computer, copied,
/// and with the pictures what is hidden shows kept.
void main() {
  late Directory root;
  late String notes;

  setUp(() {
    root = Directory.systemTemp.createTempSync('aantekening_agent_');
    notes = p.join(root.path, 'Notes');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Future<AantekeningStore> computer(String name) => AantekeningStore.open(
    notesFolder: notes,
    indexFolder: p.join(root.path, 'index-$name'),
    automatic: false,
  );

  Future<(String, String)> seed(AantekeningStore store) async {
    final notebook = await store.library.createNotebook(title: 'Physics');
    final section = await store.library.createSection(
      notebookId: notebook.id,
      title: 'Waves',
    );
    final page = await store.pages.createPage(
      sectionId: section.id,
      title: 'Standing waves',
    );
    return (section.id, page.id);
  }

  TextElement box(String text) => TextElement(
    id: 'b',
    frame: const Frame(x: 10, y: 10, width: 300, height: 80),
    createdAt: 0,
    updatedAt: 0,
    blocks: <TextBlock>[TextBlock.plain(text)],
  );

  PageDocument changed(String pageId) => (AgentEdit(
    PageDocument(id: pageId, elements: <NoteElement>[box('Nodes are fixed.')]),
    const AgentChange(id: 'c1', by: 'Claude Code', at: 1),
  )..replace('fixed', 'still')).finish();

  String? shown(PageDocument? page) {
    final element = page?.elementById('b');
    return element is TextElement ? element.blocks.single.plainText : null;
  }

  test('kept in the index and the folder, and read by another computer, '
      'whole', () async {
    final store = await computer('a');
    addTearDown(store.close);
    final (_, pageId) = await seed(store);
    await store.pages.saveDocument(pageId, changed(pageId));

    final loaded = await store.pages.loadDocument(pageId);
    expect(shown(loaded), 'Nodes are still.');
    expect(loaded!.agentChanges.single.id, 'c1');
    expect(
      shown(loaded.withAgentChangeSwitched('c1', on: false)),
      'Nodes are fixed.',
    );
    // Searched for as it is shown.
    expect(
      (await store.search.search('still')).map((hit) => hit.pageId),
      contains(pageId),
    );
    expect(
      (await store.search.search('fixed')).map((hit) => hit.pageId),
      isNot(contains(pageId)),
    );

    await store.mirror!.flush();
    final bytes = File(p.join(notes, 'pages', '$pageId.json.gz'))
        .readAsBytesSync();
    final json =
        jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, Object?>;
    expect(json['format'], EntityFile.newestFormat);
    // As a build that reads no further than the first format finds it.
    expect(EntityFile.isNewer(bytes), isFalse);
    expect(
      (jsonDecode(utf8.decode(gzip.decode(bytes))) as Map)['format'],
      greaterThan(EntityFile.format),
    );

    final other = await computer('b');
    addTearDown(other.close);
    final read = await other.pages.loadDocument(pageId);
    expect(shown(read), 'Nodes are still.');
    expect(
      shown(read!.withAgentChangeSwitched('c1', on: false)),
      'Nodes are fixed.',
    );
  });

  test('a page no agent changed is of the first format still', () async {
    final store = await computer('a');
    addTearDown(store.close);
    final (_, pageId) = await seed(store);
    await store.pages.saveDocument(
      pageId,
      PageDocument(id: pageId, elements: <NoteElement>[box('Plain.')]),
    );
    await store.mirror!.flush();
    final bytes = File(p.join(notes, 'pages', '$pageId.json.gz'))
        .readAsBytesSync();
    final json =
        jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, Object?>;
    expect(json['format'], EntityFile.format);
  });

  test('a page copied keeps what agents changed', () async {
    final store = await computer('a');
    addTearDown(store.close);
    final (sectionId, pageId) = await seed(store);
    await store.pages.saveDocument(pageId, changed(pageId));
    final copy = await store.pages.copyPage(pageId, sectionId: sectionId);
    final read = await store.pages.loadDocument(copy.id);
    expect(read!.id, copy.id);
    expect(
      shown(read.withAgentChangeSwitched('c1', on: false)),
      'Nodes are fixed.',
    );
  });

  test('a picture only what is hidden shows is not cleared away', () async {
    final store = await computer('a');
    addTearDown(store.close);
    final (_, pageId) = await seed(store);
    final asset = await store.assets.importBytes(
      Uint8List.fromList(utf8.encode('a picture')),
      mimeType: 'image/png',
    );
    final picture = ImageElement(
      id: 'pic',
      frame: const Frame(x: 0, y: 0, width: 100, height: 100),
      createdAt: 0,
      updatedAt: 0,
      assetId: asset.id,
    );
    final hidden = (AgentEdit(
      PageDocument(id: pageId, elements: <NoteElement>[picture]),
      const AgentChange(id: 'c1', by: 'Claude Code', at: 1),
    )..hideElement('pic')).finish();
    expect(hidden.elements, isEmpty);
    expect(hidden.referencedAssetIds, <String>{asset.id});
    await store.pages.saveDocument(pageId, hidden);

    final assets = AssetStore(
      store.database,
      store.assets.rootDirectory,
      clock: () => DateTime.now().add(const Duration(days: 1)),
    );
    expect(await assets.collectGarbage(), 0);
    expect(store.assets.fileFor(asset).existsSync(), isTrue);
  });
}
