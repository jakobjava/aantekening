/// The chat's pane: beside the page, the conversation with the agent down
/// it, and a field at its foot to ask in.
library;

import 'dart:async';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../commands/fuzzy.dart';
import '../editor/agent_changes_view.dart';
import '../files/section_files.dart';
import '../graph/note_graph.dart';
import '../look/chooser.dart';
import '../look/controls.dart';
import '../look/fields.dart';
import '../look/marks.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import '../modes/mode_keys.dart';
import '../shell/library_actions.dart';
import '../shell/library_menu.dart';
import '../shell/side_pane.dart';
import '../shell/tabs.dart';
import 'chat.dart';
import 'chat_list.dart';
import 'chat_markdown.dart';
import 'chats.dart';

part 'chat_turns.dart';

/// Lets the person choose a chat kept, and shows it: the chat's own
/// picker, as Space p is the page's.
Future<void> pickChat(BuildContext context, WidgetRef ref) async {
  final chats = ref.read(chatsProvider);
  final id = await showAppDialog<String>(
    context: context,
    builder: (_) => ChatList(
      shown: ref.read(tabsProvider).chatInView,
      onForget: chats.forget,
    ),
  );
  if (id != null) chats.show(id);
}

/// The chat, in its tab's pane: beside the page in a split, or the whole
/// window (ADR 62). The conversation no wider than reads well, in the middle
/// of a wide pane.
class ChatPane extends ConsumerStatefulWidget {
  ChatPane({required this.chatId, required this.active})
    : super(key: ValueKey<String>(chatId));

  /// Which chat it shows: another is another pane.
  final String chatId;

  /// Whether it has the keys, its field taking them as it is given them.
  final bool active;

  /// The widest the conversation is set.
  static const double measure = 760;

  @override
  ConsumerState<ChatPane> createState() => _ChatPaneState();
}

class _ChatPaneState extends ConsumerState<ChatPane> {
  late final ChatController _chat = ref.read(
    chatProvider(widget.chatId).notifier,
  );
  late final TextEditingController _typed = TextEditingController(
    text: _chat.draft,
  );
  final FocusNode _field = FocusNode(debugLabel: 'chat field');
  final ScrollController _scroll = ScrollController();

  /// Goes on with the chat in its agent's own app, saying why not if it
  /// cannot.
  Future<void> _handOver() async {
    final problem = await _chat.handOver();
    if (problem != null && mounted) context.say(problem);
  }

