/// A chat: a conversation with an agent on this computer — Claude Code
/// or opencode — which reads the notes through `aantekening-mcp` and
/// writes into them as pages and files, kept with the notes (ADR 60).
/// Each has an agent of its own, at work whether it is in view or not (ADR 77).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../desktop_window.dart';
import '../files/notes_location.dart';
import '../preferences.dart';
import '../providers.dart';
import '../shell/tabs.dart';
import 'chat_news.dart';
import 'handover.dart';
import 'kept_chats.dart';

/// How far the agent is with what it was asked.
enum ChatPhase {
  /// Waiting to be asked.
  idle,

  /// Being started.
  starting,

  /// Answering.
  working,
}

/// The chat as it is shown: which agent it is with, what was said, and
/// what can be chosen about the agent.
@immutable
class ChatState {
  const ChatState({
    required this.agent,
    required this.id,
    this.title,
    this.transcript = const Transcript(),
    this.phase = ChatPhase.idle,
    this.options = const <AgentOption>[],
    this.notes = ChatNotes.none,
    this.away = false,
    this.reading = false,
  });

  final AgentKind agent;

  /// Which chat this is, among those kept with the notes.
  final String id;

  /// What it is called, once it is kept; until then, what was first asked.
  final String? title;
  final Transcript transcript;
  final ChatPhase phase;

  /// Its model and the like, once it has started.
  final List<AgentOption> options;

  /// What it did with the notes.
  final ChatNotes notes;

  /// Whether it goes on in the agent's own app, not here, until taken back.
  final bool away;

  /// Whether what was said in it, if anything, is still being read.
  final bool reading;

  bool get busy => phase != ChatPhase.idle;

  /// Whether anything has been asked in it.
  bool get asked => transcript.items.any((item) => item is ChatPrompt);

  /// Whether the agent is at work on what it was asked, or about to be.
  bool get atWork =>
      phase == ChatPhase.working ||
      phase == ChatPhase.starting && transcript.items.lastOrNull is ChatPrompt;

  /// Whether the agent waits for leave to do something.
  bool get waits =>
      busy && transcript.items.any((item) => item is ChatQuestion && item.open);

  /// What it is called: its title or, until it has one, what was first asked;
  /// null before that.
  String? get name => title ?? (asked ? _titleOf(transcript) : null);

  static String _titleOf(Transcript transcript) {
    for (final item in transcript.items) {
      if (item is ChatPrompt) {
        final line = item.text.trim().split('\n').first;
        return line.length <= 60 ? line : '${line.substring(0, 59)}…';
      }
    }
    return 'A chat';
  }

  ChatState copyWith({
    String? title,
    Transcript? transcript,
    ChatPhase? phase,
    List<AgentOption>? options,
    ChatNotes? notes,
    bool? away,
    bool? reading,
  }) => ChatState(
    agent: agent,
    id: id,
    title: title ?? this.title,
    transcript: transcript ?? this.transcript,
    phase: phase ?? this.phase,
    options: options ?? this.options,
    notes: notes ?? this.notes,
    away: away ?? this.away,
    reading: reading ?? this.reading,
  );
}

/// An agent started for the chat, not yet asked anything; and what the
/// person should know of how — that it cannot read the notes, say.
typedef LaunchedAgent = ({AgentSession session, String? warning});

/// Starts [kind] for the chat [chat]: taking up the conversation
/// [resume], if given and it can, thinking as hard as [effort] says, if it
/// is set so.
typedef AgentLauncher = Future<LaunchedAgent> Function(
  AgentKind kind, {
  String? resume,
  String? effort,
  String? chat,
});

/// The agent chosen last, whom a new chat is with.
AgentKind agentChosen(Preferences? preferences) =>
    AgentKind.values.asNameMap()[preferences?[agentKey]] ??
    AgentKind.claudeCode;

/// The preference it is kept under.
const String agentKey = 'chat.agent';

/// How agents are started: as programs on this computer, given the notes.
final agentLauncherProvider = Provider<AgentLauncher>(
  (ref) =>
      (kind, {resume, effort, chat}) =>
          _launch(ref, kind, resume: resume, effort: effort, chat: chat),
);

