part of 'chat_pane.dart';

/// The notes' own tools, as `aantekening-mcp` names them: each agent puts
/// something before the name — `mcp__aantekening__`, `aantekening_` — so
/// they are known by how a name ends.
const List<String> _notesTools = <String>[
  'read_notes',
  'search_notes',
  'list_pages',
  'list_notebooks',
  'list_tags',
  'create_page',
  'edit_page',
  'add_file',
];

/// Which of the notes' tools [call] is, or null for one of the agent's own.
String? notesTool(ToolCall call) {
  final name = call.title.toLowerCase();
  for (final tool in _notesTools) {
    if (name == tool || name.endsWith('_$tool') || name.endsWith('.$tool')) {
      return tool;
    }
  }
  return null;
}

/// What the agent is doing as [call] runs, in a few words: "reading your
/// notes", "running a command".
String doingOf(ToolCall call) => switch (notesTool(call)) {
  'read_notes' => 'reading your notes',
  'search_notes' => 'searching your notes',
  'list_pages' ||
  'list_notebooks' ||
  'list_tags' => 'looking through your notebooks',
  'create_page' => 'writing a page',
  'edit_page' => 'changing a page',
  'add_file' => 'putting a file in',
  _ => switch (call.kind) {
    ToolKind.read => 'reading a file',
    ToolKind.edit => 'editing a file',
    ToolKind.delete => 'deleting a file',
    ToolKind.move => 'moving a file',
    ToolKind.search => 'searching',
    ToolKind.execute => 'running a command',
    ToolKind.fetch => 'looking on the web',
    ToolKind.think => 'thinking',
    ToolKind.other => call.title,
  },
};

/// What [round]'s agent is doing now: the tool it last called, still
/// running; thinking; or answering.
String doingNow(ChatRound round) {
  for (final item in round.items.reversed) {
    switch (item) {
      case ChatTool(:final call)
          when call.status == ToolStatus.running ||
              call.status == ToolStatus.waiting:
        return doingOf(call);
      case ChatQuestion(open: true):
        return 'waiting for your leave';
      case ChatThinking():
        return 'thinking';
      case ChatAnswer():
        return 'answering';
      default:
        break;
    }
  }
  return 'starting';
}

/// [count] times, as said: "once", "twice", "3 times".
String _times(int count) => switch (count) {
  1 => 'once',
  2 => 'twice',
  _ => '$count times',
};

/// [count] of [one], as said: "1 page", "2 pages".
String _of(int count, String one) => '$count ${count == 1 ? one : '${one}s'}';

/// How long [milliseconds] is, as said: "41 s", "2 min 5 s".
String tookSaid(int milliseconds) {
  final seconds = (milliseconds / 1000).round();
  if (seconds < 1) return 'under a second';
  if (seconds < 60) return '$seconds s';
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  return rest == 0 ? '$minutes min' : '$minutes min $rest s';
}

/// What the agent did in [round], in a line: "read 2 pages, searched your
/// notes twice, changed Exercise sheet 8". [titleOf] names a page or file
/// it made or changed; [made] and [changed] are those of them still there.
String workDone(
  ChatRound round, {
  required List<String> made,
  required List<String> changed,
}) {
  final tools = round.tools;
  int notes(String tool) =>
      tools.where((call) => notesTool(call) == tool).length;
  int own(ToolKind kind) => tools
      .where((call) => notesTool(call) == null && call.kind == kind)
      .length;
  String named(List<String> titles, String one) =>
      titles.length <= 2 ? titles.join(' and ') : _of(titles.length, one);

  final read = round.done?.read.length ?? 0;
  final looked = notes('list_pages') + notes('list_notebooks');
  final parts = <String>[
    if (read > 0)
      'read ${_of(read, 'page')}'
    else if (notes('read_notes') > 0)
      'read your notes',
    if (notes('search_notes') > 0)
      'searched your notes ${_times(notes('search_notes'))}',
    if (looked > 0 && read == 0) 'looked through your notebooks',
    if (own(ToolKind.read) > 0) 'read ${_of(own(ToolKind.read), 'file')}',
    if (own(ToolKind.search) > 0) 'searched ${_times(own(ToolKind.search))}',
    if (own(ToolKind.fetch) > 0)
      'looked at ${_of(own(ToolKind.fetch), 'web page')}',
    if (own(ToolKind.execute) > 0)
      'ran ${_of(own(ToolKind.execute), 'command')}',
    if (own(ToolKind.edit) > 0) 'edited ${_of(own(ToolKind.edit), 'file')}',
    if (made.isNotEmpty) 'made ${named(made, 'page')}',
    if (changed.isNotEmpty) 'changed ${named(changed, 'page')}',
  ];
  if (parts.isEmpty && round.items.any((item) => item is ChatThinking)) {
    parts.add('thought it over');
  }
  return parts.join(', ');
}

