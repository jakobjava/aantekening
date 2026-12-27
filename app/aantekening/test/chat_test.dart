import 'dart:async';
import 'dart:io';

import 'package:aantekening/src/chat/chat.dart';
import 'package:aantekening/src/chat/chat_list.dart';
import 'package:aantekening/src/chat/chat_markdown.dart';
import 'package:aantekening/src/chat/chat_news.dart';
import 'package:aantekening/src/chat/chat_pane.dart';
import 'package:aantekening/src/chat/chats.dart';
import 'package:aantekening/src/chat/kept_chats.dart';
import 'package:aantekening/src/editor/agent_changes_view.dart';
import 'package:aantekening/src/editor/page_editor.dart';
import 'package:aantekening/src/files/notes_location.dart';
import 'package:aantekening/src/layer/layer_pane.dart';
import 'package:aantekening/src/look/chooser.dart';
import 'package:aantekening/src/look/floating_pane.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/preferences.dart';
import 'package:aantekening/src/providers.dart';
import 'package:aantekening/src/shell/home_shell.dart';
import 'package:aantekening/src/shell/library_actions.dart';
import 'package:aantekening/src/shell/picker.dart';
import 'package:aantekening/src/shell/status_line.dart';
import 'package:aantekening/src/shell/tabs.dart';
import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_math/aantekening_math.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as p;

import 'editor_harness.dart' show press, typeKeys;
import 'fake_agent.dart';
import 'shell_harness.dart' show pressChord;