Future<LaunchedAgent> _launch(
  Ref ref,
  AgentKind kind, {
  String? resume,
  String? effort,
  String? chat,
}) async {
  final folder = await agentFolder(ref);
  final server = notesServer();
  final session = await kind.launch(
    AgentSetup(
      workingDirectory: folder,
      resume: resume,
      effort: effort,
      mcpServers: <McpServerLaunch>[
        if (server != null)
          McpServerLaunch(
            name: 'aantekening',
            command: server,
            arguments: await notesServerArguments(ref, chat: chat),
          ),
      ],
    ),
  );
  return (
    session: session,
    warning: server == null
        ? 'aantekening-mcp was not found beside the app or on the path, so '
              '${kind.label} cannot read the notes.'
        : null,
  );
}

/// The folder agents work in, with what they are told of where they are.
Future<String> agentFolder(Ref ref) async {
  final support = await ref.read(supportFolderProvider.future);
  final folder = p.join(support, 'chat');
  await writeAgentInstructions(folder);
  return folder;
}

/// What `aantekening-mcp` is started with: the notes open, and the chat
/// [chat] the agent is in, if it is in one, with where to tell what it
/// does there.
Future<List<String>> notesServerArguments(Ref ref, {String? chat}) async {
  final notes = await ref.read(notesFolderProvider.future);
  return <String>[
    '--notes',
    notes,
    if (chat != null) ...<String>[
      '--chat',
      chat,
      '--touched',
      (await touchedLog(ref, chat)).path,
    ],
  ];
}

/// Where `aantekening-mcp` is: beside the app, as a release has it, or on
/// the path.
String? notesServer() {
  final beside = p.join(
    p.dirname(Platform.resolvedExecutable),
    'mcp',
    'bin',
    Platform.isWindows ? 'aantekening_mcp.exe' : 'aantekening_mcp',
  );
  if (FileSystemEntity.isFileSync(beside)) return beside;
  return findProgram('aantekening-mcp');
}

/// What an agent is told of where it is, in the files each reads from the
/// folder it works in: `AGENTS.md` for opencode and most others,
/// `CLAUDE.md` for Claude Code.
const String agentInstructions = '''
# aantekening

You are talking with the person in a chat inside aantekening, their notes
app. Your answers are shown in a narrow pane beside their notes.

- Their notes are reached through the `aantekening` tools: list_notebooks,
  search_notes, read_notes, create_page and the others. Read the notes
  rather than guess what is in them.
- A message may begin with a line in square brackets saying which page is
  open in the app: that is the page "this page" means. The person does not
  see that line.
- Write in Markdown. Put formulas in LaTeX: `\$...\$` within a sentence,
  `\$\$...\$\$` on lines of their own.
- When asked to write something into the notes — a summary, exercises, a
  list — make it a page with create_page, not a file in this folder.
- What is to be opened rather than written in — a Lernskript or overview
  as a page of HTML, a summary as a PDF — goes into the notes with
  add_file, into the section it belongs to, never only into this folder.
- This folder is the app's own scratch folder, not where the notes are.
''';

/// Writes [agentInstructions] into [folder], made if it is not there,
/// unless they are there already.
Future<void> writeAgentInstructions(String folder) async {
  await Directory(folder).create(recursive: true);
  for (final name in const <String>['AGENTS.md', 'CLAUDE.md']) {
    final file = File(p.join(folder, name));
    if (await file.exists() && await file.readAsString() == agentInstructions) {
      continue;
    }
    await file.writeAsString(agentInstructions);
  }
}

/// The chat [id]: started when it is first opened, asked what is typed, and
/// what the agent tells kept as it tells it, whether it is in view or not.
class ChatController extends Notifier<ChatState> {
  ChatController(this.id);

  /// Which chat it is, among those kept with the notes.
  final String id;

  /// The chats that go on in their agent's own app, until taken back.
  static const String _awayKey = 'chat.away';

  /// How long an agent with nothing to do is kept for a chat no tab has any
  /// more: it is a program that takes its share of the computer, and takes the
  /// chat up again when it is next asked.
  static const Duration restsAfter = Duration(minutes: 10);

  /// What is typed and not asked yet, while the chat is out of view.
  String draft = '';

  /// What the agent knows the chat by, to take it up again.
  String? _conversation;

  /// When the chat was begun.
  int? _createdAt;

  /// The chat kept last, so that one is kept after another, in order.
  Future<void> _saving = Future<void>.value();

  /// Done once the chat has been read, if it was kept.
  late Future<void> _reading;

  /// Whether the agent is to be started again once its turn is over: an
  /// option it takes only as it starts was chosen.
  bool _restartWhenDone = false;

  /// Whether it is on its way to the bin, and nothing more is kept of it.
  bool _forgotten = false;

  /// Whether the agent came to an end of something out of view.
  bool _unseen = false;

