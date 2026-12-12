/// The chat: a conversation with an agent on this computer — Claude Code
/// or opencode — which reads the notes through `aantekening-mcp` and
/// writes into them as pages, kept while the app runs.
library;

import 'dart:async';
import 'dart:io';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../files/notes_location.dart';
import '../preferences.dart';
import '../providers.dart';
import '../shell/tabs.dart';

/// Whether the chat is open beside the page.
class ChatOpen extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;

  void close() => state = false;

  void toggle() => state = !state;
}

final chatOpenProvider = NotifierProvider<ChatOpen, bool>(ChatOpen.new);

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
    this.id = '',
    this.transcript = const Transcript(),
    this.phase = ChatPhase.idle,
    this.options = const <AgentOption>[],
    this.history = const <PastChat>[],
  });

  final AgentKind agent;

  /// Which chat this is, among those kept.
  final String id;

  /// The chats kept, the latest first: this one among them once anything
  /// is said in it.
  final List<PastChat> history;
  final Transcript transcript;
  final ChatPhase phase;

  /// Its model and the like, once it has started.
  final List<AgentOption> options;

  bool get busy => phase != ChatPhase.idle;

  ChatState copyWith({
    Transcript? transcript,
    ChatPhase? phase,
    List<AgentOption>? options,
    List<PastChat>? history,
  }) => ChatState(
    agent: agent,
    id: id,
    transcript: transcript ?? this.transcript,
    phase: phase ?? this.phase,
    options: options ?? this.options,
    history: history ?? this.history,
  );
}

/// A chat kept, as the list of them shows it: with whom, what it began
/// with, and when it was last talked in.
typedef PastChat = ({String id, AgentKind agent, String title, DateTime at});

/// An agent started for the chat, not yet asked anything; and what the
/// person should know of how — that it cannot read the notes, say.
typedef LaunchedAgent = ({AgentSession session, String? warning});

/// Starts [kind] for the chat: taking up the conversation [resume], if
/// given and it can, thinking as hard as [effort] says, if it is set so.
typedef AgentLauncher = Future<LaunchedAgent> Function(
  AgentKind kind, {
  String? resume,
  String? effort,
});

/// How agents are started: as programs on this computer, given the notes.
final agentLauncherProvider = Provider<AgentLauncher>(
  (ref) =>
      (kind, {resume, effort}) =>
          _launch(ref, kind, resume: resume, effort: effort),
);