void main() {
  late Directory assets;
  late AantekeningStore store;
  late Preferences preferences;
  late String pageId;

  setUp(() {
    assets = Directory.systemTemp.createTempSync('aantekening_chat_');
    store = AantekeningStore.inMemory(assetDirectory: assets);
  });

  tearDown(() async {
    await store.close();
    if (assets.existsSync()) assets.deleteSync(recursive: true);
  });

  /// The section the page shown is in.
  String tabsOfSection(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
          .read(tabsProvider)
          .notes
          .sectionId!;

  /// The window open on a page called Golven, the chat's agents [agents].
  Future<void> open(
    WidgetTester tester,
    FakeAgents agents, {
    String? support,
  }) async {
    final notebook = await store.library.createNotebook(title: 'Natuurkunde');
    final section = await store.library.createSection(
      notebookId: notebook.id,
      title: 'Golven',
    );
    final page = await store.pages.createPage(
      sectionId: section.id,
      title: 'Staande golven',
    );
    pageId = page.id;
    preferences = Preferences.inMemory(<String, Object?>{
      'tabs': <Object?>[
        <String, Object?>{
          'notebook': notebook.id,
          'section': section.id,
          'page': page.id,
        },
      ],
    });
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeProvider.overrideWith((ref) async => store),
          preferencesProvider.overrideWith((ref) async => preferences),
          agentLauncherProvider.overrideWithValue(agents.launcher),
          if (support != null)
            supportFolderProvider.overrideWith((ref) async => support),
        ],
        child: MaterialApp(theme: AppTheme.desk(), home: const HomeShell()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> toggleChat(WidgetTester tester) =>
      pressChord(tester, <LogicalKeyboardKey>[
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.keyJ,
      ]);

  Future<void> ask(WidgetTester tester, String text) async {
    await tester.enterText(
      find.descendant(
        of: find.byType(ChatPane),
        matching: find.byType(TextField),
      ),
      text,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
  }

  Finder inChat(Finder finder) =>
      find.descendant(of: find.byType(ChatPane), matching: finder);

  /// Chooses another agent than Claude Code, on the drop-down at the foot.
  Future<void> chooseAgent(WidgetTester tester, String agent) async {
    await tester.tap(inChat(find.text('Claude Code')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(agent));
  }

  group('a turn', () {
    test('knows the notes’ tools, whichever agent names them', () {
      ToolCall call(String title, [ToolKind kind = ToolKind.other]) =>
          ToolCall(id: title, title: title, kind: kind);
      expect(notesTool(call('mcp__aantekening__read_notes')), 'read_notes');
      expect(notesTool(call('aantekening_search_notes')), 'search_notes');
      expect(notesTool(call('Bash', ToolKind.execute)), isNull);
      expect(doingOf(call('aantekening_edit_page')), 'changing a page');
      expect(doingOf(call('Bash', ToolKind.execute)), 'running a command');
      expect(tookSaid(4200), '4 s');
      expect(tookSaid(125000), '2 min 5 s');
    });

    test('says in a line what the agent did', () {
      const round = ChatRound(
        prompt: ChatPrompt('Check sheet 8'),
        items: <ChatItem>[
          ChatTool(ToolCall(id: '1', title: 'mcp__aantekening__search_notes')),
          ChatTool(ToolCall(id: '2', title: 'mcp__aantekening__search_notes')),
          ChatTool(ToolCall(id: '3', title: 'Bash', kind: ToolKind.execute)),
        ],
        done: ChatDone(took: 41000, read: <String>['a', 'b']),
      );
      expect(
        workDone(
          round,
          made: const <String>[],
          changed: const <String>['Exercise sheet 8'],
        ),
        'read 2 pages, searched your notes twice, ran 1 command, '
        'changed Exercise sheet 8',
      );
    });
  });

  testWidgets('a turn says how long the agent worked and what it did, and '
      'what it changed is a click away', (tester) async {
    final support = Directory.systemTemp.createTempSync('aantekening_turn_');
    addTearDown(() => support.deleteSync(recursive: true));
    late String chatId;
    final agents = FakeAgents(
      (kind) => FakeAgent(
        kind: kind,
        turn: (agent, text, context) async {
          agent.tell(
            const AgentTool(
              ToolCall(
                id: 's',
                title: 'mcp__aantekening__search_notes',
                kind: ToolKind.search,
                status: ToolStatus.done,
              ),
            ),
          );
          // As aantekening-mcp tells what the agent did with the notes.
          File(touchedLogIn(support.path, chatId))
            ..createSync(recursive: true)
            ..writeAsStringSync(
              '{"how":"read","id":"$pageId"}\n'
              '{"how":"edited","id":"$pageId"}\n',
            );
          agent
            ..tell(const AgentText('I corrected it.'))
            ..tell(const AgentDone(StopReason.answered));
        },
      ),
    );
    await open(tester, agents, support: support.path);
    await toggleChat(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeShell)),
    );
    chatId = container.read(tabsProvider).chatInView!;
    await ask(tester, 'Is my answer right?');
    await tester.pumpAndSettle();

    expect(
      inChat(
        find.textContaining(
          RegExp(
            '^Worked for [^:]+: read 1 page, searched your notes once, '
            'changed Staande golven',
          ),
        ),
      ),
      findsOneWidget,
    );
    expect(inChat(find.text('changed')), findsOneWidget);
    expect(container.read(agentOverlayProvider), isFalse);
    // The link in the card, not the page's chip beneath.
    await tester.tap(
      inChat(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data == 'Staande golven' &&
              widget.style?.decoration == TextDecoration.underline,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(agentOverlayProvider),
      isTrue,
      reason: 'what was changed marked on the page',
    );
    // Shown beside the chat, which keeps the keys, to go on talking.
    expect(container.read(tabsProvider).notes.pageId, pageId);
    expect(container.read(tabsProvider).current.pane, SidePane.chat);

    // Changed and asked again.
    await tester.tap(inChat(find.text('Change the question')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byType(ChatPane),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      'Is my answer right?',
    );
    await tester.tap(inChat(find.text('Ask again')));
    await tester.pumpAndSettle();
    expect(agents.launched.single.asked, hasLength(2));
  });

  testWidgets('the page open goes with a question, unless left out; @ adds '
      'another', (tester) async {
    final agents = FakeAgents();
    await open(tester, agents);
    final other = await store.pages.createPage(
      sectionId: tabsOfSection(tester),
      title: 'Lopende golven',
    );
    ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
        .read(libraryRevisionProvider.notifier)
        .bump();
    await toggleChat(tester);
    await tester.pumpAndSettle();
    expect(inChat(find.text('Staande golven')), findsOneWidget, reason: 'chip');

    await tester.enterText(
      find.descendant(
        of: find.byType(ChatPane),
        matching: find.byType(TextField),
      ),
      'Compare with @',
    );
    await tester.pumpAndSettle();
    expect(find.byType(Chooser), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(Chooser),
        matching: find.byType(TextField),
      ),
      'lopende',
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(inChat(find.text('Lopende golven')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    final context = agents.launched.single.asked.single.context;
    expect(context, contains(pageId));
    expect(context, contains(other.id));
    expect(context, contains('also given'));
  });

  testWidgets('Ctrl+J opens the chat, which asks the agent what is typed, '
      'telling it the page open, and shows its answer set', (tester) async {
    final agents = FakeAgents(
      (kind) => FakeAgent(
        kind: kind,
        options: const <AgentOption>[longModels],
        turn: (agent, text, context) async => agent
          ..tell(const AgentText(r'A **standing** wave: $y = 2A\sin kx$'))
          ..tell(const AgentText('\n\n- nodes\n- antinodes'))
          ..tell(const AgentDone(StopReason.answered)),
      ),
    );
    await open(tester, agents);
    await toggleChat(tester);
    expect(find.byType(ChatPane), findsOneWidget);
    // Started as it opens, its model shown.
    expect(agents.launched.single.started, isTrue);
    expect(
      inChat(find.textContaining('A model with a very long name')),
      findsOneWidget,
    );

    await ask(tester, 'Explain this page');
    await tester.pumpAndSettle();
    final agent = agents.launched.single;
    expect(agent.asked.single.text, 'Explain this page');
    expect(agent.asked.single.context, contains('“Staande golven”'));
    expect(agent.asked.single.context, contains(pageId));
    // The question shows, and the answer, its formula typeset.
    expect(inChat(find.text('Explain this page')), findsOneWidget);
    expect(inChat(find.byType(MathView)), findsOneWidget);
    expect(inChat(find.text('antinodes')), findsOneWidget);
    // What the agent was told of the page is not shown.
    expect(inChat(find.textContaining('page id')), findsNothing);

    // Closed and opened again, the chat is as it was, the same agent.
    await toggleChat(tester);
    expect(find.byType(ChatPane), findsNothing);
    await toggleChat(tester);
    expect(inChat(find.text('Explain this page')), findsOneWidget);
    expect(agents.launched, hasLength(1));
    expect(agent.closed, isFalse);
  });

  testWidgets('leave asked for is given with the choice clicked', (
    tester,
  ) async {
    const request = PermissionRequest(
      id: 'R1',
      tool: ToolCall(
        id: 'T1',
        title: 'Write',
        kind: ToolKind.edit,
        detail: '/tmp/summary.md',
      ),
      choices: <PermissionChoice>[
        PermissionChoice(
          id: 'allow',
          label: 'Allow',
          kind: PermissionKind.allowOnce,
        ),
        PermissionChoice(
          id: 'deny',
          label: 'Deny',
          kind: PermissionKind.rejectOnce,
        ),
      ],
    );
    final answered = Completer<void>();
    final agents = FakeAgents(
      (kind) => FakeAgent(
        kind: kind,
        turn: (agent, text, context) async {
          agent
            ..tell(AgentTool(request.tool))
            ..tell(const AgentAsks(request));
          await answered.future;
          agent
            ..tell(AgentTool(request.tool.copyWith(status: ToolStatus.done)))
            ..tell(const AgentText('Written.'))
            ..tell(const AgentDone(StopReason.answered));
        },
      ),
    );
    await open(tester, agents);
    await toggleChat(tester);
    await ask(tester, 'Write a summary');
    await tester.pump(const Duration(milliseconds: 100));
    expect(inChat(find.text('Asks to use Write')), findsOneWidget);
    // The request shown; the call itself among the steps, folded away.
    expect(inChat(find.text('/tmp/summary.md')), findsOneWidget);
    expect(
      inChat(find.textContaining('waiting for your leave')),
      findsOneWidget,
    );
    await tester.tap(inChat(find.text('Allow')));
    await tester.pump();
    final agent = agents.launched.single;
    expect(agent.answers.single.$1, same(request));
    expect(agent.answers.single.$2, 'allow');
    answered.complete();
    await tester.pumpAndSettle();
    // Answered, it is among the steps, folded into what they came to;
    // unfolded, it says how it was answered, and offers nothing more.
    expect(inChat(find.text('Written.')), findsOneWidget);
    expect(inChat(find.text('Allow')), findsNothing);
    await tester.tap(inChat(find.textContaining('Worked for')));
    await tester.pumpAndSettle();
    expect(inChat(find.widgetWithText(TextButton, 'Allow')), findsNothing);
    expect(inChat(find.text('Allow')), findsOneWidget);
  });

  testWidgets('Stop stops the answer', (tester) async {
    final agents = FakeAgents(
      (kind) => FakeAgent(
        kind: kind,
        turn: (agent, text, context) async {
          agent.tell(const AgentText('Thinking long'));
          await agent.stopping.future;
          agent.tell(const AgentDone(StopReason.stopped));
        },
      ),
    );
    await open(tester, agents);
    await toggleChat(tester);
    await ask(tester, 'Take your time');
    await tester.pump(const Duration(milliseconds: 100));
    // While it answers, nothing more is sent.
    await ask(tester, 'And another thing');
    expect(agents.launched.single.asked, hasLength(1));
    await tester.tap(inChat(find.text('Stop')));
    await tester.pumpAndSettle();
    expect(agents.launched.single.stopped, isTrue);
    expect(inChat(find.text('Send')), findsOneWidget);
    expect(inChat(find.text('Stop')), findsNothing);
  });

  testWidgets('an agent that cannot be started says why, and is tried '
      'again when asked', (tester) async {
    final agents = FakeAgents()
      ..unavailable = const AgentUnavailable(
        'Claude Code is not installed, or not where it can be found.',
      );
    await open(tester, agents);
    await toggleChat(tester);
    expect(
      inChat(
        find.text(
          'Claude Code is not installed, or not where it can be found.',
        ),
      ),
      findsOneWidget,
    );
    agents.unavailable = null;
    await ask(tester, 'Hello?');
    await tester.pumpAndSettle();
    expect(inChat(find.text('You asked: Hello?')), findsOneWidget);
  });

  testWidgets('another agent begins another chat, and is kept for the next', (
    tester,
  ) async {
    final agents = FakeAgents();
    await open(tester, agents);
    await toggleChat(tester);
    await ask(tester, 'One');
    await tester.pumpAndSettle();
    await chooseAgent(tester, 'opencode');
    await tester.pumpAndSettle();
    expect(agents.launched.first.closed, isFalse, reason: 'it goes on');
    expect(agents.launched.last.kind, AgentKind.openCode);
    expect(inChat(find.text('One')), findsNothing);
    expect(preferences['chat.agent'], 'openCode');
    // New begins again with the same agent.
    await ask(tester, 'Two');
    await tester.pumpAndSettle();
    await tester.tap(inChat(find.text('New')));
    await tester.pumpAndSettle();
    expect(agents.launched, hasLength(3));
    expect(agents.launched.last.kind, AgentKind.openCode);
    expect(inChat(find.text('Two')), findsNothing);
  });

  testWidgets('chats are kept, and one chosen again is taken up by its agent', (
    tester,
  ) async {
    final agents = FakeAgents();
    await open(tester, agents);
    await toggleChat(tester);
    await ask(tester, 'Summarise the waves');
    await tester.pumpAndSettle();
    final first = agents.launched.single.conversationId;
    await chooseAgent(tester, 'opencode');
    // Its agent has rested by the time it is chosen again.
    await tester.pump(ChatController.restsAfter * 1.1);
    expect(agents.launched.first.closed, isTrue);
    await tester.pumpAndSettle();
    expect(inChat(find.text('Summarise the waves')), findsNothing);
    // Kept with the notes, not in the preferences.
    expect(await store.chats.listChats(), hasLength(1));
    expect(agents.chats.first, (await store.chats.listChats()).single.id);

    await tester.tap(inChat(find.text('Chats')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Claude Code ·'), findsOneWidget);
    await tester.tap(find.text('Summarise the waves'));
    await tester.pumpAndSettle();
    expect(inChat(find.text('Summarise the waves')), findsOneWidget);
    expect(inChat(find.text('You asked: Summarise the waves')), findsOneWidget);

    await ask(tester, 'And shorter');
    await tester.pumpAndSettle();
    expect(agents.launched.last.kind, AgentKind.claudeCode);
    expect(agents.setups.last.resume, first);
    expect(inChat(find.textContaining('could not take up')), findsNothing);
  });

  testWidgets('a chat not taken up by its agent says so', (tester) async {
    final agents = FakeAgents(
      (kind) => FakeAgent(kind: kind)..cannotResume = true,
    );
    await open(tester, agents);
    await toggleChat(tester);
    await ask(tester, 'One');
    await tester.pumpAndSettle();
    await tester.tap(inChat(find.text('New')));
    await tester.pumpAndSettle();
    await tester.pump(ChatController.restsAfter * 1.1);
    await tester.tap(inChat(find.text('Chats')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('One'));
    await tester.pumpAndSettle();
    await ask(tester, 'Two');
    await tester.pumpAndSettle();
    expect(inChat(find.textContaining('could not take up')), findsOneWidget);
  });

  group('several chats', () {
    TabsState tabsOf(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
            .read(tabsProvider);
    Map<String, ChatNews> newsOf(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
            .read(chatNewsProvider);

    /// Agents that answer once they are told to, by [FakeAgent.stop].
    FakeAgents slow() => FakeAgents(
      (kind) => FakeAgent(
        kind: kind,
        turn: (agent, text, context) async {
          await agent.stopping.future;
          agent
            ..stopping = Completer<void>()
            ..tell(AgentText('${kind.name} on: $text'))
            ..tell(const AgentDone(StopReason.answered));
        },
      ),
    );

    /// While an agent is at work, what is said of it goes on: not settled.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('choosing opencode leaves Claude Code at work, in a tab that '
        'says so, and both answer', (tester) async {
      final agents = slow();
      await open(tester, agents);
      await toggleChat(tester);
      await ask(tester, 'Summarise everything');
      await settle(tester);
      final first = tabsOf(tester).chatInView!;
      expect(newsOf(tester)[first], ChatNews.atWork);

      await chooseAgent(tester, 'opencode');
      await settle(tester);
      final [claude, openCode] = agents.launched;
      expect(claude.closed, isFalse);
      expect(claude.stopped, isFalse);
      expect(openCode.kind, AgentKind.openCode);
      expect(tabsOf(tester).tabs, hasLength(3), reason: 'page and two chats');
      expect(tabsOf(tester).besideTab?.pageId, pageId);
      expect(tabsOf(tester).chatInView, isNot(first));
      expect(inChat(find.text('Summarise everything')), findsNothing);

      await ask(tester, 'Make exercises');
      await settle(tester);
      expect(newsOf(tester), hasLength(2), reason: 'both at work');
      claude.stop();
      await settle(tester);
      expect(newsOf(tester)[first], ChatNews.done, reason: 'to be looked at');
      expect(inChat(find.textContaining('claudeCode on')), findsNothing);
      openCode.stop();
      await tester.pumpAndSettle();
      expect(inChat(find.text('openCode on: Make exercises')), findsOneWidget);

      // Looked at, it is no news any more.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      container.read(chatsProvider).show(first);
      await tester.pumpAndSettle();
      expect(tabsOf(tester).tabs, hasLength(3));
      expect(tabsOf(tester).besideTab?.pageId, pageId, reason: 'in its place');
      expect(
        inChat(find.text('claudeCode on: Summarise everything')),
        findsOneWidget,
      );
      expect(newsOf(tester), isEmpty);
      expect(agents.launched, hasLength(2));
      final kept = await store.chats.listChats();
      expect(kept.map((chat) => chat.agent), <String>{
        'claudeCode',
        'openCode',
      });
    });

    testWidgets('leave asked for out of view is marked, and given to the agent '
        'that asked', (tester) async {
      const request = PermissionRequest(
        id: 'R1',
        tool: ToolCall(id: 'T1', title: 'Write', kind: ToolKind.edit),
        choices: <PermissionChoice>[
          PermissionChoice(
            id: 'allow',
            label: 'Allow',
            kind: PermissionKind.allowOnce,
          ),
        ],
      );
      final agents = FakeAgents(
        (kind) => FakeAgent(
          kind: kind,
          turn: (agent, text, context) async {
            await agent.stopping.future;
            agent.tell(const AgentAsks(request));
          },
        ),
      );
      await open(tester, agents);
      await toggleChat(tester);
      await ask(tester, 'Write it');
      await settle(tester);
      final first = tabsOf(tester).chatInView!;
      await tester.tap(inChat(find.text('New')));
      await settle(tester);
      agents.launched.first.stop();
      await settle(tester);
      expect(newsOf(tester)[first], ChatNews.asks);

      ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
          .read(chatsProvider)
          .show(first);
      await settle(tester);
      await tester.tap(inChat(find.text('Allow')));
      await settle(tester);
      expect(agents.launched.first.answers.single.$2, 'allow');
      expect(agents.launched.last.answers, isEmpty);
    });

    testWidgets('one with nothing to do gives its tab to the next, and is as '
        'it was when chosen again', (tester) async {
      final agents = FakeAgents();
      await open(tester, agents);
      await toggleChat(tester);
      await ask(tester, 'One');
      await tester.pumpAndSettle();
      await tester.tap(inChat(find.text('New')));
      await tester.pumpAndSettle();
      expect(tabsOf(tester).tabs, hasLength(2));
      await tester.tap(inChat(find.text('Chats')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('One'));
      await tester.pumpAndSettle();
      await ask(tester, 'Two');
      await tester.pumpAndSettle();
      expect(agents.launched.first.asked.map((asked) => asked.text), <String>[
        'One',
        'Two',
      ], reason: 'the agent it had, still there');
      expect(agents.launched.last.closed, isTrue, reason: 'never asked');
    });

    testWidgets('an agent rests once it has nothing to do and no tab has its '
        'chat', (tester) async {
      final agents = FakeAgents();
      await open(tester, agents);
      await toggleChat(tester);
      await ask(tester, 'One');
      await tester.pumpAndSettle();
      await tester.pump(ChatController.restsAfter * 1.1);
      expect(agents.launched.single.closed, isFalse, reason: 'in a tab');
      await toggleChat(tester);
      await tester.pump(ChatController.restsAfter * 1.1);
      expect(agents.launched.single.closed, isTrue);
    });

    testWidgets('one begun in another tab leaves the first in its own, and '
        'both are there when the '
        'app is started again', (tester) async {
      final agents = FakeAgents();
      await open(tester, agents);
      await toggleChat(tester);
      await ask(tester, 'One');
      await tester.pumpAndSettle();
      await pressChord(tester, <LogicalKeyboardKey>[
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.keyT,
      ]);
      ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
          .read(tabsProvider.notifier)
          .unsplit();
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
          .read(chatsProvider)
          .begin();
      await tester.pumpAndSettle();
      expect(inChat(find.text('One')), findsNothing);
      await ask(tester, 'Two');
      await tester.pumpAndSettle();
      final chats = <String?>[
        for (final tab in tabsOf(tester).tabs)
          if (tab.pane == SidePane.chat) tab.chatId,
      ];
      expect(chats, hasLength(2));
      expect(chats.toSet(), hasLength(2));

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeProvider.overrideWith((ref) async => store),
            preferencesProvider.overrideWith((ref) async => preferences),
            agentLauncherProvider.overrideWithValue(FakeAgents().launcher),
          ],
          child: MaterialApp(theme: AppTheme.desk(), home: const HomeShell()),
        ),
      );
      await tester.pumpAndSettle();
      expect(<String?>[
        for (final tab in tabsOf(tester).tabs)
          if (tab.pane == SidePane.chat) tab.chatId,
      ], chats);
      expect(inChat(find.text('Two')), findsOneWidget);
    });

    testWidgets('an agent started again for another effort is not at work, and '
        'a chat put in the bin leaves no mark', (tester) async {
      final agents = FakeAgents(
        (kind) => FakeAgent(
          kind: kind,
          options: const <AgentOption>[
            AgentOption(
              id: 'effort',
              name: 'Effort',
              value: 'default',
              atStart: true,
              choices: <({String value, String name})>[
                (value: 'default', name: 'Default'),
                (value: 'max', name: 'Max'),
              ],
            ),
          ],
          turn: (agent, text, context) async {
            await agent.stopping.future;
            agent.tell(const AgentDone(StopReason.answered));
          },
        ),
      );
      await open(tester, agents);
      await toggleChat(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      final first = tabsOf(tester).chatInView!;
      await ask(tester, 'One');
      await settle(tester);
      agents.launched.single.stop();
      await tester.pumpAndSettle();
      final said = <Map<String, ChatNews>>[];
      container.listen(chatNewsProvider, (_, news) => said.add(news));
      await tester.tap(inChat(find.text('Default')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Max'));
      await tester.pumpAndSettle();
      expect(agents.launched, hasLength(2));
      expect(said, isEmpty);

      await ask(tester, 'Two');
      await settle(tester);
      await tester.tap(inChat(find.text('New')));
      await settle(tester);
      agents.launched[1].stop();
      await tester.pumpAndSettle();
      expect(newsOf(tester)[first], ChatNews.done);
      await container.read(chatsProvider).forget(first);
      await tester.pumpAndSettle();
      expect(newsOf(tester), isEmpty);
    });

    testWidgets('what is typed stays with its chat, and goes along to another '
        'agent', (tester) async {
      final agents = FakeAgents();
      await open(tester, agents);
      await toggleChat(tester);
      await ask(tester, 'One');
      await tester.pumpAndSettle();
      String typed() => tester
          .widget<EditableText>(inChat(find.byType(EditableText)).first)
          .controller
          .text;
      await tester.enterText(
        inChat(find.byType(TextField)),
        'And in opencode?',
      );
      await toggleChat(tester);
      await toggleChat(tester);
      expect(typed(), 'And in opencode?');
      await chooseAgent(tester, 'opencode');
      await tester.pumpAndSettle();
      expect(typed(), 'And in opencode?');
      expect(inChat(find.text('One')), findsNothing);
    });

    testWidgets('one put in the bin is let go of, and its tab has a new one', (
      tester,
    ) async {
      final agents = slow();
      await open(tester, agents);
      await toggleChat(tester);
      await ask(tester, 'Summarise everything');
      await settle(tester);
      final first = tabsOf(tester).chatInView!;
      await ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
          .read(chatsProvider)
          .forget(first);
      await tester.pumpAndSettle();
      expect(agents.launched.first.closed, isTrue);
      expect(tabsOf(tester).chatInView, isNot(first));
      expect(inChat(find.text('Summarise everything')), findsNothing);
      expect(newsOf(tester), isEmpty);
      expect(await store.chats.listChats(), isEmpty);
    });
  });

  testWidgets('an effort taken only at the start starts the agent again, '
      'the chat taken up', (tester) async {
    const effort = AgentOption(
      id: 'effort',
      name: 'Effort',
      value: 'default',
      atStart: true,
      choices: <({String value, String name})>[
        (value: 'default', name: 'Default'),
        (value: 'max', name: 'Max'),
      ],
    );
    final agents = FakeAgents(
      (kind) => FakeAgent(kind: kind, options: const <AgentOption>[effort]),
    );
    await open(tester, agents);
    await toggleChat(tester);
    await ask(tester, 'One');
    await tester.pumpAndSettle();
    final first = agents.launched.single.conversationId;
    await tester.tap(inChat(find.text('Default')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Max'));
    await tester.pumpAndSettle();
    expect(agents.launched, hasLength(2));
    expect(agents.launched.first.closed, isTrue);
    expect(agents.launched.first.chosen, isEmpty);
    expect(agents.setups.last, (resume: first, effort: 'max'));
    expect(inChat(find.text('One')), findsOneWidget);
  });

  testWidgets('a model chosen is set, and set again in the next chat', (
    tester,
  ) async {
    final agents = FakeAgents(
      (kind) => FakeAgent(kind: kind, options: const <AgentOption>[longModels]),
    );
    await open(tester, agents);
    await toggleChat(tester);
    await tester.tap(inChat(find.textContaining('A model with a very long')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anthropic / Claude Haiku'));
    await tester.pumpAndSettle();
    expect(agents.launched.single.chosen, <(String, String)>[
      ('model', 'anthropic/claude-haiku'),
    ]);
    expect(inChat(find.text('Anthropic / Claude Haiku')), findsOneWidget);
    expect(preferences['chat.claudeCode.model'], 'anthropic/claude-haiku');

    await tester.tap(inChat(find.text('New')));
    await tester.pumpAndSettle();
    expect(agents.launched.last.chosen, <(String, String)>[
      ('model', 'anthropic/claude-haiku'),
    ]);
  });

  testWidgets('a warning of how it was started is shown', (tester) async {
    final agents = FakeAgents()
      ..warning = 'aantekening-mcp was not found, so it cannot read the notes.';
    await open(tester, agents);
    await toggleChat(tester);
    expect(
      inChat(find.textContaining('aantekening-mcp was not found')),
      findsOneWidget,
    );
  });

  testWidgets('a conversation of every kind fits a small phone, its words '
      'large', (tester) async {
    const request = PermissionRequest(
      id: 'R',
      tool: ToolCall(
        id: 'T2',
        title: 'Bash',
        kind: ToolKind.execute,
        detail: 'find / -name "*.md" -newer /tmp/a/very/long/path/to/a/file',
      ),
      choices: <PermissionChoice>[
        PermissionChoice(
          id: 'a',
          label: 'Allow',
          kind: PermissionKind.allowOnce,
        ),
        PermissionChoice(
          id: 'b',
          label: 'Always allow for this project',
          kind: PermissionKind.allowAlways,
        ),
        PermissionChoice(
          id: 'c',
          label: 'Deny',
          kind: PermissionKind.rejectOnce,
        ),
      ],
    );
    final agents = FakeAgents(
      (kind) => FakeAgent(
        kind: kind,
        options: const <AgentOption>[longModels],
        turn: (agent, text, context) async => agent
          ..tell(AgentThought('Let me look at the page first. ' * 8))
          ..tell(
            const AgentTool(
              ToolCall(
                id: 'T1',
                title: 'read notes with a long name for a tool',
                status: ToolStatus.done,
                detail: '01M4KFQNVNY2AZH8J1PP5K7YYA and a great deal more',
              ),
            ),
          )
          ..tell(
            const AgentText(
              '# A heading that is far too long to fit on one line\n\n'
              'Some `inline code that runs on and on` and a link to '
              '[a page](https://example.com/a/very/long/address).\n\n'
              '\$\$\\sum_{n=1}^{\\infty} \\frac{1}{n^2} = '
              '\\frac{\\pi^2}{6} + a + b + c + d + e + f + g + h + i\$\$\n\n'
              '| Quantity | Symbol | Unit of measurement |\n'
              '|---|---|---|\n'
              '| Wavelength | \$\\lambda\$ | metre |\n\n'
              '```\nfinal aVeryLongLineOfCode = '
              'somethingThatGoesOnAndOn(withArguments, andMore);\n```\n\n'
              '1. first\n   - nested\n2. second\n\n'
              '> A quotation that goes on for a while.\n\n---\n',
            ),
          )
          ..tell(const AgentAsks(request))
          ..tell(const AgentFailed('Something went wrong, at some length.')),
      ),
    );
    final reported = <FlutterErrorDetails>[];
    final passOn = FlutterError.onError;
    FlutterError.onError = (details) {
      reported.add(details);
      passOn?.call(details);
    };
    addTearDown(() => FlutterError.onError = passOn);
    await open(tester, agents);
    tester.view.physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await toggleChat(tester);
    await ask(tester, 'Everything, please, ' * 6);
    await tester.pump(const Duration(milliseconds: 200));
    expect(reported, isEmpty, reason: reported.join('\n'));
    expect(tester.takeException(), isNull);
    expect(inChat(find.text('Always allow for this project')), findsOneWidget);
  });

  group('a pane in the split', () {
    TabsState tabsOf(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
            .read(tabsProvider);

    testWidgets('opens beside the page, a tab of its own with the keys', (
      tester,
    ) async {
      await open(tester, FakeAgents());
      final page = tester.getRect(find.byType(PageEditor));
      await toggleChat(tester);

      final tabs = tabsOf(tester);
      expect(tabs.tabs, hasLength(2));
      expect(tabs.current.pane, SidePane.chat, reason: 'it has the keys');
      expect(tabs.besideTab?.pageId, pageId, reason: 'the page beside it');
      expect(tabs.notes.pageId, pageId, reason: 'which the notes are in');
      final chat = tester.getRect(find.byType(ChatPane));
      final shown = tester.getRect(find.byType(PageEditor));
      expect(shown.right, lessThan(chat.left), reason: 'side by side');
      expect(shown.width, lessThan(page.width), reason: 'sharing the window');
      expect(find.byType(FloatingPane), findsNothing, reason: 'over nothing');
      expect(
        find.descendant(
          of: find.byType(StatusLine),
          matching: find.text('Chat'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Esc goes back to the page, the chat staying; Ctrl+J again '
        'takes it to the chat, and from it closes it', (tester) async {
      await open(tester, FakeAgents());
      await toggleChat(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ChatPane), findsOneWidget);
      expect(tabsOf(tester).current.pageId, pageId);

      await toggleChat(tester);
      expect(tabsOf(tester).current.pane, SidePane.chat);
      await toggleChat(tester);
      expect(find.byType(ChatPane), findsNothing);
      final tabs = tabsOf(tester);
      expect(tabs.tabs, hasLength(1));
      expect(tabs.beside, isNull, reason: 'the page has the window');
      expect(tabs.current.pageId, pageId);
    });

    testWidgets('a page opened from it opens beside it', (tester) async {
      await open(tester, FakeAgents());
      final other = await store.pages.createPage(
        sectionId: tabsOfSection(tester),
        title: 'Lopende golven',
      );
      await toggleChat(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      await container.read(libraryActionsProvider).openPageId(other.id);
      await tester.pumpAndSettle();

      final tabs = tabsOf(tester);
      expect(tabs.tabs, hasLength(2), reason: 'none opened for it');
      expect(tabs.current.pageId, other.id, reason: 'the page takes the keys');
      expect(
        tabs.besideTab?.pane,
        SidePane.chat,
        reason: 'the chat still beside',
      );
    });

    testWidgets('the picker’s key opens the chats kept, there', (tester) async {
      await open(tester, FakeAgents());
      await toggleChat(tester);
      await pressChord(tester, <LogicalKeyboardKey>[
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.shiftLeft,
        LogicalKeyboardKey.keyE,
      ]);
      expect(find.byType(ChatList), findsOneWidget);
      expect(find.byType(Picker), findsNothing);
    });

    testWidgets('alone, a page opened from it opens in a tab beside it, and '
        'it is kept with the tabs', (tester) async {
      await open(tester, FakeAgents());
      await toggleChat(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      container.read(tabsProvider.notifier).close(0);
      await tester.pumpAndSettle();
      expect(tabsOf(tester).tabs.single.pane, SidePane.chat);
      expect(find.byType(PageEditor), findsNothing, reason: 'the chat alone');
      expect(preferences['tabs'], <Object?>[
        <String, Object?>{'pane': 'chat', 'chat': tabsOf(tester).chatInView},
      ]);

      await container.read(libraryActionsProvider).openPageId(pageId);
      await tester.pumpAndSettle();
      final tabs = tabsOf(tester);
      expect(tabs.tabs.map((tab) => tab.pane), <SidePane?>[
        null,
        SidePane.chat,
      ]);
      expect(tabs.current.pageId, pageId);
      expect(tabs.besideTab?.pane, SidePane.chat);
    });
  });

  group('a tab of its own', () {
    TabsState tabsOf(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
            .read(tabsProvider);
    TabsController controllerOf(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
            .read(tabsProvider.notifier);
    EditableText field(WidgetTester tester) =>
        tester.widget<EditableText>(inChat(find.byType(EditableText)).first);
    Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    testWidgets('Space C gives it the window and, from there, puts it back '
        'beside the page', (tester) async {
      await open(tester, FakeAgents());
      await press(tester, LogicalKeyboardKey.space);
      await typeKeys(tester, 'C');
      await tester.pumpAndSettle();
      expect(tabsOf(tester).current.pane, SidePane.chat);
      expect(tabsOf(tester).beside, isNull);
      expect(tabsOf(tester).tabs, hasLength(2), reason: 'the page stays a tab');
      expect(find.byType(PageEditor), findsNothing);
      expect(field(tester).focusNode.hasFocus, isTrue, reason: 'to type in');

      await tester.tap(find.text('Beside the page'));
      await tester.pumpAndSettle();
      expect(tabsOf(tester).current.pane, SidePane.chat);
      expect(tabsOf(tester).besideTab?.pageId, pageId);
      await tester.tap(find.text('Own tab'));
      await tester.pumpAndSettle();
      expect(tabsOf(tester).beside, isNull);
      expect(tabsOf(tester).tabs, hasLength(2));
    });

    testWidgets('its key goes back to the page from there, and it stays open; '
        'from the page it comes beside it', (tester) async {
      await open(tester, FakeAgents());
      controllerOf(tester).turnPane(SidePane.chat);
      await tester.pumpAndSettle();
      final chat = tabsOf(tester).chatInView;
      expect(
        preferences['tabs'],
        anyElement(
          equals(<String, Object?>{
            'pane': 'chat',
            'apart': true,
            'chat': chat,
          }),
        ),
      );
      await toggleChat(tester);
      expect(tabsOf(tester).current.pageId, pageId);
      expect(tabsOf(tester).beside, isNull, reason: 'the page is whole');
      expect(tabsOf(tester).tabs, hasLength(2), reason: 'the chat still open');

      await toggleChat(tester);
      expect(tabsOf(tester).chatInView, chat);
      expect(tabsOf(tester).current.pane, SidePane.chat);
      expect(tabsOf(tester).besideTab?.pageId, pageId);
      expect(tabsOf(tester).tabs, hasLength(2));
    });

    testWidgets('in an empty tab too it opens beside, and Space C takes the '
        'tab', (tester) async {
      await open(tester, FakeAgents());
      controllerOf(tester).open();
      await tester.pumpAndSettle();
      expect(tabsOf(tester).tabs, hasLength(2));
      await press(tester, LogicalKeyboardKey.space);
      await typeKeys(tester, 'c');
      await tester.pumpAndSettle();
      expect(tabsOf(tester).tabs, hasLength(3));
      expect(tabsOf(tester).current.pane, SidePane.chat);
      expect(tabsOf(tester).besideTab, isNotNull);
      expect(tabsOf(tester).besideTab!.pane, isNull);

      await toggleChat(tester);
      expect(tabsOf(tester).tabs, hasLength(2));
      await press(tester, LogicalKeyboardKey.space);
      await typeKeys(tester, 'C');
      await tester.pumpAndSettle();
      expect(tabsOf(tester).tabs, hasLength(2), reason: 'in its place');
      expect(tabsOf(tester).current.pane, SidePane.chat);
      expect(tabsOf(tester).beside, isNull);
    });

    testWidgets('a new one opens beside the page, also with one in a tab to '
        'itself', (tester) async {
      final agents = FakeAgents();
      await open(tester, agents);
      controllerOf(tester).turnPane(SidePane.chat);
      await tester.pumpAndSettle();
      await ask(tester, 'One');
      await tester.pumpAndSettle();
      await toggleChat(tester);
      await press(tester, LogicalKeyboardKey.space);
      await typeKeys(tester, 'nc');
      await tester.pumpAndSettle();
      expect(tabsOf(tester).besideTab?.pageId, pageId);
      expect(inChat(find.text('One')), findsNothing);
      expect(tabsOf(tester).tabs, hasLength(3));
    });

    for (final alone in <bool>[false, true]) {
      testWidgets('Space opens the menu while nothing is typed, '
          '${alone ? 'alone' : 'beside the page'}, and is typed after a word', (
        tester,
      ) async {
        await open(tester, FakeAgents());
        await toggleChat(tester);
        if (alone) controllerOf(tester).turnPane(SidePane.chat);
        await tester.pumpAndSettle();
        expect(field(tester).focusNode.hasFocus, isTrue);
        await key(tester, LogicalKeyboardKey.space);
        expect(find.byType(LayerPane), findsWidgets);
        await key(tester, LogicalKeyboardKey.escape);
        expect(find.byType(LayerPane), findsNothing);
        expect(field(tester).focusNode.hasFocus, isTrue, reason: 'to type in');

        await tester.enterText(inChat(find.byType(TextField)), 'What');
        await key(tester, LogicalKeyboardKey.space);
        expect(find.byType(LayerPane), findsNothing);
      });
    }

    testWidgets('Space opens the menu after a click on what was said', (
      tester,
    ) async {
      await open(tester, FakeAgents());
      await toggleChat(tester);
      await ask(tester, 'What is a wave?');
      await tester.pumpAndSettle();
      await tester.tap(inChat(find.text('What is a wave?')));
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.space);
      expect(find.byType(LayerPane), findsWidgets);
    });

    testWidgets('gone on with in its agent’s own app it has no field, and '
        'the keys all the same', (tester) async {
      await open(tester, FakeAgents());
      await toggleChat(tester);
      await ask(tester, 'One');
      await tester.pumpAndSettle();
      final chat = tabsOf(tester).chatInView!;
      await toggleChat(tester);
      await preferences.set('chat.away', <Object?>[chat]);
      ProviderScope.containerOf(tester.element(find.byType(HomeShell)))
          .invalidate(chatProvider(chat));
      await toggleChat(tester);
      await tester.pumpAndSettle();
      expect(inChat(find.text('Take back')), findsOneWidget);
      await key(tester, LogicalKeyboardKey.space);
      expect(find.byType(LayerPane), findsWidgets);
    });

    testWidgets('closed there, it opens beside the page again', (tester) async {
      await open(tester, FakeAgents());
      controllerOf(tester).turnPane(SidePane.chat);
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.escape);
      await typeKeys(tester, 'q');
      await tester.pumpAndSettle();
      expect(tabsOf(tester).tabs, hasLength(1));
      await toggleChat(tester);
      expect(tabsOf(tester).besideTab?.pageId, pageId);
    });

    testWidgets('Esc leaves the field, and then it has the window’s keys', (
      tester,
    ) async {
      await open(tester, FakeAgents());
      controllerOf(tester).turnPane(SidePane.chat);
      await tester.pumpAndSettle();
      await typeKeys(tester, 'q');
      expect(find.byType(ChatPane), findsOneWidget, reason: 'it is typed');

      await key(tester, LogicalKeyboardKey.escape);
      expect(field(tester).focusNode.hasFocus, isFalse);
      await key(tester, LogicalKeyboardKey.space);
      await typeKeys(tester, 'p');
      await tester.pumpAndSettle();
      expect(find.byType(Picker), findsOneWidget, reason: 'the pages');
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.byType(Picker), findsNothing);
      expect(tabsOf(tester).current.pane, SidePane.chat);

      await typeKeys(tester, 'i');
      await tester.pumpAndSettle();
      expect(field(tester).focusNode.hasFocus, isTrue);
    });

    testWidgets('no key is a command after a click on what was said', (
      tester,
    ) async {
      await open(tester, FakeAgents());
      controllerOf(tester).turnPane(SidePane.chat);
      await tester.pumpAndSettle();
      await ask(tester, 'What is a wave?');
      await tester.pumpAndSettle();
      await tester.tap(inChat(find.text('What is a wave?')));
      await tester.pumpAndSettle();
      await typeKeys(tester, 'q');
      await tester.pumpAndSettle();
      expect(find.byType(ChatPane), findsOneWidget);
    });
  });

  group('an answer read', () {
    String? tagOf(md.Node node) => node is md.Element ? node.tag : null;

    test(r'formulas in $…$, \(…\), and on lines of their own', () {
      final nodes = ChatMarkdown.read(
        'A wave \$y = A \\sin x\$ and \\(k\\).\n\n'
        '\$\$\n\\int_0^1 x\\,dx\n\$\$\n\n'
        '\\[ E = mc^2 \\]',
      );
      expect(nodes.map(tagOf), <String?>['p', 'displaymath', 'displaymath']);
      final inline = (nodes.first as md.Element).children!;
      expect(
        <String>[
          for (final node in inline)
            if (node is md.Element && node.tag == 'math') node.textContent,
        ],
        <String>[r'y = A \sin x', 'k'],
      );
      expect(nodes[1].textContent, r'\int_0^1 x\,dx');
      expect(nodes[2].textContent, 'E = mc^2');
    });

    test('prices are not formulas', () {
      final nodes = ChatMarkdown.read(r'It costs $5 and then $10.');
      expect(nodes.single.textContent, r'It costs $5 and then $10.');
      final children = (nodes.single as md.Element).children!;
      expect(children.whereType<md.Element>(), isEmpty);
    });

    test('LaTeX in a formula is not read as Markdown', () {
      final nodes = ChatMarkdown.read(r'Take $a_1 * b_2 * c$ here.');
      final math = (nodes.single as md.Element).children!
          .whereType<md.Element>()
          .single;
      expect(math.tag, 'math');
      expect(math.textContent, 'a_1 * b_2 * c');
    });
  });

  test('an agent is told where it is, in what each reads', () async {
    final folder = p.join(assets.path, 'chat');
    await writeAgentInstructions(folder);
    for (final name in <String>['AGENTS.md', 'CLAUDE.md']) {
      final text = File(p.join(folder, name)).readAsStringSync();
      expect(text, agentInstructions);
      expect(text, contains('create_page'));
    }
  });
}
