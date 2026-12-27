import 'dart:convert';
import 'dart:io';

import 'package:aantekening/src/chat/chat.dart';
import 'package:aantekening/src/chat/chat_pane.dart';
import 'package:aantekening/src/chat/handover.dart';
import 'package:aantekening/src/files/bin_view.dart';
import 'package:aantekening/src/files/notes_location.dart';
import 'package:aantekening/src/layer/layer.dart';
import 'package:aantekening/src/layer/layer_pane.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/shell/picker.dart';
import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'fake_agent.dart';
import 'shell_harness.dart' show pressChord;

/// Files beside the pages, and chats kept with the notes (ADR 60), in the
/// window.
void main() {
  late Directory folder;
  late AantekeningStore store;
  late Preferences preferences;
  late Section section;
  late Object tabs;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('aantekening_files_');
    store = AantekeningStore.inMemory(
      assetDirectory: Directory(p.join(folder.path, 'assets'))..createSync(),
    );
    final notebook = await store.library.createNotebook(title: 'Wiskunde');
    section = await store.library.createSection(
      notebookId: notebook.id,
      title: 'Analyse',
    );
    final page = await store.pages.createPage(
      sectionId: section.id,
      title: 'Integralen',
    );
    tabs = <Object?>[
      <String, Object?>{
        'notebook': notebook.id,
        'section': section.id,
        'page': page.id,
      },
    ];
    preferences = Preferences.inMemory(<String, Object?>{'tabs': tabs});
  });

  tearDown(() async {
    await store.close();
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  });

  Future<void> open(WidgetTester tester, {FakeAgents? agents}) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeProvider.overrideWith((ref) async => store),
          preferencesProvider.overrideWith((ref) async => preferences),
          supportFolderProvider.overrideWith((ref) async => folder.path),
          agentLauncherProvider.overrideWithValue(
            (agents ?? FakeAgents()).launcher,
          ),
        ],
        child: MaterialApp(theme: AppTheme.desk(), home: const HomeShell()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Adds a file named [name] holding [text] to the section: its bytes
  /// written for real, away from the test's own time.
  Future<FileRef> addFile(
    WidgetTester tester,
    String name,
    String text, {
    String? by,
  }) async {
    final asset = await tester.runAsync(
      () => store.assets.importBytes(
        Uint8List.fromList(utf8.encode(text)),
        mimeType: mimeTypeOfName(name),
        originalName: name,
      ),
    );
    return store.files.addFile(
      sectionId: section.id,
      title: name,
      asset: asset!,
      text: text,
      by: by,
    );
  }

  Future<void> showPicker(WidgetTester tester) async {
    await pressChord(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.keyE,
    ]);
    await tester.pumpAndSettle();
  }

  Finder inPicker(Finder finder) =>
      find.descendant(of: find.byType(Picker), matching: finder);

  testWidgets('a section\'s files follow its pages in the picker, marked '
      'with their kind and maker', (tester) async {
    await addFile(tester, 'Altklausur.pdf', '%PDF');
    await addFile(
      tester,
      'Lernskript.html',
      '<h1>Integrale</h1>',
      by: 'Claude Code',
    );
    await open(tester);
    await showPicker(tester);

    final page = tester.getTopLeft(inPicker(find.text('Integralen')));
    final exam = tester.getTopLeft(inPicker(find.text('Altklausur.pdf')));
    final script = tester.getTopLeft(inPicker(find.text('Lernskript.html')));
    expect(exam.dy, greaterThan(page.dy));
    expect(script.dy, greaterThan(exam.dy));
    expect(inPicker(find.text('PDF')), findsOneWidget);
    expect(inPicker(find.text('HTML · Claude Code')), findsOneWidget);
  });

  testWidgets('a file deleted is in the bin, as a file', (tester) async {
    final file = await addFile(tester, 'Blatt.txt', 'Aufgabe 1');
    await store.files.deleteFile(file.id);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeProvider.overrideWith((ref) async => store),
          preferencesProvider.overrideWith((ref) async => preferences),
        ],
        child: MaterialApp(
          theme: AppTheme.desk(),
          home: Scaffold(
            body: BinView(
              place: ViewPlace(
                'Bin',
                pressed: 'b',
                builder: (_) => const SizedBox(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Blatt.txt'), findsOneWidget);
    expect(find.textContaining('Analyse  today at'), findsOneWidget);
    expect(find.widgetWithText(LayerPane, 'Deleted'), findsOneWidget);
  });

  testWidgets('chats once kept in the preferences are kept with the notes', (
    tester,
  ) async {
    preferences = Preferences.inMemory(<String, Object?>{
      'tabs': tabs,
      'chat.history': <Object?>[
        <String, Object?>{
          'id': 'old1',
          'agent': 'claudeCode',
          'title': 'Over integralen',
          'at': 1700000000000,
          'conversation': 'c-1',
          'transcript': <Object?>[
            <String, Object?>{'prompt': 'Over integralen'},
            <String, Object?>{'answer': 'Zeker.'},
          ],
        },
      ],
      'chat.current': 'old1',
    });
    await open(tester);
    await pressChord(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.keyJ,
    ]);
    await tester.pumpAndSettle();

    final kept = (await store.chats.listChats()).single;
    expect(kept.title, 'Over integralen');
    expect(kept.conversation, 'c-1');
    expect(Ulid.isValid(kept.id), isTrue);
    expect(preferences['chat.history'], isNull);
    expect(preferences['chat.current'], kept.id);
    expect(
      find.descendant(of: find.byType(ChatPane), matching: find.text('Zeker.')),
      findsOneWidget,
    );
  });

  testWidgets('what the agent did with the notes is kept with its chat, and '
      'what it made is shown in it', (tester) async {
    final agents = FakeAgents();
    await open(tester, agents: agents);
    final made = await addFile(
      tester,
      'Lernskript.html',
      '<p>x</p>',
      by: 'Claude Code',
    );
    await pressChord(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.keyJ,
    ]);
    await tester.pumpAndSettle();
    final chat = agents.chats.single!;
    // As aantekening-mcp tells it, while the agent works.
    File(p.join(folder.path, 'chat', 'touched', '$chat.jsonl'))
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '${jsonEncode(<String, String>{'how': 'made', 'id': made.id})}\n',
      );
    await tester.enterText(
      find.descendant(
        of: find.byType(ChatPane),
        matching: find.byType(TextField),
      ),
      'Maak een Lernskript',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    final kept = (await store.chats.listChats()).single;
    expect(kept.id, chat);
    expect(kept.notes.made, <String>[made.id]);
    expect(kept.notes.given, isNotEmpty, reason: 'the page open was given');
    expect((await store.chats.chatsAbout(<String>[made.id])).single.id, chat);
    expect(
      find.descendant(
        of: find.byType(ChatPane),
        matching: find.text('Lernskript.html'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a chat with nothing said is not opened in its agent\'s app', (
    tester,
  ) async {
    await open(tester);
    await pressChord(tester, <LogicalKeyboardKey>[
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.keyJ,
    ]);
    await tester.pumpAndSettle();
    final button = tester.widget<TextButton>(
      find.ancestor(
        of: find.text('Open in ${AgentKind.claudeCode.label}'),
        matching: find.byType(TextButton),
      ),
    );
    expect(button.onPressed, isNull);
  });

  group('the terminal a chat goes on in', () {
    test('is the one named, as it is run', () {
      final named = findTerminal(
        '~/.config/sway/term.py --float',
        environment: const <String, String>{'HOME': '/home/a', 'PATH': ''},
      )!;
      // Joined as the system joins paths: with a backslash on Windows.
      expect(named.program, p.join('/home/a', '.config/sway/term.py'));
      expect(named.before, <String>['--float']);
    });

    test(
      'else the one TERMINAL names, with what it takes before a command',
      () {
        final terminal = findTerminal(
          null,
          environment: const <String, String>{
            'TERMINAL': 'alacritty',
            'PATH': '',
            'HOME': '/nowhere',
          },
        )!;
        expect(p.basename(terminal.program), 'alacritty');
        expect(terminal.before, <String>['-e']);
      },
    );
  });
}
