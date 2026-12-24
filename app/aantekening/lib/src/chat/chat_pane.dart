/// The chat's pane: beside the page, the conversation with the agent down
/// it, and a field at its foot to ask in.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../commands/fuzzy.dart';
import '../editor/agent_changes_view.dart';
import '../files/section_files.dart';
import '../graph/note_graph.dart';
import '../look/chalk.dart';
import '../look/chooser.dart';
import '../look/controls.dart';
import '../look/marks.dart';
import '../look/motion.dart';
import '../look/panel.dart';
import '../look/tones.dart';
import '../shell/library_actions.dart';
import '../shell/library_menu.dart';
import '../shell/tabs.dart';
import 'chat.dart';
import 'chat_list.dart';
import 'chat_markdown.dart';

part 'chat_turns.dart';

/// Does [leave], which leaves the chat shown — asking first, if the agent
/// is still at work in it, as leaving stops it.
Future<void> leavingChat(
  BuildContext context,
  ChatState state,
  Future<void> Function() leave,
) async {
  if (state.phase == ChatPhase.working) {
    final go = await showAppDialog<bool>(
      context: context,
      builder: (context) => PanelDialog(
        title: Text('${state.agent.label} is still at work'),
        content: const Text(
          'Leaving this chat stops it, and what it has not finished is '
          'lost. The chat itself is kept under Chats.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Stop it and leave'),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return;
  }
  await leave();
}

/// Lets the person choose a chat kept, and shows it: the chat's own
/// picker, as Space p is the page's.
Future<void> pickChat(BuildContext context, WidgetRef ref) async {
  final chat = ref.read(chatProvider.notifier);
  final state = ref.read(chatProvider);
  final id = await showAppDialog<String>(
    context: context,
    builder: (_) => ChatList(shown: state.id, onForget: chat.forgetChat),
  );
  if (id == null || id == state.id || !context.mounted) return;
  await leavingChat(context, ref.read(chatProvider), () => chat.openChat(id));
}

/// The chat, in its tab's pane: beside the page in a split, or the whole
/// window (ADR 62). Set on the board, the conversation no wider than reads
/// well, in the middle of a wide pane.
class ChatPane extends ConsumerStatefulWidget {
  const ChatPane({required this.active, super.key});

  /// Whether it has the keys, its field taking them as it is given them.
  final bool active;

  /// The widest the conversation is set.
  static const double measure = 760;

  @override
  ConsumerState<ChatPane> createState() => _ChatPaneState();
}

class _ChatPaneState extends ConsumerState<ChatPane> {
  final TextEditingController _typed = TextEditingController();
  final FocusNode _field = FocusNode(debugLabel: 'chat field');

  ChatController get _chat => ref.read(chatProvider.notifier);

  Future<void> _leaving(ChatState state, Future<void> Function() leave) =>
      leavingChat(context, state, leave);

  Future<void> _pickChat(ChatState state) => pickChat(context, ref);

  /// Goes on with the chat in its agent's own app, saying why not if it
  /// cannot.
  Future<void> _handOver() async {
    final problem = await _chat.handOver();
    if (problem != null && mounted) context.say(problem);
  }

  @override
  void initState() {
    super.initState();
    // Started as it opens, so it is ready — and its models can be chosen —
    // by the time a question is typed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.active) _field.requestFocus();
      unawaited(_chat.prepare());
    });
  }

  @override
  void didUpdateWidget(ChatPane old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _field.requestFocus();
  }

  @override
  void dispose() {
    _typed.dispose();
    _field.dispose();
    super.dispose();
  }

  /// Whether the page open goes with the next question, and the pages
  /// added to it.
  bool _withOpen = true;
  final List<String> _added = <String>[];

  /// The pages the next question is about: the page open beside the chat,
  /// unless left out, and those added.
  List<String> _given() => <String>[
    if (_withOpen) ?ref.read(tabsProvider).notes.pageId,
    for (final id in _added)
      if (id != ref.read(tabsProvider).notes.pageId || !_withOpen) id,
  ];

  void _send() {
    final state = ref.read(chatProvider);
    if (state.busy || _typed.text.trim().isEmpty) return;
    final text = _typed.text;
    final pages = _given();
    _typed.clear();
    setState(() {
      _withOpen = true;
      _added.clear();
    });
    unawaited(_chat.send(text, pages: pages));
  }

  /// Adds a page, chosen by name, to what the next question is about.
  void _addPage() => unawaited(
    choosePageFor(context, (id) {
      if (!mounted) return;
      setState(() {
        if (!_added.contains(id)) _added.add(id);
      });
      _field.requestFocus();
    }),
  );

  /// An @ typed at the start of a word adds a page, as the button does.
  void _typedChanged(String text) {
    final selection = _typed.selection;
    final at = selection.baseOffset;
    if (at < 1 || at > text.length || text[at - 1] != '@') return;
    if (at >= 2 && text[at - 2].trim().isNotEmpty) return;
    _typed.value = TextEditingValue(
      text: text.replaceRange(at - 1, at, ''),
      selection: TextSelection.collapsed(offset: at - 1),
    );
    _addPage();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatProvider);
    final tones = context.tones;
    final tabs = ref.read(tabsProvider.notifier);
    return Panel(
      rule: false,
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          // Back to the page beside it, the chat staying in view.
          const SingleActivator(LogicalKeyboardKey.escape): tabs.toBeside,
        },
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ChatPane.measure),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                PaneHeader(
                  title: 'Chat',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SizedBox(width: 6),
                      SmallButton(
                        'Chats',
                        tooltip:
                            'The chats kept with the notes, to go back '
                            'to one',
                        onPressed: () => unawaited(_pickChat(state)),
                      ),
                      SmallButton(
                        'New',
                        tooltip: 'A new chat; this one is kept under Chats',
                        onPressed: () =>
                            unawaited(_leaving(state, () => _chat.newChat())),
                      ),
                      MarkButton(
                        MarkShape.close,
                        tooltip: 'Close; the chat is kept, and goes on',
                        onPressed: tabs.closeChat,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 8, 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      ChoiceRow<AgentKind>(
                        choices: AgentKind.values,
                        selected: state.agent,
                        compact: true,
                        labelOf: (agent) => agent.label,
                        tooltipOf: (agent) =>
                            'Talk with ${agent.label}, as installed on this '
                            'computer, in a new chat; this one is kept under '
                            'Chats',
                        onSelected: (agent) => unawaited(
                          _leaving(state, () => _chat.setAgent(agent)),
                        ),
                      ),
                      for (final option in state.options)
                        _OptionButton(
                          option: option,
                          onChosen: (value) =>
                              unawaited(_chat.choose(option, value)),
                        ),
                      SmallButton(
                        'Open in ${state.agent.label}',
                        tooltip:
                            'Go on with this chat in ${state.agent.label} '
                            'itself, in a terminal, with the notes as here; '
                            'take it back here afterwards',
                        onPressed: state.away || state.transcript.isEmpty
                            ? null
                            : () => unawaited(_handOver()),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: tones.glassRim),
                Expanded(
                  child: _Conversation(
                    state: state,
                    onAgain: (text) =>
                        unawaited(_chat.send(text, pages: _given())),
                    onChange: (text) {
                      _typed.value = TextEditingValue(
                        text: text,
                        selection: TextSelection.collapsed(offset: text.length),
                      );
                      _field.requestFocus();
                    },
                  ),
                ),
                if (state.notes.made.isNotEmpty)
                  _MadeHere(ids: state.notes.made),
                Divider(height: 1, color: tones.glassRim),
                if (state.away)
                  _AwayLine(
                    agent: state.agent,
                    onTakeBack: () => unawaited(_chat.takeBack()),
                  )
                else ...<Widget>[
                  _Given(
                    open: ref.watch(
                      tabsProvider.select((tabs) => tabs.notes.pageId),
                    ),
                    withOpen: _withOpen,
                    added: _added,
                    onOpen: (go) => setState(() => _withOpen = go),
                    onRemove: (id) => setState(() => _added.remove(id)),
                    onAdd: _addPage,
                  ),
                  _AskLine(
                    controller: _typed,
                    focusNode: _field,
                    state: state,
                    onSend: _send,
                    onStop: _chat.stop,
                    onChanged: _typedChanged,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The conversation, the latest at the foot, kept in view as it grows.
class _Conversation extends ConsumerWidget {
  const _Conversation({
    required this.state,
    required this.onAgain,
    required this.onChange,
  });

  final ChatState state;

  /// Asks a question again, or puts it in the field to be changed.
  final ValueChanged<String> onAgain;
  final ValueChanged<String> onChange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tones = context.tones;
    final items = state.transcript.items;
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: state.phase == ChatPhase.starting
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Busy(width: 32),
                    const SizedBox(height: 12),
                    Text(
                      'Starting ${state.agent.label}…',
                      style: TextStyle(
                        color: tones.muted,
                        fontSize: Lettering.body,
                      ),
                    ),
                  ],
                )
              : Text(
                  'Ask about your notes, or have a page written: '
                  '${state.agent.label} reads them and writes into them '
                  'here. It is told which page is open.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: tones.muted,
                    fontSize: Lettering.body,
                    height: 1.45,
                  ),
                ),
        ),
      );
    }
    final working = state.busy;
    final rounds = state.transcript.rounds;
    // Reversed, the foot is where it starts, and stays as the answer grows.
    final shown = <Widget>[
      for (final (index, round) in rounds.indexed.toList().reversed)
        _Turn(
          round: round,
          latest: index == rounds.length - 1,
          working: working && index == rounds.length - 1,
          onAgain: onAgain,
          onChange: onChange,
        ),
    ];
    return SelectionArea(
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontSize: Lettering.body,
          height: 1.45,
          color: tones.text,
        ),
        child: ListView.builder(
          reverse: true,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          itemCount: shown.length,
          itemBuilder: (context, index) => shown[index],
        ),
      ),
    );
  }
}

