import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support.dart';

/// Files beside the pages and chats kept with the notes (ADR 60): kept,
/// replaced and taken back, found, binned, and the same on every computer.
void main() {
  group('files', () {
    late TestWorkspace workspace;
    late AantekeningStore store;
    late String sectionId;

    setUp(() async {
      workspace = TestWorkspace.create();
      store = workspace.store;
      sectionId = await workspace.seedSection();
    });

    tearDown(() => workspace.dispose());

    Future<AssetRef> asset(String text, {String type = 'text/html'}) =>
        store.assets.importBytes(
          Uint8List.fromList(utf8.encode(text)),
          mimeType: type,
          originalName: 'x.html',
        );

    test(
      'are added to a section, as arranged, and found by their words',
      () async {
        final first = await store.files.addFile(
          sectionId: sectionId,
          title: 'Integrale.html',
          asset: await asset('<p>Substitution</p>'),
          text: 'Substitution rule',
        );
        final second = await store.files.addFile(
          sectionId: sectionId,
          title: 'Altklausur.pdf',
          asset: await asset('%PDF', type: 'application/pdf'),
          text: 'Klausur 2024',
        );
        expect(
          (await store.files.listFiles(sectionId)).map((file) => file.id),
          <String>[first.id, second.id],
        );
        await store.files.arrangeFile(second.id);
        expect(
          (await store.files.listFiles(sectionId)).map((file) => file.id),
          <String>[second.id, first.id],
        );
        final hits = await store.files.search('substitu');
        expect(hits.single.file.id, first.id);
        expect(hits.single.snippet, contains('Substitution'));
        expect(await store.files.textOf(first.id), 'Substitution rule');
      },
    );

    test(
      'keep five earlier contents, and the person\'s last besides',
      () async {
        final mine = await store.files.addFile(
          sectionId: sectionId,
          title: 'Summary.html',
          asset: await asset('mine'),
        );
        var file = mine;
        for (var i = 0; i < 8; i++) {
          file = await store.files.replaceContents(
            mine.id,
            asset: await asset('agent $i'),
            by: 'Claude Code',
            chat: 'chat-$i',
          );
        }
        expect(file.earlier, hasLength(FileRef.keptEarlier + 1));
        expect(file.earlier.last.isPersons, isTrue);
        expect(file.earlier.last.asset.id, mine.contents.asset.id);
        expect(file.chats.first, 'chat-7');

        // Taken back: the person's choice now, and the agent's last kept.
        final chosen = await store.files.chooseEarlier(
          mine.id,
          mine.contents.asset.sha256,
          text: 'mine',
        );
        expect(chosen.contents.asset.sha256, mine.contents.asset.sha256);
        expect(chosen.contents.isPersons, isTrue);
        expect(chosen.earlier.first.chat, 'chat-7');
        expect(
          chosen.earlier.where(
            (held) => held.asset.sha256 == mine.contents.asset.sha256,
          ),
          isEmpty,
        );
      },
    );

    test('hold their assets against collection, earlier ones too', () async {
      final first = await asset('first');
      final file = await store.files.addFile(
        sectionId: sectionId,
        title: 'a.html',
        asset: first,
      );
      await store.files.replaceContents(file.id, asset: await asset('second'));
      expect(await store.assets.collectGarbage(grace: Duration.zero), 0);
      expect(await store.assets.find(first.id), isNotNull);
    });

    test('go into the bin, come out, and go for good', () async {
      final file = await store.files.addFile(
        sectionId: sectionId,
        title: 'Sheet.pdf',
        asset: await asset('%PDF', type: 'application/pdf'),
      );
      await store.files.deleteFile(file.id);
      expect(await store.files.listFiles(sectionId), isEmpty);
      final entry = (await store.bin.list()).single;
      expect(entry.kind, BinKind.file);
      expect(entry.place, <String>['Maths', 'Analysis']);
      await store.bin.restore(entry);
      expect(await store.files.listFiles(sectionId), hasLength(1));

      await store.files.deleteFile(file.id);
      await store.bin.empty();
      expect(await store.files.findFile(file.id), isNull);
      expect(await store.files.search('Sheet'), isEmpty);
    });

    test('go with their section when it is deleted for good', () async {
      final file = await store.files.addFile(
        sectionId: sectionId,
        title: 'Sheet.pdf',
        asset: await asset('%PDF', type: 'application/pdf'),
      );
      await store.library.deleteSection(sectionId);
      await store.bin.empty();
      expect(await store.files.findFile(file.id), isNull);
    });
  });

  group('chats', () {
    late TestWorkspace workspace;
    late AantekeningStore store;

    setUp(() => store = (workspace = TestWorkspace.create()).store);
    tearDown(() => workspace.dispose());

    ChatRef chat(String id, {ChatNotes notes = ChatNotes.none, int at = 1}) =>
        ChatRef(
          id: id,
          agent: 'claudeCode',
          title: 'About waves',
          createdAt: at,
          updatedAt: at,
          notes: notes,
        );

    test('are kept whole, listed the latest first, and searched', () async {
      await store.chats.saveChat(chat('a'), <Object?>[
        <String, Object?>{'prompt': 'What is a standing wave?'},
        <String, Object?>{'answer': 'Two waves meeting'},
      ]);
      await store.chats.saveChat(chat('b', at: 2), <Object?>[
        <String, Object?>{'prompt': 'Fourier series'},
      ]);
      expect((await store.chats.listChats()).map((chat) => chat.id), <String>[
        'b',
        'a',
      ]);
      expect(
        (await store.chats.listChats(query: 'meeting')).map((c) => c.id),
        <String>['a'],
      );
      final kept = store.chats.chatFile('a')!;
      expect(kept.transcript, hasLength(2));
      expect(kept.chat.title, 'About waves');
    });

    test('are found from the notes they touched, and by notebook', () async {
      final sectionId = await workspace.seedSection();
      final section = (await store.library.findSection(sectionId))!;
      final page = await store.pages.createPage(sectionId: sectionId);
      final other = await workspace.seedSection(notebook: 'Physics');
      await store.chats.saveChat(
        chat('a', notes: ChatNotes(read: <String>[page.id])),
        const <Object?>[],
      );
      await store.chats.saveChat(
        chat('b', notes: ChatNotes(given: <String>[other])),
        const <Object?>[],
      );
      expect(
        (await store.chats.chatsAbout(<String>[page.id])).map((c) => c.id),
        <String>['a'],
      );
      expect(
        (await store.chats.listChats(notebookId: section.notebookId))
            .map((c) => c.id),
        <String>['a'],
      );
      expect((await store.chats.chatNotebooks())['a'], <String>{
        section.notebookId,
      });
      expect((await store.chats.chatCounts())[page.id], 1);

      await store.chats.addNotes('b', ChatNotes(made: <String>[page.id]));
      expect((await store.chats.chatCounts())[page.id], 2);
    });

    test('go into the bin and out of it', () async {
      await store.chats.saveChat(chat('a'), const <Object?>[]);
      await store.chats.deleteChat('a');
      expect(await store.chats.listChats(), isEmpty);
      final entry = (await store.bin.list()).single;
      expect(entry.kind, BinKind.chat);
      await store.bin.restore(entry);
      expect(await store.chats.listChats(), hasLength(1));
      await store.chats.deleteChat('a');
      await store.bin.empty();
      expect(store.chats.chatFile('a'), isNull);
    });
  });

  group('in the notes folder', () {
    late Directory root;
    late String notes;

    setUp(() {
      root = Directory.systemTemp.createTempSync('aantekening_files_');
      notes = p.join(root.path, 'Notes');
    });

    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    // Every file of the folder is named by a ULID.
    final chatId = Ulid.generate();

    Future<AantekeningStore> computer(String name) => AantekeningStore.open(
      notesFolder: notes,
      indexFolder: p.join(root.path, 'index-$name'),
      automatic: false,
    );

    test(
      'files and chats reach another computer, and their deletion does',
      () async {
        final a = await computer('a');
        addTearDown(a.close);
        final notebook = await a.library.createNotebook(title: 'Maths');
        final section = await a.library.createSection(
          notebookId: notebook.id,
          title: 'Analysis',
        );
        final bytes = Uint8List.fromList(utf8.encode('<h1>Integrale</h1>'));
        final file = await a.files.addFile(
          sectionId: section.id,
          title: 'Integrale.html',
          asset: await a.assets.importBytes(bytes, mimeType: 'text/html'),
          text: 'Integrale',
          by: 'Claude Code',
          chat: chatId,
        );
        await a.chats.saveChat(
          ChatRef(
            id: chatId,
            agent: 'claudeCode',
            title: 'Integrale',
            createdAt: 1,
            updatedAt: 1,
            notes: ChatNotes(made: <String>[file.id]),
          ),
          <Object?>[
            <String, Object?>{'prompt': 'Make me a Lernskript'},
          ],
        );
        await a.mirror!.flush();
        expect(
          File(p.join(notes, 'files', '${file.id}.json.gz')).existsSync(),
          isTrue,
        );
        expect(
          File(p.join(notes, 'chats', '$chatId.json.gz')).existsSync(),
          isTrue,
        );

        final b = await computer('b');
        addTearDown(b.close);
        final there = (await b.files.listFiles(section.id)).single;
        expect(there.title, 'Integrale.html');
        expect(there.contents.by, 'Claude Code');
        expect(
          await File(
            b.assets
                .fileFor((await b.assets.find(there.contents.asset.id))!)
                .path,
          ).readAsBytes(),
          bytes,
        );
        expect((await b.files.search('integrale')).single.file.id, file.id);
        expect(b.chats.chatFile(chatId)!.transcript, hasLength(1));
        expect((await b.chats.chatsAbout(<String>[file.id])).single.id, chatId);

        await a.files.deleteFile(file.id);
        await a.bin.empty();
        await a.chats.deleteChat(chatId);
        await a.bin.empty();
        await a.mirror!.flush();
        await b.mirror!.scan();
        expect(await b.files.findFile(file.id), isNull);
        expect(b.chats.chatFile(chatId), isNull);
      },
    );

    test('a chat changed on two computers keeps both', () async {
      final a = await computer('a');
      addTearDown(a.close);
      ChatRef chat(String title) => ChatRef(
        id: chatId,
        agent: 'opencode',
        title: title,
        createdAt: 1,
        updatedAt: 1,
      );
      await a.chats.saveChat(chat('Waves'), const <Object?>[]);
      await a.mirror!.flush();
      final b = await computer('b');
      addTearDown(b.close);

      await b.chats.saveChat(chat('Waves'), <Object?>[
        <String, Object?>{'prompt': 'on b'},
      ]);
      await b.mirror!.flush();
      await a.chats.saveChat(chat('Waves'), <Object?>[
        <String, Object?>{'prompt': 'on a'},
      ]);
      await a.mirror!.flush();

      final titles = (await a.chats.listChats()).map((c) => c.title).toList()
        ..sort();
      expect(titles, <String>['Waves', 'Waves (other version)']);
    });

    test('an export holds a section\'s files', () async {
      final a = await computer('a');
      addTearDown(a.close);
      final notebook = await a.library.createNotebook(title: 'Maths');
      final section = await a.library.createSection(
        notebookId: notebook.id,
        title: 'Analysis',
      );
      final file = await a.files.addFile(
        sectionId: section.id,
        title: 'a.pdf',
        asset: await a.assets.importBytes(
          Uint8List.fromList(<int>[1, 2, 3]),
          mimeType: 'application/pdf',
        ),
      );
      final target = p.join(root.path, 'export.zip');
      await a.exports.write(target, notebooks: <String>[notebook.id]);
      final names = <String>[
        for (final entry
            in ZipDecoder().decodeBytes(File(target).readAsBytesSync()).files)
          entry.name,
      ];
      expect(names, contains('files/${file.id}.json.gz'));
      expect(
        names,
        contains(
          'assets/${file.contents.asset.sha256.substring(0, 2)}/'
          '${file.contents.asset.sha256}',
        ),
      );
    });
  });
}
