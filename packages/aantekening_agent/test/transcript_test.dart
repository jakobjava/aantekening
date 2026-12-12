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
}