/// What was said in a chat kept with the notes, only to be read (ADR 65):
/// from its start, with nothing to ask it further.
class ChatReading extends ConsumerWidget {
  const ChatReading(this.transcript, {this.foot = 0, super.key});

  final Transcript transcript;

  /// The room left beneath the last of it.
  final double foot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rounds = transcript.rounds;
    return SelectionArea(
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontSize: Lettering.body,
          height: 1.45,
          color: context.tones.text,
        ),
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + foot),
          itemCount: rounds.length,
          itemBuilder: (context, index) => _Turn(
            round: rounds[index],
            latest: false,
            working: false,
            onAgain: (_) {},
            onChange: (_) {},
          ),
        ),
      ),
    );
  }
}

/// One thing said or done in the conversation.
class _ItemView extends ConsumerWidget {
  const _ItemView({required this.item});

  final ChatItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tones = context.tones;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: switch (item) {
        ChatPrompt(:final text) => Align(
          alignment: Alignment.centerRight,
          child: Container(
            margin: const EdgeInsets.only(left: 40),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: tones.selection,
              borderRadius: BorderRadius.zero,
            ),
            child: Text(text),
          ),
        ),
        ChatAnswer(:final text) => ChatMarkdown(text),
        ChatThinking(:final text) => _Thinking(text: text),
        ChatTool(:final call) => _ToolLine(call: call),
        final ChatQuestion question => _Question(question: question),
        ChatDone() => const SizedBox.shrink(),
        ChatProblem(:final message) => Callout(
          colour: tones.emphasis,
          padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
          child: Text(
            message,
            style: TextStyle(fontSize: Lettering.body, color: tones.emphasis),
          ),
        ),
      },
    );
  }
}

