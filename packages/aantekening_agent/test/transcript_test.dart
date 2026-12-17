import 'dart:convert';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:test/test.dart';

void main() {
  const request = PermissionRequest(
    id: 'R',
    tool: ToolCall(id: 'T', title: 'Write'),
    choices: <PermissionChoice>[
      PermissionChoice(id: 'a', label: 'Allow', kind: PermissionKind.allowOnce),
    ],
  );

  Transcript of(List<AgentEvent> events) =>
      events.fold(const Transcript().asked('Hi'), (t, e) => t.told(e));

  test('pieces of an answer run together, broken by a tool', () {
    final transcript = of(const <AgentEvent>[
      AgentText('One '),
      AgentText('two.'),
      AgentTool(ToolCall(id: 'T', title: 'Read')),
      AgentTool(ToolCall(id: 'T', title: 'Read', status: ToolStatus.done)),
      AgentText('Three.'),
    ]);
    expect(transcript.items.map((item) => item.runtimeType), <Type>[
      ChatPrompt,
      ChatAnswer,
      ChatTool,
      ChatAnswer,
    ]);
    expect((transcript.items[1] as ChatAnswer).text, 'One two.');
    expect((transcript.items[2] as ChatTool).call.status, ToolStatus.done);
  });

  test('leave asked is open until answered', () {
    final asked = of(const <AgentEvent>[AgentAsks(request)]);
    expect(asked.open, <PermissionRequest>[request]);
    final answered = asked.answered(request, request.choices.single);
    expect(answered.open, isEmpty);
    expect(
      (answered.items.last as ChatQuestion).answer,
      request.choices.single,
    );
  });

  test('a turn over closes what was left unanswered', () {
    final transcript = of(const <AgentEvent>[
      AgentAsks(request),
      AgentDone(StopReason.stopped),
    ]);
    expect(transcript.open, isEmpty);
    expect((transcript.items.last as ChatQuestion).answer, isNull);
  });

  test('a problem is told', () {
    final transcript = of(const <AgentEvent>[AgentFailed('Gone.')]);
    expect((transcript.items.last as ChatProblem).message, 'Gone.');
  });

  test('a conversation kept is read back as it was shown', () {
    const tool = ToolCall(
      id: 't1',
      title: 'read_notes',
      kind: ToolKind.read,
      status: ToolStatus.running,
      detail: 'Waves',
    );
    final transcript = const Transcript(<ChatItem>[
      ChatPrompt('Summarise'),
      ChatThinking('Hmm'),
      ChatTool(tool),
      ChatQuestion(
        PermissionRequest(id: 'q', tool: tool, choices: <PermissionChoice>[]),
        open: false,
        answer: PermissionChoice(
          id: 'a',
          label: 'Allow',
          kind: PermissionKind.allowOnce,
        ),
      ),
      ChatAnswer('Done'),
      ChatProblem('Oops'),
    ]);
    final read = TranscriptJson.decode(
      jsonDecode(jsonEncode(TranscriptJson.encode(transcript))),
    );
    expect(read.items, hasLength(6));
    expect((read.items[0] as ChatPrompt).text, 'Summarise');
    final called = (read.items[2] as ChatTool).call;
    expect(called.detail, 'Waves');
    // Ended, as it was when the app closed.
    expect(called.status, ToolStatus.failed);
    final question = read.items[3] as ChatQuestion;
    expect(question.open, isFalse);
    expect(question.answer?.label, 'Allow');
    expect(read.open, isEmpty);
    expect(TranscriptJson.decode('nonsense').items, isEmpty);
  });

  test('a conversation is gone through turn by turn', () {
    final transcript = const Transcript()
        .asked('What is an eigenvalue?', at: 1000)
        .told(const AgentThought('The person asks…'))
        .told(
          const AgentTool(
            ToolCall(
              id: 'r',
              title: 'mcp__aantekening__read_notes',
              status: ToolStatus.done,
            ),
          ),
        )
        .told(const AgentText('A number λ with '))
        .told(const AgentText('Av = λv.'))
        .told(const AgentDone(StopReason.answered))
        .finished(const ChatDone(took: 4000, read: <String>['p1']))
        .asked('And a vector?');

    final rounds = transcript.rounds;
    expect(rounds, hasLength(2));
    final first = rounds.first;
    expect(first.prompt?.text, 'What is an eigenvalue?');
    expect(first.prompt?.at, 1000);
    expect(first.answer, 'A number λ with Av = λv.');
    expect(first.tools.single.title, 'mcp__aantekening__read_notes');
    expect(first.worked, isTrue);
    expect(first.done?.took, 4000);
    expect(rounds.last.done, isNull, reason: 'still going on');
    expect(rounds.last.worked, isFalse);
  });

  test('when it was asked and how a turn ended are kept', () {
    final transcript = const Transcript()
        .asked('Make me a page', at: 42)
        .finished(
          const ChatDone(
            took: 9000,
            reason: StopReason.stopped,
            made: <String>['p2'],
            changed: <String>['p1'],
          ),
        );
    final back = TranscriptJson.decode(TranscriptJson.encode(transcript));
    final round = back.rounds.single;
    expect(round.prompt?.at, 42);
    expect(round.done?.took, 9000);
    expect(round.done?.reason, StopReason.stopped);
    expect(round.done?.made, <String>['p2']);
    expect(round.done?.changed, <String>['p1']);
    expect(round.done?.read, isEmpty);
    // What was kept before either was, still read.
    expect(
      TranscriptJson.decode(<Object?>[
        <String, Object?>{'prompt': 'old'},
      ]).rounds.single.prompt?.at,
      isNull,
    );
  });
}