  @override
  void initState() {
    super.initState();
    // What is typed is there again when the chat is.
    _typed.addListener(() => _chat.draft = _typed.text);
    // Started as it opens, so it is ready — and its models can be chosen —
    // by the time a question is typed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _chat.seen();
      unawaited(_chat.prepare());
    });
  }

  @override
  void dispose() {
    _typed.dispose();
    _field.dispose();
    _scroll.dispose();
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
    final state = ref.read(chatProvider(widget.chatId));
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

  /// Goes [by] steps down the conversation, or up.
  void _go(int by) {
    if (!_scroll.hasClients) return;
    // The latest is at 0, where the list begins.
    _goTo(_scroll.position.pixels - by * _step);
  }

  void _goTo(double offset) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final to = offset.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (stillness(context)) {
      position.jumpTo(to);
    } else {
      unawaited(
        position.animateTo(to, duration: Motion.glide, curve: Motion.ease),
      );
    }
  }

  static const double _step = 72;

  /// The chat's keys while nothing is typed: alone in its tab, after Escape.
  KeyLayer _keys() => KeyLayer.of('Chat', <KeyAction>[
    KeyAction(
      'i',
      'write',
      run: _field.requestFocus,
      also: const <String>[ModeKey.enter],
    ),
    KeyAction(
      'j',
      'down',
      run: () => _go(1),
      also: const <String>[ModeKey.down],
      counted: true,
    ),
    KeyAction(
      'k',
      'up',
      run: () => _go(-1),
      also: const <String>[ModeKey.up],
      counted: true,
    ),
    KeyAction('G', 'to the latest', run: () => _goTo(0)),
    KeyAction.twice('g', 'to the start', run: () => _goTo(double.infinity)),
    KeyAction(
      'c',
      'the chats kept',
      run: () => unawaited(pickChat(context, ref)),
    ),
    KeyAction('n', 'a new chat', run: ref.read(chatsProvider).begin),
  ]);

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatProvider(widget.chatId));
    final tabs = ref.read(tabsProvider.notifier);
    final (:alone, :page) = ref.watch(
      tabsProvider.select(
        (tabs) => (alone: tabs.beside == null, page: tabs.notes.pageId),
      ),
    );
    return SidePaneFrame(
      pane: SidePane.chat,
      active: widget.active,
      field: state.away ? null : _field,
      nothingTyped: () => _typed.text.isEmpty,
      keys: _keys,
      closeTooltip: 'Close; the chat is kept, and goes on',
      trailing: <Widget>[
        SmallButton(
          'Open in ${state.agent.label}',
          tooltip:
              'Go on with this chat in ${state.agent.label} itself, in a '
              'terminal, with the notes as here; take it back here afterwards',
          onPressed: state.away || state.transcript.isEmpty
              ? null
              : () => unawaited(_handOver()),
        ),
        SmallButton(
          alone ? 'Beside the page' : 'Own tab',
          tooltip: alone
              ? 'The chat beside a page again'
              : 'The chat alone, in a tab of its own',
          onPressed: tabs.canTurn(SidePane.chat)
              ? () => tabs.turnPane(SidePane.chat)
              : null,
        ),
        SmallButton(
          'Chats',
          tooltip: 'The chats kept with the notes, to go back to one',
          onPressed: () => unawaited(pickChat(context, ref)),
        ),
        SmallButton(
          'New',
          tooltip:
              'A new chat; this one is kept under Chats, and keeps its tab '
              'while it is at work',
          onPressed: ref.read(chatsProvider).begin,
        ),
        const SizedBox(width: 4),
      ],
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: ChatPane.measure),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: _InChat(
                  chat: _chat,
                  child: _Conversation(
                    state: state,
                    scroll: _scroll,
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
              ),
              if (state.notes.made.isNotEmpty) _MadeHere(ids: state.notes.made),
              if (state.away)
                _AwayLine(
                  agent: state.agent,
                  onTakeBack: () => unawaited(_chat.takeBack()),
                )
              else
                _AskBox(
                  controller: _typed,
                  focusNode: _field,
                  state: state,
                  onSend: _send,
                  onStop: _chat.stop,
                  onChanged: _typedChanged,
                  onAgent: (agent) => ref
                      .read(chatsProvider)
                      .talkWith(agent, from: widget.chatId),
                  onOption: (option, value) =>
                      unawaited(_chat.choose(option, value)),
                  given: _Given(
                    open: page,
                    withOpen: _withOpen,
                    added: _added,
                    onOpen: (go) => setState(() => _withOpen = go),
                    onRemove: (id) => setState(() => _added.remove(id)),
                    onAdd: _addPage,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The chat something said in it is part of, to be answered.
class _InChat extends InheritedWidget {
  const _InChat({required this.chat, required super.child});

  final ChatController chat;

  /// Null where a chat is only read.
  static ChatController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_InChat>()?.chat;

  @override
  bool updateShouldNotify(_InChat old) => !identical(old.chat, chat);
}

/// The conversation, the latest at the foot, kept in view as it grows.
class _Conversation extends ConsumerWidget {
  const _Conversation({
    required this.state,
    required this.scroll,
    required this.onAgain,
    required this.onChange,
  });

  final ChatState state;
  final ScrollController scroll;

  /// Asks a question again, or puts it in the field to be changed.
  final ValueChanged<String> onAgain;
  final ValueChanged<String> onChange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tones = context.tones;
    final items = state.transcript.items;
    if (state.reading) return const SizedBox.shrink();
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: state.phase == ChatPhase.starting
              ? Working('starting ${state.agent.label}')
              : Text(
                  'Ask about your notes, or have a page written: '
                  '${state.agent.label} reads them and writes into them '
                  'here. It is told which page is open beside it; @ adds '
                  'others.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: tones.muted,
                    fontSize: Lettering.body,
                    height: Lettering.bodyHeight,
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
          height: Lettering.bodyHeight,
          color: tones.text,
        ),
        child: ListView.builder(
          controller: scroll,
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
  const ChatReading(this.transcript, {this.heading, super.key});

  final Transcript transcript;

  /// Over it, and scrolled with it.
  final Widget? heading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rounds = transcript.rounds;
    return SelectionArea(
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontSize: Lettering.body,
          height: Lettering.bodyHeight,
          color: context.tones.text,
        ),
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rounds.length + 1,
          itemBuilder: (context, index) => index == 0
              ? heading ?? const SizedBox.shrink()
              : _Turn(
                  round: rounds[index - 1],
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
              borderRadius: Corners.float,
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
          colour: Palette.redWords,
          padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
          child: Text(
            message,
            style: const TextStyle(fontSize: Lettering.body),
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
          style: TextStyle(fontSize: Lettering.small, color: tones.muted),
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
            // Under way: what is said beside it goes on.
            ToolStatus.waiting ||
            ToolStatus.running => const Text('…', style: Lettering.aside),
            ToolStatus.done => Mark(
              MarkShape.check,
              size: 11,
              color: tones.muted,
            ),
            ToolStatus.failed => const Mark(
              MarkShape.close,
              size: 10,
              color: Palette.redWords,
            ),
          },
        ),
        Text(
          call.title,
          style: TextStyle(fontSize: Lettering.small, color: tones.text),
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
                color: tones.muted,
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
      // Something it waits for is to be looked at.
      colour: question.open ? Palette.yellow : tones.muted,
      fill: question.open ? tones.lift : null,
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Asks to use ${tool.title}',
            style: const TextStyle(fontSize: Lettering.body),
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
                        _InChat.of(context)?.answer(request, choice),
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
    final words = Text(label, textAlign: TextAlign.center);
    return lit
        ? FilledButton(onPressed: onPressed, child: words)
        : TextButton(onPressed: onPressed, child: words);
  }
}

/// What a question is asked in, one box: the pages it is about, the field it
/// is typed in, and beneath, quietly, who is asked and how, across from what
/// sends it or stops the answer.
class _AskBox extends StatelessWidget {
  const _AskBox({
    required this.controller,
    required this.focusNode,
    required this.state,
    required this.given,
    required this.onSend,
    required this.onStop,
    required this.onChanged,
    required this.onAgent,
    required this.onOption,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ChatState state;
  final Widget given;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final ValueChanged<String> onChanged;
  final ValueChanged<AgentKind> onAgent;
  final void Function(AgentOption option, String value) onOption;

  /// How far in the words in it begin; those of a button without a ground
  /// have 8 of it for their own.
  static const double _in = 12;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final working = state.phase == ChatPhase.working;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      padding: const EdgeInsets.all(_in - 8),
      decoration: BoxDecoration(
        color: tones.control,
        border: Border.all(color: tones.frame),
        borderRadius: Corners.float,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          given,
          CallbackShortcuts(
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
              cursorWidth: 1.5,
              style: const TextStyle(
                fontSize: Lettering.body,
                height: Lettering.bodyHeight,
              ),
              decoration: bareField.copyWith(
                hintText: 'Ask ${state.agent.label}',
                contentPadding: const EdgeInsets.fromLTRB(8, 7, 8, 9),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    DropDown<AgentKind>(
                      name: 'Agent',
                      bare: true,
                      choices: AgentKind.values,
                      selected: state.agent,
                      labelOf: (agent) => agent.label,
                      tooltip:
                          'Who is asked, as installed on this computer: '
                          'another begins a new chat; this one goes on, and is '
                          'kept under Chats',
                      onSelected: onAgent,
                    ),
                    for (final option in state.options)
                      _OptionDropDown(
                        option: option,
                        onChosen: (value) => onOption(option, value),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (working)
                PillButton(
                  'Stop',
                  tooltip: 'Stop the answer',
                  onPressed: onStop,
                )
              else
                PillButton(
                  'Send',
                  lit: true,
                  tooltip: 'Enter; Shift+Enter starts a new line',
                  onPressed: state.busy ? null : onSend,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Something about the agent that can be chosen — its model, its mode — as it
/// is chosen now. An agent may offer hundreds of models.
class _OptionDropDown extends StatelessWidget {
  const _OptionDropDown({required this.option, required this.onChosen});

  final AgentOption option;
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) => DropDown<({String value, String name})>(
    name: option.name,
    bare: true,
    widest: 200,
    tooltip: option.name,
    choices: option.choices,
    selected: option.choices.firstWhere(
      (choice) => choice.value == option.value,
      orElse: () => (value: option.value, name: option.valueName),
    ),
    labelOf: (choice) => choice.name,
    foundBy: (choice) => choice.value,
    onSelected: (choice) => onChosen(choice.value),
  );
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
      padding: const EdgeInsets.all(16),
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