/// What the agent thought, a line or two of it; all of it when clicked.
class _Thinking extends StatefulWidget {
  const _Thinking({required this.text});

  final String text;

  @override
  State<_Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<_Thinking> {
  bool _whole = false;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _whole = !_whole),
        child: Text(
          widget.text.trim(),
          maxLines: _whole ? null : 2,
          overflow: _whole ? null : TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: Lettering.small,
            fontStyle: FontStyle.italic,
            color: tones.muted,
          ),
        ),
      ),
    );
  }
}

/// A tool called: how far it has come, what it is, what it acts on.
class _ToolLine extends StatelessWidget {
  const _ToolLine({required this.call});

  final ToolCall call;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final detail = call.detail;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 18,
          child: switch (call.status) {
            ToolStatus.waiting || ToolStatus.running => const Busy(width: 12),
            ToolStatus.done => Mark(
              MarkShape.check,
              size: 11,
              color: tones.muted,
            ),
            ToolStatus.failed => Mark(
              MarkShape.close,
              size: 10,
              color: tones.emphasis,
            ),
          },
        ),
        Text(
          call.title,
          style: TextStyle(
            fontSize: Lettering.small,
            fontWeight: FontWeight.w600,
            color: tones.muted,
          ),
        ),
        if (detail != null) ...<Widget>[
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: Lettering.small,
                fontFamily: Lettering.mono,
                color: tones.faint,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Leave the agent asks for: what for, and the answers it can be given,
/// or the one it was.
class _Question extends ConsumerWidget {
  const _Question({required this.question});

  final ChatQuestion question;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tones = context.tones;
    final request = question.request;
    final tool = request.tool;
    final answer = question.answer;
    return Callout(
      colour: question.open ? tones.emphasis : tones.strongLine,
      fill: question.open ? tones.lift : null,
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Asks to use ${tool.title}',
            style: const TextStyle(
              fontSize: Lettering.body,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (tool.detail case final detail?)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                detail,
                style: TextStyle(
                  fontSize: Lettering.small,
                  fontFamily: Lettering.mono,
                  color: tones.muted,
                ),
              ),
            ),
          const SizedBox(height: 6),
          if (question.open)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: <Widget>[
                for (final choice in request.choices)
                  _ChoiceButton(
                    label: choice.label,
                    lit: choice.kind == PermissionKind.allowOnce,
                    onPressed: () =>
                        ref.read(chatProvider.notifier).answer(request, choice),
                  ),
              ],
            )
          else
            Text(
              answer == null
                  ? 'Stopped before it was answered'
                  : answer.allows
                  ? answer.label
                  : 'Not allowed: ${answer.label}',
              style: TextStyle(fontSize: Lettering.small, color: tones.muted),
            ),
        ],
      ),
    );
  }
}