  AgentSession? _session;
  StreamSubscription<AgentEvent>? _listening;
  Timer? _resting;

  /// Counts the agents started, so that one started and since let go of is not
  /// taken up.
  int _generation = 0;

  @override
  ChatState build() {
    ref.onDispose(_drop);
    _reading = Future<void>.microtask(_read);
    return ChatState(
      agent: agentChosen(ref.read(preferencesProvider).value),
      id: id,
      reading: true,
    );
  }

  @override
  set state(ChatState now) {
    super.state = now;
    ref
        .read(chatNewsProvider.notifier)
        .tell(
          id,
          now.waits
              ? ChatNews.asks
              : now.atWork
              ? ChatNews.atWork
              : _unseen
              ? ChatNews.done
              : null,
        );
  }

  /// Is looked at: what it came to is no news any more.
  void seen() {
    if (!_unseen) return;
    _unseen = false;
    state = state.copyWith();
  }

  /// Reads the chat, if it is one kept.
  Future<void> _read() async {
    try {
      final moved = await chatsMovedIn(ref);
      final store = await ref.read(storeProvider.future);
      if (!ref.mounted) return;
      if (moved[id] case final now?) {
        ref.read(tabsProvider.notifier).replaceChat(id, now);
        return;
      }
      final kept = store.chats.chatFile(id);
      if (kept != null && kept.chat.isDeleted) {
        // Put in the bin elsewhere: it is not written over.
        ref.read(tabsProvider.notifier).replaceChat(id, Ulid.generate());
        return;
      }
      state = kept == null ? state.copyWith(reading: false) : _opened(kept);
    } on Object {
      if (ref.mounted) state = state.copyWith(reading: false);
    }
  }

  /// The chat [kept], as it was left.
  ChatState _opened(ChatFile kept) {
    final chat = kept.chat;
    _conversation = chat.conversation;
    _createdAt = chat.createdAt;
    final away = ref.read(preferencesProvider).value?[_awayKey];
    return ChatState(
      agent: AgentKind.values.asNameMap()[chat.agent] ?? AgentKind.claudeCode,
      id: chat.id,
      title: chat.title,
      transcript: TranscriptJson.decode(kept.transcript),
      notes: chat.notes,
      away: away is List<Object?> && away.contains(chat.id),
    );
  }

  /// Keeps the chat as it is now with the notes, the latest, to be taken
  /// up again: when the app is started again, or it is chosen from the
  /// list. What the agent did with the notes, as `aantekening-mcp` told
  /// it, is kept with it.
  void _save() {
    if (state.transcript.isEmpty || _forgotten) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final shown = state;
    final conversation = _conversation;
    final createdAt = _createdAt ??= now;
    _saving = _saving.then((_) async {
      try {
        final store = await ref.read(storeProvider.future);
        final notes = shown.notes.merged(await _touched(shown.id));
        await store.chats.saveChat(
          ChatRef(
            id: shown.id,
            agent: shown.agent.name,
            title: shown.title ?? ChatState._titleOf(shown.transcript),
            createdAt: createdAt,
            updatedAt: now,
            conversation: conversation,
            computer: thisComputer,
            notes: notes,
          ),
          TranscriptJson.encode(shown.transcript),
        );
        if (!ref.mounted) return;
        state = state.copyWith(notes: notes);
        ref.read(chatsRevisionProvider.notifier).bump();
      } on Object catch (error) {
        debugPrint('The chat could not be kept: $error');
      }
    });
  }

  /// What `aantekening-mcp` told of what the agent did in chat [id]: read
  /// as it is now, there being nothing to wait for — the folder it tells
  /// in is known once an agent has been started, and there is nothing to
  /// read before.
  Future<ChatNotes> _touched(String id) async {
    final support = ref.read(supportFolderProvider).value;
    if (support == null) return ChatNotes.none;
    final log = File(touchedLogIn(support, id));
    if (!log.existsSync()) return ChatNotes.none;
    var notes = ChatNotes.none;
    for (final line in log.readAsLinesSync()) {
      try {
        if (jsonDecode(line) case {
          'how': final String how,
          'id': final String id,
        }) {
          notes = notes.adding(how, id);
        }
      } on FormatException {
        // Cut short as it was written; the rest is read.
      }
    }
    return notes;
  }

  /// Starts the agent, if it has not been, so it is ready when asked —
  /// unless trying to has already been told to have gone wrong.
  Future<void> prepare() async {
    await _reading;
    if (!ref.mounted ||
        _session != null ||
        state.busy ||
        state.away ||
        !state.transcript.isEmpty) {
      return;
    }
    await _ready();
  }

