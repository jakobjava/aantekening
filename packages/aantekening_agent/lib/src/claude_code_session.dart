/// Claude Code, run as its SDK runs it: printing, its input and output each
/// JSON, one message to a line, and its requests for leave sent to the
/// program that runs it to answer.
library;

import 'dart:async';
import 'dart:convert';

import 'agent_event.dart';
import 'agent_session.dart';
import 'tool_detail.dart';

/// A conversation with Claude Code, over its stream of JSON.
///
/// Its answer comes as it is written (`--include-partial-messages`); the
/// tools it calls come whole, and their results after them. What it would
/// ask a person in a terminal for leave to do it asks here
/// (`--permission-prompt-tool stdio`).
final class ClaudeCodeSession extends AgentSession {
  ClaudeCodeSession(super.channel, {String? resume, this.effort})
    : _resume = resume,
      _sessionId = resume ?? '';

  /// The conversation it was started to take up.
  final String? _resume;

  /// The effort it was started with; its own default if null.
  final String? effort;

  /// What the effort it was started with is shown as, when it is its own.
  static const String defaultEffort = 'default';

  static const String name = 'Claude Code';

  /// How long it may take to start before it is given up on.
  static const Duration _starting = Duration(seconds: 60);

  StreamSubscription<String>? _reading;
  int _nextRequest = 0;
  final Map<String, Completer<Map<String, Object?>>> _waiting =
      <String, Completer<Map<String, Object?>>>{};

  /// The requests for leave not yet answered, by their id, with the input
  /// of the tool asked for and what it offers to allow from now on.
  final Map<String, ({Object? input, Object? suggestions})> _asking =
      <String, ({Object? input, Object? suggestions})>{};
  final Map<String, ToolCall> _tools = <String, ToolCall>{};
  Completer<void>? _turn;
  String _sessionId;

  @override
  String? get conversationId => _sessionId.isEmpty ? null : _sessionId;

  @override
  bool get resumed => _resume != null && _sessionId == _resume;
  bool _stopping = false;
  bool _ended = false;

  @override
  bool get ended => _ended;
  bool _closing = false;
  List<AgentOption> _options = const <AgentOption>[];

  @override
  Future<void> start() async {
    _reading = channel.lines.listen(_read, onDone: _stopped);
    final Map<String, Object?> hello;
    try {
      hello = await _control(<String, Object?>{'subtype': 'initialize'})
          .timeout(
            _starting,
            onTimeout: () =>
                throw const AgentUnavailable('$name did not answer.'),
          );
    } on _ControlError catch (error) {
      throw AgentUnavailable('$name could not start: ${error.message}');
    }
    final models = <({String value, String name})>[
      for (final model in hello['models'] as List<Object?>? ?? const [])
        if (model case {
          'value': final String value,
          'displayName': final String name,
        })
          (value: value, name: name),
    ];
    final efforts = <String>{
      for (final model in hello['models'] as List<Object?>? ?? const [])
        if (model case {'supportedEffortLevels': final List<Object?> levels})
          for (final level in levels)
            if (level is String) level,
    };
    _options = <AgentOption>[
      if (models.isNotEmpty)
        AgentOption(
          id: 'model',
          name: 'Model',
          value: models.first.value,
          choices: models,
        ),
      if (efforts.isNotEmpty)
        AgentOption(
          id: 'effort',
          name: 'Effort',
          value: effort ?? defaultEffort,
          atStart: true,
          choices: <({String value, String name})>[
            (value: defaultEffort, name: 'Default'),
            for (final level in efforts) (value: level, name: _named(level)),
          ],
        ),
    ];
    if (_options.isNotEmpty) tell(AgentOptions(_options));
  }

  /// [level] as it is shown: xhigh as "Extra high".
  static String _named(String level) => switch (level) {
    'xhigh' => 'Extra high',
    _ => level.isEmpty ? level : level[0].toUpperCase() + level.substring(1),
  };

  @override
  Future<void> ask(String text, {String? context}) async {
    if (_turn != null) throw StateError('Asked while it was answering');
    if (_ended) {
      tell(const AgentDone(StopReason.failed));
      return;
    }
    final turn = _turn = Completer<void>();
    _send(<String, Object?>{
      'type': 'user',
      'message': <String, Object?>{
        'role': 'user',
        'content': <Map<String, Object?>>[
          if (context != null)
            <String, Object?>{'type': 'text', 'text': context},
          <String, Object?>{'type': 'text', 'text': text},
        ],
      },
      'parent_tool_use_id': null,
      'session_id': _sessionId,
    });
    await turn.future;
  }