/// One turn of the conversation: what was asked, on the right; a line of
/// what the agent did, which unfolds into the steps; what it answered;
/// what it made and changed in the notes; and, the latest, what can be
/// done with it.
class _Turn extends ConsumerStatefulWidget {
  const _Turn({
    required this.round,
    required this.latest,
    required this.working,
    required this.onAgain,
    required this.onChange,
  });

  final ChatRound round;

  /// Whether it is the last turn, to be asked again or changed.
  final bool latest;

  /// Whether the agent is at work on it now.
  final bool working;
  final ValueChanged<String> onAgain;
  final ValueChanged<String> onChange;

  @override
  ConsumerState<_Turn> createState() => _TurnState();
}

class _TurnState extends ConsumerState<_Turn> {
  /// Whether the steps are shown, rather than the line saying what they
  /// came to.
  bool _steps = false;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final round = widget.round;
    final done = round.done;
    final prompt = round.prompt;
    final answer = round.answer;
    final mustSee = <ChatItem>[
      for (final item in round.items)
        if ((item is ChatQuestion && item.open) || item is ChatProblem) item,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (prompt != null)
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                margin: const EdgeInsets.only(left: 64),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: tones.lift,
                  borderRadius: Corners.float,
                ),
                child: Text(
                  prompt.text,
                  style: const TextStyle(fontFeatures: Lettering.lining),
                ),
              ),
            ),
          if (widget.working || round.worked) ...<Widget>[
            const SizedBox(height: 10),
            _WorkLine(
              round: round,
              working: widget.working,
              open: _steps,
              onToggle: () => setState(() => _steps = !_steps),
            ),
          ],
          if (_steps)
            Padding(
              padding: const EdgeInsets.only(left: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final item in round.items)
                    if (item is ChatThinking ||
                        item is ChatTool ||
                        (item is ChatQuestion && !item.open))
                      _ItemView(item: item),
                ],
              ),
            ),
          for (final item in mustSee) _ItemView(item: item),
          if (answer.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            ChatMarkdown(answer),
          ],
          if (done != null &&
              (done.made.isNotEmpty || done.changed.isNotEmpty)) ...<Widget>[
            const SizedBox(height: 12),
            _Changed(done: done),
          ],
          if (widget.latest && done != null && prompt != null) ...<Widget>[
            const SizedBox(height: 8),
            _TurnActions(
              answer: answer,
              onAgain: () => widget.onAgain(prompt.text),
              onChange: () => widget.onChange(prompt.text),
            ),
          ],
        ],
      ),
    );
  }
}

/// What the agent did in a turn, in a line: while it works, how long it
/// has and what it is doing; once it is done, what it came to. A click
/// shows the steps, or folds them away.
class _WorkLine extends ConsumerStatefulWidget {
  const _WorkLine({
    required this.round,
    required this.working,
    required this.open,
    required this.onToggle,
  });

  final ChatRound round;
  final bool working;

  /// Whether the steps are shown beneath it.
  final bool open;
  final VoidCallback onToggle;

  @override
  ConsumerState<_WorkLine> createState() => _WorkLineState();
}

