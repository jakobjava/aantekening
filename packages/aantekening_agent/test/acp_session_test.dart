import 'dart:async';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:test/test.dart';

import 'fake_channel.dart';

void main() {
  late FakeChannel channel;
  late AcpSession session;
  late List<AgentEvent> events;

  /// Answers each call the session makes as an agent of the protocol
  /// would: [prompt] is what a prompt is answered with, after [during] is
  /// said.
  void play({
    void Function(Object id)? during,
    Map<String, Object?> prompt = const <String, Object?>{
      'stopReason': 'end_turn',
    },
    Map<String, Object?>? newSession,
  }) {
    channel.onSent = (message) {
      final id = message['id'];
      if (id == null || message.containsKey('result')) return;
      Map<String, Object?>? result;
      switch (message['method']) {
        case 'initialize':
          result = <String, Object?>{
            'protocolVersion': 1,
            'authMethods': <Object?>[
              <String, Object?>{
                'id': 'login',
                'name': 'Login',
                'description': 'Run `agent auth login` in the terminal',
              },
            ],
          };
        case 'session/new':
          result =
              newSession ??
              <String, Object?>{
                'sessionId': 'S1',
                'configOptions': <Object?>[
                  <String, Object?>{
                    'id': 'model',
                    'name': 'Model',
                    'category': 'model',
                    'type': 'select',
                    'currentValue': 'a/one',
                    'options': <Object?>[
                      <String, Object?>{'value': 'a/one', 'name': 'One'},
                      <String, Object?>{'value': 'a/two', 'name': 'Two'},
                    ],
                  },
                ],
              };
        case 'session/prompt':
          during?.call(id);
          // Answered once what is said during it has been read.
          Timer(const Duration(milliseconds: 5), () {
            channel.say(<String, Object?>{
              'jsonrpc': '2.0',
              'id': id,
              'result': prompt,
            });
          });
          return;
        case 'session/set_config_option':
          result = <String, Object?>{};
      }
      if (result != null) {
        scheduleMicrotask(
          () => channel.say(<String, Object?>{
            'jsonrpc': '2.0',
            'id': id,
            'result': result,
          }),
        );
      }
    };
  }

  void update(Map<String, Object?> update) => channel.say(<String, Object?>{
    'jsonrpc': '2.0',
    'method': 'session/update',
    'params': <String, Object?>{'sessionId': 'S1', 'update': update},
  });

  setUp(() {
    channel = FakeChannel();
    session = AcpSession(
      channel,
      name: 'Agent',
      workingDirectory: '/work',
      mcpServers: const <McpServerLaunch>[
        McpServerLaunch(
          name: 'aantekening',
          command: '/bin/aantekening-mcp',
          arguments: <String>['--notes', '/notes'],
        ),
      ],
    );
    events = <AgentEvent>[];
    session.events.listen(events.add);
  });

  tearDown(() => session.close());

  test('starts a conversation in its folder, with the notes server', () async {
    play();
    await session.start();
    final made = channel.calls('session/new').single['params']! as Map;
    expect(made['cwd'], '/work');
    expect(made['mcpServers'], <Object?>[
      <String, Object?>{
        'name': 'aantekening',
        'command': '/bin/aantekening-mcp',
        'args': <String>['--notes', '/notes'],
        'env': <Object?>[],
      },
    ]);
    final hello = channel.calls('initialize').single['params']! as Map;
    expect(hello['protocolVersion'], 1);
    expect((hello['clientCapabilities']! as Map)['terminal'], false);
    final options = events.whereType<AgentOptions>().single.options.single;
    expect(options.id, 'model');
    expect(options.valueName, 'One');
    expect(options.choices.map((choice) => choice.name), <String>[
      'One',
      'Two',
    ]);
  });

  /// A session to take up [resume], with an agent that can as [can]
  /// says, and answers session/load or session/resume with [taken], or
  /// an error if null — telling what was said before, as load does.
  Future<AcpSession> resuming(
    Map<String, Object?> can, {
    Map<String, Object?>? taken = const <String, Object?>{},
  }) async {
    final again = AcpSession(
      channel,
      name: 'Agent',
      workingDirectory: '/work',
      resume: 'OLD',
    );
    again.events.listen(events.add);
    channel.onSent = (message) {
      final id = message['id'];
      if (id == null || message.containsKey('result')) return;
      final method = message['method'];
      final Map<String, Object?>? result = switch (method) {
        'initialize' => <String, Object?>{
          'protocolVersion': 1,
          'agentCapabilities': can,
        },
        'session/new' => <String, Object?>{'sessionId': 'NEW'},
        _ => taken,
      };
      if (method == 'session/load') {
        update(<String, Object?>{
          'sessionUpdate': 'agent_message_chunk',
          'content': <String, Object?>{'type': 'text', 'text': 'said before'},
        });
      }
      scheduleMicrotask(
        () => channel.say(<String, Object?>{
          'jsonrpc': '2.0',
          'id': id,
          if (result != null)
            'result': result
          else
            'error': <String, Object?>{'code': -32002, 'message': 'gone'},
        }),
      );
    };
    await again.start();
    return again;
  }

  test('takes up a conversation by resuming it, where it can', () async {
    final again = await resuming(<String, Object?>{
      'loadSession': true,
      'sessionCapabilities': <String, Object?>{'resume': <String, Object?>{}},
    });
    expect(
      channel.calls('session/resume').single['params'],
      containsPair('sessionId', 'OLD'),
    );
    expect(channel.calls('session/new'), isEmpty);
    expect(again.resumed, isTrue);
    expect(again.conversationId, 'OLD');
    await again.close();
  });

  test('takes up a conversation by loading it, not telling it again', () async {
    final again = await resuming(<String, Object?>{'loadSession': true});
    expect(channel.calls('session/load'), hasLength(1));
    expect(again.resumed, isTrue);
    expect(events.whereType<AgentText>(), isEmpty);
    await again.close();
  });

  test('begins anew when the conversation cannot be taken up', () async {
    final again = await resuming(<String, Object?>{
      'loadSession': true,
    }, taken: null);
    expect(again.resumed, isFalse);
    expect(again.conversationId, 'NEW');
    await again.close();
  });

  test('tells its answer, thoughts and tools as they come', () async {
    play(
      during: (_) {
        update(<String, Object?>{
          'sessionUpdate': 'agent_thought_chunk',
          'content': <String, Object?>{'type': 'text', 'text': 'Hm.'},
        });
        update(<String, Object?>{
          'sessionUpdate': 'tool_call',
          'toolCallId': 'T1',
          'title': 'read',
          'kind': 'read',
          'status': 'pending',
        });
        update(<String, Object?>{
          'sessionUpdate': 'tool_call_update',
          'toolCallId': 'T1',
          'status': 'completed',
          'rawInput': <String, Object?>{'filePath': '/work/a.txt'},
        });
        update(<String, Object?>{
          'sessionUpdate': 'agent_message_chunk',
          'content': <String, Object?>{'type': 'text', 'text': 'It is '},
        });
        update(<String, Object?>{
          'sessionUpdate': 'agent_message_chunk',
          'content': <String, Object?>{'type': 'text', 'text': r'$x^2$.'},
        });
        update(<String, Object?>{'sessionUpdate': 'usage_update', 'used': 10});
      },
    );
    await session.start();
    await session.ask('What is it?', context: 'The page open is A.');
    final prompt = channel.calls('session/prompt').single['params']! as Map;
    expect(prompt['prompt'], <Object?>[
      <String, Object?>{'type': 'text', 'text': 'The page open is A.'},
      <String, Object?>{'type': 'text', 'text': 'What is it?'},
    ]);
    final transcript = events.fold(const Transcript(), (t, e) => t.told(e));
    expect(transcript.items, hasLength(3));
    expect((transcript.items[0] as ChatThinking).text, 'Hm.');
    final tool = (transcript.items[1] as ChatTool).call;
    expect(tool.title, 'read');
    expect(tool.kind, ToolKind.read);
    expect(tool.status, ToolStatus.done);
    expect(tool.detail, '/work/a.txt');
    expect((transcript.items[2] as ChatAnswer).text, r'It is $x^2$.');
    expect(events.last, isA<AgentDone>());
    expect((events.last as AgentDone).reason, StopReason.answered);
  });

  test('asks leave, and is answered with the choice made', () async {
    play(
      during: (_) => channel.say(<String, Object?>{
        'jsonrpc': '2.0',
        'id': 'P7',
        'method': 'session/request_permission',
        'params': <String, Object?>{
          'sessionId': 'S1',
          'toolCall': <String, Object?>{
            'toolCallId': 'T2',
            'title': 'bash',
            'kind': 'execute',
            'rawInput': <String, Object?>{'command': 'rm -r /'},
          },
          'options': <Object?>[
            <String, Object?>{
              'optionId': 'yes',
              'name': 'Allow',
              'kind': 'allow_once',
            },
            <String, Object?>{
              'optionId': 'never',
              'name': 'Reject always',
              'kind': 'reject_always',
            },
          ],
        },
      }),
    );
    await session.start();
    final asking = session.ask('Clean up.');
    await settle();
    final request = events.whereType<AgentAsks>().single.request;
    expect(request.tool.detail, 'rm -r /');
    expect(request.tool.kind, ToolKind.execute);
    expect(request.choices.map((choice) => choice.kind), <PermissionKind>[
      PermissionKind.allowOnce,
      PermissionKind.rejectAlways,
    ]);
    session.answer(request, 'never');
    expect(channel.sent.last, <String, Object?>{
      'jsonrpc': '2.0',
      'id': 'P7',
      'result': <String, Object?>{
        'outcome': <String, Object?>{
          'outcome': 'selected',
          'optionId': 'never',
        },
      },
    });
    await asking;
  });

  test('stopped, tells what waits for leave it was cancelled', () async {
    play(
      during: (_) => channel.say(<String, Object?>{
        'jsonrpc': '2.0',
        'id': 9,
        'method': 'session/request_permission',
        'params': <String, Object?>{
          'sessionId': 'S1',
          'toolCall': <String, Object?>{'toolCallId': 'T3', 'title': 'edit'},
          'options': <Object?>[],
        },
      }),
      prompt: const <String, Object?>{'stopReason': 'cancelled'},
    );
    await session.start();
    final asking = session.ask('Go.');
    await settle();
    session.stop();
    final cancelledAt = channel.sent.indexWhere(
      (message) => message['method'] == 'session/cancel',
    );
    expect(cancelledAt, greaterThan(0));
    expect(channel.sent[cancelledAt - 1], <String, Object?>{
      'jsonrpc': '2.0',
      'id': 9,
      'result': <String, Object?>{
        'outcome': <String, Object?>{'outcome': 'cancelled'},
      },
    });
    await asking;
    expect((events.last as AgentDone).reason, StopReason.stopped);
    final transcript = events.fold(const Transcript(), (t, e) => t.told(e));
    expect(transcript.open, isEmpty);
  });

  test('an option chosen is set, and told', () async {
    play();
    await session.start();
    await session.choose('model', 'a/two');
    final set = channel.calls('session/set_config_option').single;
    expect(set['params'], <String, Object?>{
      'sessionId': 'S1',
      'configId': 'model',
      'value': 'a/two',
    });
    expect(
      events.whereType<AgentOptions>().last.options.single.valueName,
      'Two',
    );
  });

  test('a call it does not offer is answered with an error', () async {
    play();
    await session.start();
    channel.say(<String, Object?>{
      'jsonrpc': '2.0',
      'id': 4,
      'method': 'fs/read_text_file',
      'params': <String, Object?>{'path': '/etc/passwd'},
    });
    await settle();
    expect((channel.sent.last['error']! as Map)['code'], -32601);
  });

  test('asking to be signed in says how', () async {
    channel.onSent = (message) {
      final id = message['id'];
      scheduleMicrotask(
        () => channel.say(switch (message['method']) {
          'initialize' => <String, Object?>{
            'jsonrpc': '2.0',
            'id': id,
            'result': <String, Object?>{
              'authMethods': <Object?>[
                <String, Object?>{
                  'id': 'login',
                  'name': 'Login',
                  'description': 'Run `agent auth login` in the terminal',
                },
              ],
            },
          },
          _ => <String, Object?>{
            'jsonrpc': '2.0',
            'id': id,
            'error': <String, Object?>{
              'code': -32000,
              'message': 'Authentication required',
            },
          },
        }),
      );
    };
    await expectLater(
      session.start(),
      throwsA(
        isA<AgentUnavailable>().having(
          (error) => error.message,
          'message',
          'Agent asks to be signed in first. '
              'Run `agent auth login` in the terminal',
        ),
      ),
    );
  });

  test('stopping running in a turn ends it, and says why', () async {
    play(during: (_) {});
    channel.onSent = (message) {
      if (message['method'] == 'session/prompt') return;
      final id = message['id'];
      if (id == null) return;
      scheduleMicrotask(
        () => channel.say(<String, Object?>{
          'jsonrpc': '2.0',
          'id': id,
          'result': message['method'] == 'session/new'
              ? <String, Object?>{'sessionId': 'S1'}
              : <String, Object?>{},
        }),
      );
    };
    await session.start();
    channel.said = 'panic: out of memory';
    final asking = session.ask('Go.');
    await settle();
    await channel.stopRunning();
    await asking;
    expect(
      events.whereType<AgentFailed>().single.message,
      'Agent stopped running:\npanic: out of memory',
    );
    expect((events.last as AgentDone).reason, StopReason.failed);
  });
}