  /// When the turn going on was asked, and what the agent had done with
  /// the notes by then, to tell what it does in the turn.
  int? _askedAt;
  ChatNotes _before = ChatNotes.none;

  /// Asks the agent [text], about [pages] — by default the page open.
  Future<void> send(String text, {List<String>? pages}) async {
    final asked = text.trim();
    await _reading;
    if (!ref.mounted || asked.isEmpty || state.busy || state.away) return;
    final given = pages ?? <String>[?ref.read(tabsProvider).notes.pageId];
    final now = DateTime.now().millisecondsSinceEpoch;
    var notes = state.notes;
    for (final id in given) {
      notes = notes.adding('given', id);
    }
    _askedAt = now;
    _before = await _touched(id);
    state = state.copyWith(
      transcript: state.transcript.asked(asked, at: now),
      notes: notes,
    );
    _save();
    final session = await _ready();
    if (session == null) return;
    state = state.copyWith(phase: ChatPhase.working);
    await session.ask(asked, context: await _context(given));
  }

  /// Ends the turn going on, [reason] why: how long it took, and what the
  /// agent read, made and changed in it, as `aantekening-mcp` told.
  Future<void> _finish(StopReason reason) async {
    final askedAt = _askedAt;
    if (askedAt == null) return;
    _askedAt = null;
    final after = await _touched(id);
    if (!ref.mounted) return;
    List<String> since(List<String> now, List<String> before) => <String>[
      for (final each in now)
        if (!before.contains(each)) each,
    ];
    state = state.copyWith(
      transcript: state.transcript.finished(
        ChatDone(
          took: DateTime.now().millisecondsSinceEpoch - askedAt,
          reason: reason,
          read: since(after.read, _before.read),
          made: since(after.made, _before.made),
          changed: since(after.edited, _before.edited),
        ),
      ),
    );
    _save();
  }

  /// The agent, started if it is not running.
  Future<AgentSession?> _ready() async {
    final running = _session;
    if (running != null && !running.ended) return running;
    if (running != null) _drop();
    final generation = ++_generation;
    state = state.copyWith(phase: ChatPhase.starting);
    AgentSession? session;
    // A chat shown is taken up where the agent left it, if it can be.
    final resume = state.transcript.isEmpty ? null : _conversation;
    try {
      final launched = await _launch(resume);
      session = launched.session;
      if (generation != _generation) {
        unawaited(session.close());
        return null;
      }
      _session = session;
      final started = session;
      _listening = session.events.listen((event) => _told(started, event));
      if (launched.warning case final warning?) {
        state = state.copyWith(
          transcript: state.transcript.withProblem(warning),
        );
      }
      try {
        await session.start();
      } on AgentUnavailable {
        // It may not take up what it was asked to: begun anew.
        if (resume == null || generation != _generation) rethrow;
        unawaited(_listening?.cancel());
        unawaited(session.close());
        _session = null;
        final again = await _launch(null);
        session = again.session;
        if (generation != _generation) {
          unawaited(session.close());
          return null;
        }
        _session = session;
        final restarted = session;
        _listening = session.events.listen((event) => _told(restarted, event));
        await session.start();
      }
      if (generation != _generation) return null;
      if (resume != null && !session.resumed) {
        state = state.copyWith(
          transcript: state.transcript.withProblem(
            '${state.agent.label} could not take up this chat where it '
            'was left, so it begins anew: it does not remember what is '
            'above.',
          ),
        );
      }
      _conversation = session.conversationId ?? _conversation;
      await _chooseSaved(session);
      if (generation != _generation) return null;
      state = state.copyWith(phase: ChatPhase.idle);
      _restLater();
      return session;
    } on AgentUnavailable catch (error) {
      if (generation != _generation) return null;
      _drop();
      state = state.copyWith(
        phase: ChatPhase.idle,
        transcript: state.transcript.withProblem(error.message),
      );
      return null;
    }
  }

  Future<LaunchedAgent> _launch(String? resume) => ref.read(
    agentLauncherProvider,
  )(state.agent, resume: resume, effort: _savedEffort(), chat: id);

  /// The effort chosen last for the agent, for one that takes it only as
  /// it starts; null for its own.
  String? _savedEffort() {
    final saved = ref.read(preferencesProvider).value?[_optionKey('effort')];
    return saved is String && saved != ClaudeCodeSession.defaultEffort
        ? saved
        : null;
  }