  @override
  void stop() {
    if (_turn == null || _ended) return;
    _stopping = true;
    for (final id in _asking.keys.toList()) {
      _allow(id, null);
    }
    unawaited(
      _control(<String, Object?>{'subtype': 'interrupt'})
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }

  @override
  void answer(PermissionRequest request, String? choice) =>
      _allow(request.id, choice);

  /// Answers the request [id]: [choice] `allow`, `always` or `deny`; null,
  /// stopped before it was.
  void _allow(String id, String? choice) {
    final asked = _asking.remove(id);
    if (asked == null) return;
    final suggestions = asked.suggestions;
    _send(<String, Object?>{
      'type': 'control_response',
      'response': <String, Object?>{
        'subtype': 'success',
        'request_id': id,
        'response': switch (choice) {
          'allow' || 'always' => <String, Object?>{
            'behavior': 'allow',
            'updatedInput': asked.input,
            if (choice == 'always' && suggestions is List<Object?>)
              'updatedPermissions': suggestions,
          },
          null => const <String, Object?>{
            'behavior': 'deny',
            'message': 'The person stopped this.',
            'interrupt': true,
          },
          _ => const <String, Object?>{
            'behavior': 'deny',
            'message': 'The person did not allow this.',
          },
        },
      },
    });
  }

  @override
  Future<void> choose(String id, String value) async {
    if (id != 'model') return;
    await _control(<String, Object?>{'subtype': 'set_model', 'model': value});
    _options = <AgentOption>[
      for (final option in _options)
        option.id == id ? option.withValue(value) : option,
    ];
    tell(AgentOptions(_options));
  }

  @override
  Future<void> close() async {
    _closing = true;
    await _reading?.cancel();
    _endWaiting();
    await super.close();
  }

  // ── Messages ──────────────────────────────────────────────────────────

  Future<Map<String, Object?>> _control(Map<String, Object?> request) {
    if (_ended) {
      return Future<Map<String, Object?>>.error(
        AgentUnavailable(stoppedRunning(name, channel.said)),
      );
    }
    final id = 'aantekening-${_nextRequest++}';
    final answered = _waiting[id] = Completer<Map<String, Object?>>();
    _send(<String, Object?>{
      'type': 'control_request',
      'request_id': id,
      'request': request,
    });
    return answered.future;
  }

  void _send(Map<String, Object?> message) => channel.send(jsonEncode(message));

  void _read(String line) {
    final Object? message;
    try {
      message = jsonDecode(line);
    } on FormatException {
      return;
    }
    if (message is! Map<String, Object?>) return;
    switch (message['type']) {
      case 'system' when message['subtype'] == 'init':
        _sessionId = message['session_id'] as String? ?? _sessionId;
      case 'stream_event' when message['parent_tool_use_id'] == null:
        _streamed(message['event']);
      case 'assistant' when message['parent_tool_use_id'] == null:
        _called(message['message']);
      case 'user' when message['parent_tool_use_id'] == null:
        _results(message['message']);
      case 'control_request':
        _asked(message);
      case 'control_response':
        _answered(message['response']);
      case 'result':
        _turnEnded(message);
    }
  }

  void _streamed(Object? event) {
    if (event case {
      'type': 'content_block_delta',
      'delta': final Map<String, Object?> delta,
    }) {
      switch (delta) {
        case {'type': 'text_delta', 'text': final String text}:
          tell(AgentText(text));
        case {'type': 'thinking_delta', 'thinking': final String text}
            when text.isNotEmpty:
          tell(AgentThought(text));
      }
    }
  }

  /// The tools called in [message], one of its own.
  void _called(Object? message) {
    if (message is! Map<String, Object?>) return;
    for (final block in message['content'] as List<Object?>? ?? const []) {
      if (block case {
        'type': 'tool_use',
        'id': final String id,
        'name': final String tool,
      }) {
        final input = (block as Map<String, Object?>)['input'];
        tell(
          AgentTool(
            _tools[id] = ToolCall(
              id: id,
              title: toolTitle(tool),
              kind: claudeToolKind(tool),
              status: ToolStatus.running,
              detail: toolDetail(input),
            ),
          ),
        );
      }
    }
  }

  /// What the tools called came to, as [message] gives it back.
  void _results(Object? message) {
    if (message is! Map<String, Object?>) return;
    final content = message['content'];
    if (content is! List<Object?>) return;
    for (final block in content) {
      if (block case {'type': 'tool_result', 'tool_use_id': final String id}) {
        final known = _tools[id];
        if (known == null) continue;
        final failed = (block as Map<String, Object?>)['is_error'] == true;
        tell(
          AgentTool(
            _tools[id] = known.copyWith(
              status: failed ? ToolStatus.failed : ToolStatus.done,
            ),
          ),
        );
      }
    }
  }

  void _asked(Map<String, Object?> message) {
    final id = message['request_id'];
    final request = message['request'];
    if (id is! String || request is! Map<String, Object?>) return;
    if (request['subtype'] != 'can_use_tool') {
      _send(<String, Object?>{
        'type': 'control_response',
        'response': <String, Object?>{
          'subtype': 'error',
          'request_id': id,
          'error': 'aantekening does not answer ${request['subtype']}',
        },
      });
      return;
    }
    final name = request['tool_name'] as String? ?? 'A tool';
    final input = request['input'];
    final toolId = request['tool_use_id'] as String? ?? id;
    final tool =
        (_tools[toolId] ??
                ToolCall(
                  id: toolId,
                  title: toolTitle(name),
                  kind: claudeToolKind(name),
                  detail: toolDetail(input),
                ))
            .copyWith(status: ToolStatus.waiting);
    final suggestions = request['permission_suggestions'];
    _asking[id] = (input: input, suggestions: suggestions);
    tell(AgentTool(_tools[toolId] = tool));
    tell(
      AgentAsks(
        PermissionRequest(
          id: id,
          tool: tool,
          choices: <PermissionChoice>[
            const PermissionChoice(
              id: 'allow',
              label: 'Allow',
              kind: PermissionKind.allowOnce,
            ),
            if (suggestions is List<Object?> && suggestions.isNotEmpty)
              const PermissionChoice(
                id: 'always',
                label: 'Always allow',
                kind: PermissionKind.allowAlways,
              ),
            const PermissionChoice(
              id: 'deny',
              label: 'Deny',
              kind: PermissionKind.rejectOnce,
            ),
          ],
        ),
      ),
    );
  }

  void _answered(Object? response) {
    if (response is! Map<String, Object?>) return;
    final waiting = _waiting.remove(response['request_id']);
    if (waiting == null) return;
    if (response['subtype'] == 'error') {
      waiting.completeError(
        _ControlError(response['error'] as String? ?? 'It went wrong.'),
      );
    } else {
      final answer = response['response'];
      waiting.complete(
        answer is Map<String, Object?> ? answer : const <String, Object?>{},
      );
    }
  }

  void _turnEnded(Map<String, Object?> result) {
    final stopped = _stopping;
    _stopping = false;
    _asking.clear();
    final StopReason reason;
    if (stopped) {
      reason = StopReason.stopped;
    } else if (result['is_error'] == true) {
      final said = result['result'];
      tell(
        AgentFailed(
          said is String && said.isNotEmpty
              ? said
              : '$name stopped: ${result['subtype']}.',
        ),
      );
      reason = StopReason.failed;
    } else {
      reason = switch (result['stop_reason']) {
        'max_tokens' => StopReason.tooLong,
        'refusal' => StopReason.refused,
        _ => StopReason.answered,
      };
    }
    tell(AgentDone(reason));
    final turn = _turn;
    _turn = null;
    turn?.complete();
  }

  /// It stopped running: what waits for it is told so, and so is the
  /// person, unless it was let go of.
  void _stopped() {
    _ended = true;
    _endWaiting();
    if (_closing) return;
    tell(AgentFailed(stoppedRunning(name, channel.said)));
    if (_turn != null) tell(const AgentDone(StopReason.failed));
    final turn = _turn;
    _turn = null;
    turn?.complete();
  }

  void _endWaiting() {
    final waiting = _waiting.values.toList();
    _waiting.clear();
    for (final completer in waiting) {
      completer.completeError(
        AgentUnavailable(stoppedRunning(name, channel.said)),
      );
    }
    if (_closing) {
      final turn = _turn;
      _turn = null;
      turn?.complete();
    }
  }
}

/// What a tool of Claude Code's is called, to be shown: a tool of a server
/// without the server's prefix, its words apart.
String toolTitle(String tool) {
  if (!tool.startsWith('mcp__')) return tool;
  final parts = tool.split('__');
  return (parts.length >= 3 ? parts.sublist(2).join('__') : tool).replaceAll(
    '_',
    ' ',
  );
}

/// What kind of tool of Claude Code's [tool] is.
ToolKind claudeToolKind(String tool) => switch (tool) {
  'Read' => ToolKind.read,
  'Write' || 'Edit' || 'MultiEdit' || 'NotebookEdit' => ToolKind.edit,
  'Bash' || 'PowerShell' => ToolKind.execute,
  'Grep' || 'Glob' || 'WebSearch' || 'ToolSearch' => ToolKind.search,
  'WebFetch' => ToolKind.fetch,
  _ => ToolKind.other,
};

/// An error Claude Code answered a request of the program's with.
final class _ControlError implements Exception {
  const _ControlError(this.message);

  final String message;

  @override
  String toString() => message;
}