class _WorkLineState extends ConsumerState<_WorkLine> {
  /// Counts the seconds while the agent works.
  Timer? _ticking;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  @override
  void didUpdateWidget(_WorkLine old) {
    super.didUpdateWidget(old);
    _tick();
  }

  void _tick() {
    if (widget.working && _ticking == null) {
      _ticking = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!widget.working) {
      _ticking?.cancel();
      _ticking = null;
    }
  }

  @override
  void dispose() {
    _ticking?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final round = widget.round;
    final done = round.done;
    final String said;
    if (widget.working) {
      final at = round.prompt?.at;
      final since = at == null
          ? ''
          : '${tookSaid(DateTime.now().millisecondsSinceEpoch - at)} · ';
      said = '$since${doingNow(round)} …';
    } else {
      List<String> titles(List<String> ids) => <String>[
        if (ids.isNotEmpty)
          for (final node
              in ref.watch(madeProvider(ids.join(','))).value ??
                  const <TreeNode>[])
            displayTitle(node),
      ];
      final what = workDone(
        round,
        made: titles(done?.made ?? const <String>[]),
        changed: titles(done?.changed ?? const <String>[]),
      );
      final how = switch (done) {
        null => 'Worked',
        ChatDone(reason: StopReason.stopped, :final took) =>
          'Stopped after ${tookSaid(took)}',
        ChatDone(reason: StopReason.failed, :final took) =>
          'Went wrong after ${tookSaid(took)}',
        ChatDone(:final took) => 'Worked for ${tookSaid(took)}',
      };
      said = what.isEmpty ? how : '$how: $what';
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggle,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 18,
              // By the middle of the first line.
              height: Lettering.small * Lettering.smallHeight,
              child: Mark(
                widget.open ? MarkShape.chevronDown : MarkShape.chevronRight,
                size: 11,
                color: tones.text,
              ),
            ),
            Expanded(
              child: Text(
                said,
                style: TextStyle(
                  fontSize: Lettering.small,
                  height: Lettering.smallHeight,
                  color: tones.muted,
                  fontFeatures: Lettering.lining,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the agent made and changed in the notes in a turn, each to be
/// opened beside the chat; a change to be looked at with the page's marks
/// of what agents changed shown.
class _Changed extends ConsumerWidget {
  const _Changed({required this.done});

  final ChatDone done;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tones = context.tones;
    final made =
        ref.watch(madeProvider(done.made.join(','))).value ??
        const <TreeNode>[];
    final changed =
        ref.watch(madeProvider(done.changed.join(','))).value ??
        const <TreeNode>[];
    if (made.isEmpty && changed.isEmpty) return const SizedBox.shrink();

    void open(TreeNode node, {required bool look}) {
      if (node is FileRef) {
        unawaited(openSectionFile(context, ref, node));
        return;
      }
      if (look && !ref.read(agentOverlayProvider)) {
        ref.read(agentOverlayProvider.notifier).toggle();
      }
      unawaited(ref.read(libraryActionsProvider).openPageId(node.id));
    }

    Widget line(String what, List<TreeNode> nodes, {required bool look}) =>
        Wrap(
          spacing: 12,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(what, style: Lettering.label()),
            for (final node in nodes)
              _LinkText(
                displayTitle(node),
                tooltip: look
                    ? 'Open it beside the chat, what was changed marked'
                    : 'Open it beside the chat',
                onTap: () => open(node, look: look),
              ),
          ],
        );

    return Container(
      decoration: BoxDecoration(color: tones.veil, borderRadius: Corners.sheet),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (changed.isNotEmpty) line('changed', changed, look: true),
          if (made.isNotEmpty) line('made', made, look: false),
        ],
      ),
    );
  }
}

/// A link to something in the notes, in teal, as links are.
class _LinkText extends StatelessWidget {
  const _LinkText(this.text, {required this.onTap, this.tooltip});