  void _told(AgentSession session, AgentEvent event) {
    if (!identical(session, _session)) return;
    switch (event) {
      // Why it could not start is told by start itself.
      case AgentFailed() when state.phase == ChatPhase.starting:
        return;
      case AgentOptions(:final options):
        state = state.copyWith(options: options);
        return;
      case AgentDone(:final reason):
        _conversation = session.conversationId ?? _conversation;
        _unseen = !ref.read(tabsProvider).showsChat(id);
        _restLater();
        state = state.copyWith(
          phase: ChatPhase.idle,
          transcript: state.transcript.told(event),
        );
        _save();
        DesktopWindow.wantAttention();
        unawaited(_finish(reason));
        if (_restartWhenDone) unawaited(_restart());
        return;
      default:
        if (event is AgentFailed) {
          _unseen = !ref.read(tabsProvider).showsChat(id);
        }
        state = state.copyWith(transcript: state.transcript.told(event));
        // Nothing more happens until the person has seen it.
        if (event is AgentAsks || event is AgentFailed) {
          DesktopWindow.wantAttention();
        }
    }
  }

  /// Sets each option to what was chosen for it last, where that is still
  /// to be chosen.
  Future<void> _chooseSaved(AgentSession session) async {
    final preferences = ref.read(preferencesProvider).value;
    for (final option in state.options) {
      if (option.atStart) continue;
      final saved = preferences?[_optionKey(option.id)];
      if (saved is! String || saved == option.value) continue;
      if (!option.choices.any((choice) => choice.value == saved)) continue;
      try {
        await session.choose(option.id, saved);
      } on Object {
        // It keeps what it had.
      }
    }
  }

  String _optionKey(String option) => 'chat.${state.agent.name}.$option';

  /// What the agent is told with each question: the pages it is about —
  /// the page open, first, and those added to the question.
  Future<String> _context(List<String> pages) async {
    final open = ref.read(tabsProvider).notes.pageId;
    final told = <String>[];
    for (final id in pages) {
      final page = await ref.read(pageProvider(id).future);
      if (page == null) continue;
      final title = page.title.trim().isEmpty ? 'Untitled' : page.title.trim();
      told.add(
        '${id == open ? 'the page open is' : 'also given is'} “$title”, '
        'page id $id, in section ${page.sectionId}',
      );
    }
    if (told.isEmpty) {
      return open == null
          ? '[aantekening: no page is open.]'
          : '[aantekening: the person asks without the page open.]';
    }
    return '[aantekening: ${told.join('; ')}.]';
  }

  /// Stops what the agent is doing.
  void stop() => _session?.stop();

  /// Answers [request] with [choice].
  void answer(PermissionRequest request, PermissionChoice choice) {
    _session?.answer(request, choice.id);
    state = state.copyWith(
      transcript: state.transcript.answered(request, choice),
    );
    _save();
  }

  /// Sets [option] to [value], and keeps it for the next chat.
  Future<void> choose(AgentOption option, String value) async {
    ref.savePreference(_optionKey(option.id), value);
    state = state.copyWith(
      options: <AgentOption>[
        for (final each in state.options)
          each.id == option.id ? each.withValue(value) : each,
      ],
    );
    if (option.atStart) {
      // Taken only as it starts: started again, the chat taken up, once
      // what it is doing is done.
      if (state.phase == ChatPhase.working) {
        _restartWhenDone = true;
      } else {
        await _restart();
      }
      return;
    }
    try {
      await _session?.choose(option.id, value);
    } on Object catch (error) {
      state = state.copyWith(
        transcript: state.transcript.withProblem(
          '${option.name} could not be set: $error',
        ),
      );
    }
  }

  /// Starts the agent again, the chat taken up where it is.
  Future<void> _restart() async {
    _restartWhenDone = false;
    if (_session == null) return;
    final options = state.options;
    _drop();
    state = state.copyWith(options: options);
    if (state.transcript.isEmpty) {
      await prepare();
    } else {
      await _ready();
    }
  }

  /// Is with [agent], nothing having been asked yet.
  Future<void> beWith(AgentKind agent) async {
    if (agent == state.agent || state.asked) return;
    _drop();
    state = ChatState(agent: agent, id: id);
    await prepare();
  }

  /// Lets go of the agent and keeps nothing more, once what was being kept has
  /// been: the chat is on its way to the bin.
  Future<void> forget() async {
    await _reading;
    _forgotten = true;
    _unseen = false;
    _drop();
    state = state.copyWith(phase: ChatPhase.idle);
    await _saving;
  }

