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
    this.transcript = const Transcript(),
    this.phase = ChatPhase.idle,
    this.options = const <AgentOption>[],
  });

  final AgentKind agent;
  final Transcript transcript;
  final ChatPhase phase;

  /// Its model and the like, once it has started.
  final List<AgentOption> options;

  bool get busy => phase != ChatPhase.idle;

  ChatState copyWith({
    Transcript? transcript,
    ChatPhase? phase,
    List<AgentOption>? options,
  }) => ChatState(
    agent: agent,
    transcript: transcript ?? this.transcript,
    phase: phase ?? this.phase,
    options: options ?? this.options,
  );
}

/// An agent started for the chat, not yet asked anything; and what the
/// person should know of how — that it cannot read the notes, say.
typedef LaunchedAgent = ({AgentSession session, String? warning});

/// Starts [kind] for the chat.
typedef AgentLauncher = Future<LaunchedAgent> Function(AgentKind kind);

/// How agents are started: as programs on this computer, given the notes.
final agentLauncherProvider = Provider<AgentLauncher>(
  (ref) =>
      (kind) => _launch(ref, kind),
);

Future<LaunchedAgent> _launch(Ref ref, AgentKind kind) async {
  final support = await ref.read(supportFolderProvider.future);
  final notes = await ref.read(notesFolderProvider.future);
  final folder = p.join(support, 'chat');
  await writeAgentInstructions(folder);
  final server = notesServer();
  final session = await kind.launch(
    AgentSetup(
      workingDirectory: folder,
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

  AgentSession? _session;
  StreamSubscription<AgentEvent>? _listening;

  /// Counts the agents started, so that one started for a chat since left
  /// is let go of rather than taken up.
  int _generation = 0;

  @override
  ChatState build() {
    ref.onDispose(_drop);
    final saved = ref.read(preferencesProvider).value?[_agentKey];
    return ChatState(
      agent: AgentKind.values.asNameMap()[saved] ?? AgentKind.claudeCode,
    );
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
    try {
      final launched = await ref.read(agentLauncherProvider)(state.agent);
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
      await session.start();
      if (generation != _generation) return null;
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
        state = state.copyWith(
          phase: ChatPhase.idle,
          transcript: state.transcript.told(event),
        );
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

  /// Begins again, with the same agent.
  Future<void> newChat() async {
    _drop();
    state = ChatState(agent: state.agent);
    await prepare();
  }

  /// Talks with [agent] instead, from the beginning.
  Future<void> setAgent(AgentKind agent) async {
    if (agent == state.agent) return;
    ref.savePreference(_agentKey, agent.name);
    _drop();
    state = ChatState(agent: agent);
    await prepare();
  }

  /// Lets go of the agent: what it tells from now on is not heard, and it
  /// is stopped in its own time — a program may take a moment to end.
  void _drop() {
    _generation++;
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