/// An answer to a request for leave: its words — an agent's own, of any
/// length — wrapped where the pane is narrow.
class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({
    required this.label,
    required this.lit,
    required this.onPressed,
  });

  final String label;
  final bool lit;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        shape: const RoundedRectangleBorder(),
        minimumSize: const Size(0, 28),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: lit ? tones.emphasis : tones.lift,
        foregroundColor: lit ? tones.onEmphasis : tones.text,
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: Lettering.small,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Something about the agent that can be chosen, as it is chosen now:
/// clicked, the choices to pick from.
class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.option, required this.onChosen});

  final AgentOption option;
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return TextButton(
      onPressed: () async {
        final chosen = await showAppDialog<String>(
          context: context,
          builder: (_) => _OptionChoices(option: option),
        );
        if (chosen != null && chosen != option.value) onChosen(chosen);
      },
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 24),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: tones.muted,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: Text(
              '${option.name}: ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: Lettering.small),
            ),
          ),
          // Narrower where the pane is.
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(
                option.valueName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: Lettering.small,
                  fontWeight: FontWeight.w600,
                  color: tones.text,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Mark(MarkShape.dropdown, size: 8, color: tones.muted),
        ],
      ),
    );
  }
}

/// The choices of an option, found by typing: an agent may offer hundreds
/// of models.
class _OptionChoices extends StatefulWidget {
  const _OptionChoices({required this.option});

  final AgentOption option;

  @override
  State<_OptionChoices> createState() => _OptionChoicesState();
}

