import 'dart:async';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:test/test.dart';

import 'fake_channel.dart';

void main() {
  late FakeChannel channel;
  late ClaudeCodeSession session;
  late List<AgentEvent> events;

  /// Claude Code as it answers: [turn] is what it says once asked.
  void play({void Function()? turn}) {
    channel.onSent = (message) {
      switch (message) {
        case {
          'type': 'control_request',
          'request_id': final String id,
          'request': {'subtype': final String subtype},
        }:
          scheduleMicrotask(
            () => channel.say(<String, Object?>{
              'type': 'control_response',
              'response': <String, Object?>{
                'subtype': 'success',
                'request_id': id,
                'response': subtype == 'initialize'
                    ? <String, Object?>{
                        'models': <Object?>[
                          <String, Object?>{
                            'value': 'default',
                            'displayName': 'Default (recommended)',
                          },
                          <String, Object?>{
                            'value': 'haiku',
                            'displayName': 'Haiku',
                          },
                        ],
                      }
                    : <String, Object?>{},
              },
            }),
          );
        case {'type': 'user'}:
          scheduleMicrotask(() => turn?.call());
      }
    };
  }

  void result({bool error = false, String text = 'Done.'}) =>
      channel.say(<String, Object?>{
        'type': 'result',
        'subtype': error ? 'error_during_execution' : 'success',
        'is_error': error,
        'result': text,
        'stop_reason': 'end_turn',
      });

  void delta(Map<String, Object?> delta, {String? parent}) =>
      channel.say(<String, Object?>{
        'type': 'stream_event',
        'parent_tool_use_id': parent,
        'event': <String, Object?>{
          'type': 'content_block_delta',
          'index': 0,
          'delta': delta,
        },
      });

  setUp(() {
    channel = FakeChannel();
    session = ClaudeCodeSession(channel);
    events = <AgentEvent>[];
    session.events.listen(events.add);
  });

  tearDown(() => session.close());

  test('starts, and offers its models', () async {
    play();
    await session.start();
    expect(channel.sent.single['request'], <String, Object?>{
      'subtype': 'initialize',
    });
    final model = events.whereType<AgentOptions>().single.options.single;
    expect(model.id, 'model');
    expect(model.valueName, 'Default (recommended)');
    await session.choose('model', 'haiku');
    expect(channel.sent.last['request'], <String, Object?>{
      'subtype': 'set_model',
      'model': 'haiku',
    });
    expect(
      events.whereType<AgentOptions>().last.options.single.valueName,
      'Haiku',
    );
  });

  test('asked, says its answer as it is written, and its tools', () async {
    play(
      turn: () {
        channel.say(<String, Object?>{
          'type': 'system',
          'subtype': 'init',
          'session_id': 'C1',
        });
        delta(<String, Object?>{'type': 'thinking_delta', 'thinking': 'Hm'});
        channel.say(<String, Object?>{
          'type': 'assistant',
          'parent_tool_use_id': null,
          'message': <String, Object?>{
            'content': <Object?>[
              <String, Object?>{
                'type': 'tool_use',
                'id': 'U1',
                'name': 'mcp__aantekening__read_notes',
                'input': <String, Object?>{'id': 'P1'},
              },
            ],
          },
        });
        channel.say(<String, Object?>{
          'type': 'user',
          'parent_tool_use_id': null,
          'message': <String, Object?>{
            'content': <Object?>[
              <String, Object?>{
                'type': 'tool_result',
                'tool_use_id': 'U1',
                'content': 'The page.',
              },
            ],
          },
        });
        // A subagent's words are its own, not the answer.
        delta(<String, Object?>{
          'type': 'text_delta',
          'text': 'aside',
        }, parent: 'U9');
        delta(<String, Object?>{'type': 'text_delta', 'text': 'Two '});
        delta(<String, Object?>{'type': 'text_delta', 'text': 'pages.'});
        result();
      },
    );
    await session.start();
    await session.ask('How many?', context: 'Open: page P1.');
    final asked = channel.sent.last;
    expect(asked['type'], 'user');
    expect((asked['message']! as Map)['content'], <Object?>[
      <String, Object?>{'type': 'text', 'text': 'Open: page P1.'},
      <String, Object?>{'type': 'text', 'text': 'How many?'},
    ]);
    final transcript = events.fold(const Transcript(), (t, e) => t.told(e));
    expect(transcript.items, hasLength(3));
    expect((transcript.items[0] as ChatThinking).text, 'Hm');
    final tool = (transcript.items[1] as ChatTool).call;
    expect(tool.title, 'read notes');
    expect(tool.status, ToolStatus.done);
    expect((transcript.items[2] as ChatAnswer).text, 'Two pages.');
    expect((events.last as AgentDone).reason, StopReason.answered);

    // The next question goes on in the same conversation.
    play(turn: result);
    await session.ask('And?');
    expect(channel.sent.last['session_id'], 'C1');
  });

  test('asks leave, allowed from now on as it suggests', () async {
    const suggestion = <String, Object?>{
      'type': 'setMode',
      'mode': 'acceptEdits',
      'destination': 'session',
    };
    play(
      turn: () => channel.say(<String, Object?>{
        'type': 'control_request',
        'request_id': 'R1',
        'request': <String, Object?>{
          'subtype': 'can_use_tool',
          'tool_name': 'Write',
          'input': <String, Object?>{'file_path': '/w/a.md', 'content': 'x'},
          'permission_suggestions': <Object?>[suggestion],
          'tool_use_id': 'U2',
        },
      }),
    );
    await session.start();
    final asking = session.ask('Write it.');
    await settle();
    await settle();
    final request = events.whereType<AgentAsks>().single.request;
    expect(request.tool.title, 'Write');
    expect(request.tool.kind, ToolKind.edit);
    expect(request.tool.detail, '/w/a.md');
    expect(request.choices.map((choice) => choice.id), <String>[
      'allow',
      'always',
      'deny',
    ]);
    session.answer(request, 'always');
    expect(channel.sent.last, <String, Object?>{
      'type': 'control_response',
      'response': <String, Object?>{
        'subtype': 'success',
        'request_id': 'R1',
        'response': <String, Object?>{
          'behavior': 'allow',
          'updatedInput': <String, Object?>{
            'file_path': '/w/a.md',
            'content': 'x',
          },
          'updatedPermissions': <Object?>[suggestion],
        },
      },
    });
    result();
    await asking;
  });

  test('stopped, denies what waits and interrupts it', () async {
    play(
      turn: () => channel.say(<String, Object?>{
        'type': 'control_request',
        'request_id': 'R2',
        'request': <String, Object?>{
          'subtype': 'can_use_tool',
          'tool_name': 'Bash',
          'input': <String, Object?>{'command': 'ls'},
        },
      }),
    );
    await session.start();
    final asking = session.ask('List.');
    await settle();
    await settle();
    session.stop();
    final denied = channel.sent.firstWhere(
      (message) => message['type'] == 'control_response',
    );
    expect(
      ((denied['response']! as Map)['response']! as Map)['behavior'],
      'deny',
    );
    expect(
      channel.sent.any(
        (message) =>
            message['type'] == 'control_request' &&
            (message['request']! as Map)['subtype'] == 'interrupt',
      ),
      isTrue,
    );
    result(error: true, text: '');
    await asking;
    expect((events.last as AgentDone).reason, StopReason.stopped);
    expect(events.whereType<AgentFailed>(), isEmpty);
  });

  test('a turn that went wrong says what it said', () async {
    play(turn: () => result(error: true, text: 'Credit balance is too low'));
    await session.start();
    await session.ask('Hi.');
    expect(
      events.whereType<AgentFailed>().single.message,
      'Credit balance is too low',
    );
    expect((events.last as AgentDone).reason, StopReason.failed);
  });

  test('stopping running in a turn ends it, and says why', () async {
    play();
    await session.start();
    channel.said = 'Not logged in';
    final asking = session.ask('Hi.');
    await settle();
    await channel.stopRunning();
    await asking;
    expect(
      events.whereType<AgentFailed>().single.message,
      'Claude Code stopped running:\nNot logged in',
    );
    expect((events.last as AgentDone).reason, StopReason.failed);
  });

  test('the title of a tool of a server leaves out the server', () {
    expect(toolTitle('mcp__aantekening__create_page'), 'create page');
    expect(toolTitle('Bash'), 'Bash');
  });
}