Future<LaunchedAgent> _launch(
  Ref ref,
  AgentKind kind, {
  String? resume,
  String? effort,
}) async {
  final support = await ref.read(supportFolderProvider.future);
  final notes = await ref.read(notesFolderProvider.future);
  final folder = p.join(support, 'chat');
  await writeAgentInstructions(folder);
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
            arguments: <String>['--notes', notes],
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

/// The chat: started when it is first opened, asked what is typed, and
/// what the agent tells shown as it tells it.
class ChatController extends Notifier<ChatState> {
  static const String _agentKey = 'chat.agent';

  /// The chats kept, the latest first: each with whom it is, what was
  /// said, and what the agent knows the conversation by.
  static const String _historyKey = 'chat.history';

  /// Which of them is shown.
  static const String _currentKey = 'chat.current';

  /// How many chats are kept at most.
  static const int kept = 50;

  /// What the agent knows the chat shown by, to take it up again.
  String? _conversation;

  /// Whether the agent is to be started again once its turn is over: an
  /// option it takes only as it starts was chosen.
  bool _restartWhenDone = false;

  AgentSession? _session;
  StreamSubscription<AgentEvent>? _listening;

  /// Counts the agents started, so that one started for a chat since left
  /// is let go of rather than taken up.
  int _generation = 0;

  @override
  ChatState build() {
    ref.onDispose(_drop);
    final preferences = ref.read(preferencesProvider).value;
    final current = preferences?[_currentKey];
    if (current is String && _kept(current) != null) return _opened(current);
    final saved = preferences?[_agentKey];
    return _fresh(AgentKind.values.asNameMap()[saved] ?? AgentKind.claudeCode);
  }

  /// The chats kept, as they are stored.
  List<Map<String, Object?>> get _stored => <Map<String, Object?>>[
    for (final chat
        in ref.read(preferencesProvider).value?[_historyKey]
                as List<Object?>? ??
            const <Object?>[])
      if (chat case {
        'id': String(),
        'agent': String(),
        'transcript': List<Object?>(),
      })
        chat as Map<String, Object?>,
  ];

  Map<String, Object?>? _kept(String id) {
    for (final chat in _stored) {
      if (chat['id'] == id) return chat;
    }
    return null;
  }

  /// The list of the chats kept, as it is shown.
  List<PastChat> _history() => <PastChat>[
    for (final chat in _stored)
      if (AgentKind.values.asNameMap()[chat['agent']] case final agent?)
        (
          id: chat['id']! as String,
          agent: agent,
          title: chat['title'] as String? ?? 'A chat',
          at: DateTime.fromMillisecondsSinceEpoch(chat['at'] as int? ?? 0),
        ),
  ];

  /// A new chat with [agent].
  ChatState _fresh(AgentKind agent) {
    _conversation = null;
    return ChatState(
      agent: agent,
      id: DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      history: _history(),
    );
  }

  /// The chat [id] kept, as it was left.
  ChatState _opened(String id) {
    final chat = _kept(id)!;
    _conversation = chat['conversation'] as String?;
    return ChatState(
      agent:
          AgentKind.values.asNameMap()[chat['agent']] ?? AgentKind.claudeCode,
      id: id,
      transcript: TranscriptJson.decode(chat['transcript']),
      history: _history(),
    );
  }

  /// Keeps the chat as it is now, the latest, to be taken up again: when
  /// the app is started again, or it is chosen from the list.
  void _save() {
    final others = <Map<String, Object?>>[
      for (final chat in _stored)
        if (chat['id'] != state.id) chat,
    ];
    final stored = <Map<String, Object?>>[
      if (!state.transcript.isEmpty)
        <String, Object?>{
          'id': state.id,
          'agent': state.agent.name,
          'title': _titleOf(state.transcript),
          'at': DateTime.now().millisecondsSinceEpoch,
          'conversation': ?_conversation,
          'transcript': TranscriptJson.encode(state.transcript),
        },
      ...others,
    ].take(kept).toList();
    ref
      ..savePreference(_historyKey, stored)
      ..savePreference(_currentKey, state.id);
    state = state.copyWith(history: _history());
  }

  /// What a chat is called in the list: what was first asked in it.
  static String _titleOf(Transcript transcript) {
    for (final item in transcript.items) {
      if (item is ChatPrompt) {
        final line = item.text.trim().split('\n').first;
        return line.length <= 60 ? line : '${line.substring(0, 59)}…';
      }
    }
    return 'A chat';
  }

  /// Starts the agent, if it has not been, so it is ready when asked —
  /// unless trying to has already been told to have gone wrong.
  Future<void> prepare() async {
    if (_session != null || state.busy || !state.transcript.isEmpty) return;
    await _ready();
  }

  /// Asks the agent [text].
  Future<void> send(String text) async {
    final asked = text.trim();
    if (asked.isEmpty || state.busy) return;
    state = state.copyWith(transcript: state.transcript.asked(asked));
    _save();
    final session = await _ready();
    if (session == null) return;
    state = state.copyWith(phase: ChatPhase.working);
    await session.ask(asked, context: await _context());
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
  )(state.agent, resume: resume, effort: _savedEffort());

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
      case AgentDone():
        _conversation = session.conversationId ?? _conversation;
        state = state.copyWith(
          phase: ChatPhase.idle,
          transcript: state.transcript.told(event),
        );
        _save();
        if (_restartWhenDone) unawaited(_restart());
        return;
      default:
        state = state.copyWith(transcript: state.transcript.told(event));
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

  /// What the agent is told with each question: the page open.
  Future<String> _context() async {
    final pageId = ref.read(tabsProvider).current.pageId;
    if (pageId == null) return '[aantekening: no page is open.]';
    final page = await ref.read(pageProvider(pageId).future);
    if (page == null) return '[aantekening: no page is open.]';
    final title = page.title.trim().isEmpty ? 'Untitled' : page.title.trim();
    return '[aantekening: the page open is “$title”, page id $pageId, in '
        'section ${page.sectionId}.]';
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

  /// Begins again, with the same agent.
  Future<void> newChat() async {
    _drop();
    state = _fresh(state.agent);
    ref.savePreference(_currentKey, state.id);
    await prepare();
  }

  /// Shows the chat [id] kept, to be taken up where it was left: the agent
  /// is started for it when it is next asked.
  Future<void> openChat(String id) async {
    if (id == state.id || _kept(id) == null) return;
    _drop();
    state = _opened(id);
    ref
      ..savePreference(_currentKey, id)
      ..savePreference(_agentKey, state.agent.name);
  }

  /// Forgets the chat [id]; a new chat, if it was the one shown.
  Future<void> forgetChat(String id) async {
    ref.savePreference(_historyKey, <Map<String, Object?>>[
      for (final chat in _stored)
        if (chat['id'] != id) chat,
    ]);
    if (id == state.id) {
      await newChat();
    } else {
      state = state.copyWith(history: _history());
    }
  }

  /// Talks with [agent] instead, in a new chat; the chat before is kept.
  Future<void> setAgent(AgentKind agent) async {
    if (agent == state.agent) return;
    ref.savePreference(_agentKey, agent.name);
    _drop();
    state = _fresh(agent);
    ref.savePreference(_currentKey, state.id);
    await prepare();
  }

  /// Lets go of the agent: what it tells from now on is not heard, and it
  /// is stopped in its own time — a program may take a moment to end.
  void _drop() {
    _generation++;
    _restartWhenDone = false;
    final session = _session;
    _session = null;
    unawaited(_listening?.cancel());
    _listening = null;
    if (session != null) unawaited(session.close());
  }
}

final chatProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);
