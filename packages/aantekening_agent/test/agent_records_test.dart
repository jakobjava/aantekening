import 'dart:convert';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:test/test.dart';

void main() {
  String line(Map<String, Object?> entry) => jsonEncode(entry);

  test("Claude Code's record is read as the chat shows it", () {
    final jsonl = <String>[
      line(<String, Object?>{'type': 'session-owner'}),
      line(<String, Object?>{
        'type': 'user',
        'message': <String, Object?>{
          'role': 'user',
          'content': <Object?>[
            <String, Object?>{
              'type': 'text',
              'text': '[aantekening: the page open is “Golven”.]',
            },
            <String, Object?>{'type': 'text', 'text': 'Summarise this'},
          ],
        },
      }),
      line(<String, Object?>{
        'type': 'assistant',
        'message': <String, Object?>{
          'content': <Object?>[
            <String, Object?>{'type': 'thinking', 'thinking': 'Reading'},
            <String, Object?>{
              'type': 'tool_use',
              'id': 't1',
              'name': 'mcp__aantekening__read_notes',
              'input': <String, Object?>{'id': 'p1'},
            },
          ],
        },
      }),
      line(<String, Object?>{
        'type': 'user',
        'message': <String, Object?>{
          'content': <Object?>[
            <String, Object?>{'type': 'tool_result', 'content': 'a page'},
          ],
        },
      }),
      line(<String, Object?>{
        'type': 'user',
        'isMeta': true,
        'message': <String, Object?>{'content': 'Caveat: …'},
      }),
      line(<String, Object?>{
        'type': 'assistant',
        'message': <String, Object?>{
          'content': <Object?>[
            <String, Object?>{'type': 'text', 'text': 'Waves *stand*.'},
          ],
        },
      }),
      line(<String, Object?>{
        'type': 'user',
        'message': <String, Object?>{'content': 'And shorter?'},
      }),
      'not json',
    ].join('\n');
    final items = claudeCodeRecord(jsonl);
    expect(items.map((item) => item.runtimeType), <Type>[
      ChatPrompt,
      ChatThinking,
      ChatTool,
      ChatAnswer,
      ChatPrompt,
    ]);
    expect((items.first as ChatPrompt).text, 'Summarise this');
    expect((items[2] as ChatTool).call.title, 'read notes');
    expect((items.last as ChatPrompt).text, 'And shorter?');
  });

  test('a chat continued elsewhere gains what was said after it', () {
    const kept = Transcript(<ChatItem>[
      ChatPrompt('One'),
      ChatAnswer('First'),
      ChatProblem('a problem only the app saw'),
    ]);
    final record = <ChatItem>[
      const ChatPrompt('One'),
      const ChatAnswer('First'),
      const ChatPrompt('Two'),
      const ChatAnswer('Second'),
    ];
    final both = continued(kept, record);
    expect(both.items, hasLength(5));
    expect((both.items[3] as ChatPrompt).text, 'Two');
    expect(continued(kept, record.take(2).toList()), same(kept));
  });

  test("opencode's export is read, as far as it is understood", () {
    final items = opencodeRecord(<String, Object?>{
      'info': <String, Object?>{'id': 'ses_1'},
      'messages': <Object?>[
        <String, Object?>{
          'info': <String, Object?>{'role': 'user'},
          'parts': <Object?>[
            <String, Object?>{'type': 'text', 'text': 'Hello'},
          ],
        },
        <String, Object?>{
          'info': <String, Object?>{'role': 'assistant'},
          'parts': <Object?>[
            <String, Object?>{'type': 'reasoning', 'text': 'Hm'},
            <String, Object?>{
              'type': 'tool',
              'tool': 'aantekening_read_notes',
              'callID': 'c',
              'state': <String, Object?>{'status': 'completed'},
            },
            <String, Object?>{'type': 'text', 'text': 'Hi'},
          ],
        },
        <String, Object?>{'type': 'model-switch'},
      ],
    });
    expect(items.map((item) => item.runtimeType), <Type>[
      ChatPrompt,
      ChatThinking,
      ChatTool,
      ChatAnswer,
    ]);
  });

  test('where Claude Code keeps a conversation', () {
    expect(
      claudeCodeRecordPath(
        '/home/a/.claude',
        '/home/a/.local/share/dev.aantekening.aantekening/chat',
        'abc',
      ),
      '/home/a/.claude/projects/-home-a--local-share-dev-aantekening-'
      'aantekening-chat/abc.jsonl',
    );
  });
}