  final String text;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => withTooltip(
    tooltip,
    MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Text(
          text,
          style: const TextStyle(
            fontSize: Lettering.body,
            color: Palette.blueWords,
            decoration: TextDecoration.underline,
            decorationColor: Palette.blueWords,
          ),
        ),
      ),
    ),
  );
}

/// What can be done with the latest answer: copied, asked again, or its
/// question changed and asked anew.
class _TurnActions extends StatelessWidget {
  const _TurnActions({
    required this.answer,
    required this.onAgain,
    required this.onChange,
  });

  final String answer;
  final VoidCallback onAgain;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    children: <Widget>[
      if (answer.isNotEmpty)
        SmallButton(
          'Copy',
          tooltip: 'The answer, as Markdown with its formulas in LaTeX',
          onPressed: () {
            unawaited(Clipboard.setData(ClipboardData(text: answer)));
            context.say('The answer is copied');
          },
        ),
      SmallButton(
        'Ask again',
        tooltip: 'The same question, for another answer',
        onPressed: onAgain,
      ),
      SmallButton(
        'Change the question',
        tooltip: 'Put it in the field, to change and ask anew',
        onPressed: onChange,
      ),
    ],
  );
}

/// The pages a question is about, above the field to ask in: the page
/// open, which can be left out, and those added — by `@`, or the button.
class _Given extends ConsumerWidget {
  const _Given({
    required this.open,
    required this.withOpen,
    required this.added,
    required this.onOpen,
    required this.onRemove,
    required this.onAdd,
  });

  /// The page open beside the chat, if one is.
  final String? open;

  /// Whether it goes with the question.
  final bool withOpen;
  final List<String> added;
  final ValueChanged<bool> onOpen;
  final ValueChanged<String> onRemove;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tones = context.tones;
    final ids = <String>[
      if (open case final open? when withOpen) open,
      ...added,
    ];
    final nodes =
        ref.watch(madeProvider(ids.join(','))).value ?? const <TreeNode>[];
    Widget chip(TreeNode node, VoidCallback onRemove) => Container(
      height: TabWords.height,
      decoration: BoxDecoration(
        color: tones.selection,
        borderRadius: Corners.tab,
      ),
      padding: const EdgeInsets.only(left: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const ThingIcon(Thing.page),
          // Cut short in a narrow pane, rather than past its edge.
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Text(
                displayTitle(node),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Lettering.label(color: tones.text),
              ),
            ),
          ),
          MarkButton(
            MarkShape.close,
            size: TabWords.height,
            markSize: 9,
            tooltip: 'Ask without it',
            onPressed: onRemove,
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 3, 4, 0),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          for (final node in nodes)
            chip(
              node,
              () => node.id == open ? onOpen(false) : onRemove(node.id),
            ),
          if (open != null && !withOpen)
            SmallButton(
              '+ the page open',
              tooltip: 'Ask about the page open beside the chat',
              onPressed: () => onOpen(true),
            ),
          SmallButton(
            '@ add a page',
            tooltip: 'Ask about another page too (@ in the field)',
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}

/// Lets the person choose a page to ask about, by a few letters of its
/// name, as Go to does; [onChosen] is given its id.
Future<void> choosePageFor(
  BuildContext context,
  ValueChanged<String> onChosen,
) => showChooser(
  context,
  titleFor: (_) => 'Ask about a page',
  choicesFor: (ref, typed) {
    final graph = ref.watch(noteGraphProvider).value;
    if (graph == null) return const <Choice>[];
    final pages = <(int, GraphNode)>[
      for (final node in graph.nodes)
        if (node.kind == GraphNodeKind.page)
          if (typed.trim().isEmpty ? 0 : fuzzyScore(typed.trim(), node.label)
              case final score?)
            (score, node),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return <Choice>[
      for (final (_, node) in pages.take(60))
        Choice(
          title: node.label,
          thing: Thing.page,
          detail: graph.node(node.sectionId!)?.label,
          run: () => onChosen(node.id),
        ),
    ];
  },
);
