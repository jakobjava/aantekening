import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late TestWorkspace workspace;
  late AantekeningStore store;
  late String section;

  setUp(() async {
    workspace = TestWorkspace.create();
    store = workspace.store;
    section = await workspace.seedSection();
  });

  tearDown(() => workspace.dispose());

  Future<String> page([String title = '']) async =>
      (await store.pages.createPage(sectionId: section, title: title)).id;

  test('a tag typed is trimmed of its # and its spaces', () {
    expect(TagRepository.normalize('  #exam '), 'exam');
    expect(TagRepository.normalize('##Lab   work'), 'Lab work');
    expect(TagRepository.normalize(' # '), isNull);
  });

  test('a page is given tags, and has those and no others', () async {
    final id = await page();
    await store.tags.setTags(id, <String>['exam', '#lab', 'exam', ' ']);
    expect(await store.tags.tagsOf(id), <String>['exam', 'lab']);
    await store.tags.setTags(id, <String>['lab', 'homework']);
    expect(await store.tags.tagsOf(id), <String>['homework', 'lab']);
    await store.tags.setTags(id, const <String>[]);
    expect(await store.tags.tagsOf(id), isEmpty);
    expect(await store.tags.listTags(), isEmpty, reason: 'none left unused');
  });

  test('a tag is spelled as the one there is, whatever its case', () async {
    final first = await page();
    final second = await page();
    await store.tags.setTags(first, <String>['Exam']);
    await store.tags.setTags(second, <String>['exam']);
    expect(await store.tags.tagsOf(second), <String>['Exam']);
    expect(await store.tags.listTags(), <TagCount>[(name: 'Exam', pages: 2)]);
  });

  test('a tag is told apart without regard to case beyond ASCII', () async {
    final first = await page();
    final second = await page();
    await store.tags.setTags(first, <String>['Übung']);
    await store.tags.setTags(second, <String>['übung']);
    expect(await store.tags.tagsOf(second), <String>['Übung']);
    await store.tags.renameTag('übung', 'Übungen');
    expect(await store.tags.tagsOf(first), <String>['Übungen']);
    expect(await store.tags.tagsOf(second), <String>['Übungen']);
    await store.tags.removeTag('ÜBUNGEN');
    expect(await store.tags.listTags(), isEmpty);
  });

  test('tags are listed by name, counting only pages out of the bin', () async {
    final kept = await page();
    final binned = await page();
    await store.tags.setTags(kept, <String>['lab', 'Exam']);
    await store.tags.setTags(binned, <String>['exam', 'zoology']);
    await store.pages.deletePage(binned);
    expect(await store.tags.listTags(), <TagCount>[
      (name: 'Exam', pages: 1),
      (name: 'lab', pages: 1),
    ]);
    expect(await store.tags.tagsByPage(), <String, List<String>>{
      kept: <String>['Exam', 'lab'],
      binned: <String>['Exam', 'zoology'],
    });
  });

  test('a tag renamed is renamed on every page, and merged', () async {
    final first = await page();
    final second = await page();
    await store.tags.setTags(first, <String>['exam', 'lab']);
    await store.tags.setTags(second, <String>['test']);
    await store.tags.renameTag('test', 'Exam');
    expect(await store.tags.tagsOf(second), <String>['exam']);
    expect(await store.tags.listTags(), <TagCount>[
      (name: 'exam', pages: 2),
      (name: 'lab', pages: 1),
    ]);
    await store.tags.renameTag('exam', 'Exam');
    expect(await store.tags.tagsOf(first), <String>['Exam', 'lab']);
    expect(await store.tags.tagsOf(second), <String>['Exam']);
  });

  test('a tag removed is taken off every page', () async {
    final first = await page();
    final second = await page();
    await store.tags.setTags(first, <String>['exam', 'lab']);
    await store.tags.setTags(second, <String>['Exam']);
    await store.tags.removeTag('exam');
    expect(await store.tags.tagsOf(first), <String>['lab']);
    expect(await store.tags.tagsOf(second), isEmpty);
  });

  test('tagging is no change to the page, but goes into its file', () async {
    final id = await page('Strahlung');
    final before = await store.pages.findPage(id);
    await store.tags.setTags(id, <String>['exam']);
    expect((await store.pages.findPage(id))!.updatedAt, before!.updatedAt);
    expect(store.pages.pageFile(id)!.tags, <String>['exam']);
    final queued = store.database.select(
      "SELECT 1 FROM mirror_outbox WHERE kind = 'page' AND id = ?",
      <Object?>[id],
    );
    expect(queued, isNotEmpty);
  });

  test('a page from another computer brings its tags', () async {
    final id = await page();
    await store.tags.setTags(id, <String>['exam']);
    store.pages.putPage(
      PageFile(
        page: (await store.pages.findPage(id))!,
        document: PageDocument.empty(id: id),
        tags: const <String>['lab', 'exam'],
      ),
    );
    expect(await store.tags.tagsOf(id), <String>['exam', 'lab']);
  });

  test('a copied page keeps its tags', () async {
    final id = await page('Original');
    await store.tags.setTags(id, <String>['exam']);
    final copy = await store.pages.copyPage(id, sectionId: section);
    expect(await store.tags.tagsOf(copy.id), <String>['exam']);
  });
}