class _OptionChoicesState extends State<_OptionChoices> {
  String _find = '';

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final option = widget.option;
    final words = _find.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    final shown = <({String value, String name})>[
      for (final choice in option.choices)
        if (words.every(
          (word) =>
              choice.name.toLowerCase().contains(word) ||
              choice.value.toLowerCase().contains(word),
        ))
          choice,
    ];
    return Center(
      child: SizedBox(
        width: 380,
        height: math.min(480, 64 + 34.0 * option.choices.length),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (option.choices.length > 8)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: TextField(
                    autofocus: true,
                    style: const TextStyle(fontSize: Lettering.body),
                    decoration: InputDecoration(
                      hintText: 'Find a ${option.name.toLowerCase()}',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                    onChanged: (text) => setState(() => _find = text),
                    onSubmitted: (_) {
                      if (shown.isNotEmpty) {
                        Navigator.of(context).pop(shown.first.value);
                      }
                    },
                  ),
                )
              else
                PaneHeader(title: option.name),
              Divider(height: 1, color: tones.glassRim),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(4),
                  itemCount: shown.length,
                  itemBuilder: (context, index) {
                    final choice = shown[index];
                    return RowTile(
                      title: Text(choice.name),
                      selected: choice.value == option.value,
                      onTap: () => Navigator.of(context).pop(choice.value),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The field to ask in, and what sends it or stops the answer.
class _AskLine extends StatelessWidget {
  const _AskLine({
    required this.controller,
    required this.focusNode,
    required this.state,
    required this.onSend,
    required this.onStop,
    required this.onChanged,
  });

  final ValueChanged<String> onChanged;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ChatState state;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final working = state.phase == ChatPhase.working;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 8, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: CallbackShortcuts(
              bindings: <ShortcutActivator, VoidCallback>{
                const SingleActivator(LogicalKeyboardKey.enter): onSend,
                const SingleActivator(LogicalKeyboardKey.numpadEnter): onSend,
              },
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                onChanged: onChanged,
                minLines: 1,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
                style: const TextStyle(fontSize: Lettering.body, height: 1.4),
                decoration: InputDecoration(
                  hintText: 'Ask ${state.agent.label}',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: working
                ? PillButton(
                    'Stop',
                    tooltip: 'Stop the answer',
                    onPressed: onStop,
                  )
                : PillButton(
                    'Send',
                    lit: true,
                    tooltip: 'Enter; Shift+Enter starts a new line',
                    onPressed: state.busy ? null : onSend,
                  ),
          ),
        ],
      ),
    );
  }
}

/// Where the field to ask in is, while the chat goes on in the agent's own
/// app: that it does, and the way to take it back.
class _AwayLine extends StatelessWidget {
  const _AwayLine({required this.agent, required this.onTakeBack});

  final AgentKind agent;
  final VoidCallback onTakeBack;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'Continued in ${agent.label}. Take it back to go on here, '
              'with what was said there.',
              style: TextStyle(fontSize: Lettering.body, color: tones.muted),
            ),
          ),
          const SizedBox(width: 8),
          PillButton(
            'Take back',
            lit: true,
            tooltip: 'Go on with the chat here',
            onPressed: onTakeBack,
          ),
        ],
      ),
    );
  }
}

/// What the chat made in the notes — pages and files — each opened with a
/// click, and its menu with a right one.
class _MadeHere extends ConsumerWidget {
  const _MadeHere({required this.ids});

  final List<String> ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final made = ref.watch(madeProvider(ids.join(','))).value;
    if (made == null || made.isEmpty) return const SizedBox.shrink();
    final tones = context.tones;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Wrap(
        spacing: 4,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(
            'Made here:',
            style: TextStyle(fontSize: Lettering.small, color: tones.muted),
          ),
          for (final node in made)
            GestureDetector(
              onSecondaryTap: () =>
                  unawaited(showLibraryMenu(context, ref, node)),
              child: SmallButton(
                displayTitle(node),
                tooltip: node is FileRef
                    ? 'Open it, as this computer opens a ${fileKind(node)}'
                    : 'Open the page',
                onPressed: () => switch (node) {
                  final FileRef file => unawaited(
                    openSectionFile(context, ref, file),
                  ),
                  _ => unawaited(
                    ref.read(libraryActionsProvider).openPageId(node.id),
                  ),
                },
              ),
            ),
        ],
      ),
    );
  }
}