  /// Lets go of the agent of a chat left with nothing asked in it.
  void leave() {
    if (state.asked) return;
    _drop();
    state = ChatState(agent: state.agent, id: id);
  }

  /// Lets go of the agent once it has had nothing to do for a while and no tab
  /// has the chat.
  void _restLater() {
    _resting?.cancel();
    _resting = Timer(restsAfter, () {
      final tabs = ref.read(tabsProvider).tabs;
      if (state.busy || tabs.any((tab) => tab.chatId == id)) {
        _restLater();
      } else {
        _drop();
      }
    });
  }

  /// Renames the chat [title].
  Future<void> rename(String title) async {
    final named = title.trim();
    if (named.isEmpty) return;
    state = state.copyWith(title: named);
    _save();
  }

  /// Goes on with the chat in its agent's own app — Claude Code's,
  /// opencode's — in a terminal, given the notes as here; the app lets go
  /// of it until it is taken back ([takeBack]), so two programs never write
  /// one conversation. Says what kept it from going, if anything did.
  Future<String?> handOver() async {
    final conversation = _conversation;
    final agent = state.agent;
    if (conversation == null || state.transcript.isEmpty) {
      return 'Ask ${agent.label} something first: there is no conversation '
          'to go on with yet.';
    }
    if (state.phase == ChatPhase.working) {
      return '${agent.label} is still at work here.';
    }
    final program = findProgram(agent.program);
    if (program == null) {
      return '${agent.label} is not installed, or not where it can be found.';
    }
    _save();
    await _saving;
    _drop();
    final folder = await agentFolder(ref);
    final server = notesServer();
    final setup = AgentSetup(
      workingDirectory: folder,
      resume: conversation,
      effort: agent == AgentKind.claudeCode ? _savedEffort() : null,
      mcpServers: <McpServerLaunch>[
        if (server != null)
          McpServerLaunch(
            name: 'aantekening',
            command: server,
            arguments: await notesServerArguments(ref, chat: id),
          ),
      ],
    );
    String? settings;
    if (agent == AgentKind.openCode) {
      final file = File(p.join(folder, 'handover', '$id.json'));
      await file.parent.create(recursive: true);
      await file.writeAsString(AgentKind.opencodeSettingsFor(setup));
      settings = file.path;
    }
    final own = agent.inOwnApp(setup, opencodeSettings: settings);
    try {
      await runInTerminal(
        <String>[program, ...own.arguments],
        folder: folder,
        environment: own.environment,
        named: namedTerminal(ref),
      );
    } on ProcessException catch (error) {
      return 'No terminal could be opened: ${error.message}';
    }
    _markAway(id, away: true);
    state = state.copyWith(away: true, phase: ChatPhase.idle);
    return null;
  }

  /// Takes the chat back from the agent's own app: what was said there,
  /// as the agent keeps it, follows what was said here, and the chat goes
  /// on here.
  Future<void> takeBack() async {
    if (!state.away) return;
    final conversation = _conversation;
    final record = conversation == null
        ? null
        : await agentRecord(
            state.agent,
            conversation: conversation,
            folder: await agentFolder(ref),
          );
    if (!ref.mounted) return;
    _markAway(id, away: false);
    state = state.copyWith(
      away: false,
      transcript: record == null
          ? state.transcript.withProblem(
              'What was said in ${state.agent.label} could not be read back '
              'here; ${state.agent.label} still has it, and goes on from '
              'there when asked.',
            )
          : continued(state.transcript, record),
    );
    _save();
  }

  /// Keeps whether chat [id] is [away] in the agent's own app.
  void _markAway(String id, {required bool away}) {
    final saved = ref.read(preferencesProvider).value?[_awayKey];
    final ids = <String>{
      if (saved is List<Object?>) ...saved.whereType<String>(),
    };
    away ? ids.add(id) : ids.remove(id);
    ref.savePreference(_awayKey, ids.isEmpty ? null : ids.toList());
  }

  /// Lets go of the agent: what it tells from now on is not heard, and it
  /// is stopped in its own time — a program may take a moment to end.
  void _drop() {
    _generation++;
    _restartWhenDone = false;
    _resting?.cancel();
    final session = _session;
    _session = null;
    unawaited(_listening?.cancel());
    _listening = null;
    if (session != null) unawaited(session.close());
  }
}

/// Each chat by its id, from when it is first shown for as long as the app runs.
final chatProvider = NotifierProvider.family<ChatController, ChatState, String>(
  ChatController.new,
);
