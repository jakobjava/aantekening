/// An agent that speaks the Agent Client Protocol — opencode, and others
/// in time: JSON-RPC 2.0, one message to a line, the client asking and the
/// agent telling of its work as it goes.
library;

import 'dart:async';
import 'dart:convert';

import 'agent_event.dart';
import 'agent_kind.dart';
import 'agent_session.dart';
import 'tool_detail.dart';

/// A conversation with an agent over the Agent Client Protocol.
///
/// The client offers the agent nothing of its own — no files read or
/// written for it, no terminals — so the agent does that work itself, as
/// it does in a terminal; and asks leave as it is set to.
final class AcpSession extends AgentSession {
  AcpSession(
    super.channel, {
    required this.name,
    required this.workingDirectory,
    this.mcpServers = const <McpServerLaunch>[],
    this.resume,
  });

  /// The conversation to take up again; a new one if null, or if the
  /// agent cannot.
  final String? resume;

  /// What the agent is called, in what is told of it.
  final String name;

  /// The folder it works in.
  final String workingDirectory;

  /// The servers of tools it is given, beside its own.
  final List<McpServerLaunch> mcpServers;

  /// The version of the protocol spoken.
  static const int protocolVersion = 1;

  /// How long it may take to start before it is given up on.
  static const Duration _starting = Duration(seconds: 60);

  StreamSubscription<String>? _reading;
  int _nextId = 0;
  final Map<int, Completer<Map<String, Object?>>> _waiting =
      <int, Completer<Map<String, Object?>>>{};

  /// The requests for leave not yet answered, by their own id, with the id
  /// of the agent's call they answer.
  final Map<String, Object> _asking = <String, Object>{};
  final Map<String, ToolCall> _tools = <String, ToolCall>{};
  String? _session;
  bool _resumed = false;

  /// While a conversation taken up is told again, as session/load does:
  /// what it tells is shown already, from what the app kept.
  bool _replaying = false;

  @override
  String? get conversationId => _session;

  @override
  bool get resumed => _resumed;
  List<AgentOption> _options = const <AgentOption>[];

  /// How to sign in, as the agent says, for when it asks to be.
  String? _signIn;
  bool _ended = false;

  @override
  bool get ended => _ended;
  bool _closing = false;

  @override
  Future<void> start() async {
    _reading = channel.lines.listen(_read, onDone: _stopped);
    try {
      await _begin().timeout(
        _starting,
        onTimeout: () => throw AgentUnavailable('$name did not answer.'),
      );
    } on _RpcError catch (error) {
      throw AgentUnavailable(
        error.needsSignIn
            ? '$name asks to be signed in first. ${_signIn ?? ''}'.trim()
            : '$name could not start: ${error.message}',
      );
    }
  }

  Future<void> _begin() async {
    final hello = await _call('initialize', <String, Object?>{
      'protocolVersion': protocolVersion,
      'clientCapabilities': <String, Object?>{
        'fs': <String, Object?>{'readTextFile': false, 'writeTextFile': false},
        'terminal': false,
      },
      'clientInfo': <String, Object?>{'name': 'aantekening'},
    });
    _signIn = switch (hello['authMethods']) {
      [{'description': final String how}, ...] => how,
      _ => null,
    };
    final servers = <Map<String, Object?>>[
      for (final server in mcpServers)
        <String, Object?>{
          'name': server.name,
          'command': server.command,
          'args': server.arguments,
          'env': const <Object?>[],
        },
    ];
    if (resume case final resume?) {
      final can = hello['agentCapabilities'];
      final method = switch (can) {
        {'sessionCapabilities': {'resume': final Object _}} => 'session/resume',
        {'loadSession': true} => 'session/load',
        _ => null,
      };
      if (method != null) {
        _replaying = method == 'session/load';
        try {
          final taken = await _call(method, <String, Object?>{
            'sessionId': resume,
            'cwd': workingDirectory,
            'mcpServers': servers,
          });
          _session = resume;
          _resumed = true;
          _readOptions(taken['configOptions']);
          return;
        } on _RpcError {
          // Begun anew, below.
        } finally {
          _replaying = false;
        }
      }
    }
    final made = await _call('session/new', <String, Object?>{
      'cwd': workingDirectory,
      'mcpServers': servers,
    });
    final session = made['sessionId'];
    if (session is! String) {
      throw AgentUnavailable('$name did not begin a conversation.');
    }
    _session = session;
    _readOptions(made['configOptions']);
  }

  @override
  Future<void> ask(String text, {String? context}) async {
    final session = _session;
    if (session == null) throw StateError('Asked before it started');
    try {
      final result = await _call('session/prompt', <String, Object?>{
        'sessionId': session,
        'prompt': <Map<String, Object?>>[
          if (context != null)
            <String, Object?>{'type': 'text', 'text': context},
          <String, Object?>{'type': 'text', 'text': text},
        ],
      });
      tell(AgentDone(_reasonOf(result['stopReason'])));
    } on _RpcError catch (error) {
      tell(AgentFailed(error.message));
      tell(const AgentDone(StopReason.failed));
    } on AgentUnavailable {
      // That it stopped running is told as it does.
      tell(const AgentDone(StopReason.failed));
    }
  }

  static StopReason _reasonOf(Object? reason) => switch (reason) {
    'cancelled' => StopReason.stopped,
    'max_tokens' || 'max_turn_requests' => StopReason.tooLong,
    'refusal' => StopReason.refused,
    _ => StopReason.answered,
  };

  @override
  void stop() {
    final session = _session;
    if (session == null || _ended) return;
    // What it waits to be told is told it was stopped, as the protocol has
    // it, before it hears it is to stop.
    for (final call in _asking.values) {
      _respond(call, _cancelled);
    }
    _asking.clear();
    _send(<String, Object?>{
      'jsonrpc': '2.0',
      'method': 'session/cancel',
      'params': <String, Object?>{'sessionId': session},
    });
  }

  static const Map<String, Object?> _cancelled = <String, Object?>{
    'outcome': <String, Object?>{'outcome': 'cancelled'},
  };

  @override
  void answer(PermissionRequest request, String? choice) {
    final call = _asking.remove(request.id);
    if (call == null) return;
    _respond(
      call,
      choice == null
          ? _cancelled
          : <String, Object?>{
              'outcome': <String, Object?>{
                'outcome': 'selected',
                'optionId': choice,
              },
            },
    );
  }

  @override
  Future<void> choose(String id, String value) async {
    final session = _session;
    if (session == null) return;
    final result = await _call('session/set_config_option', <String, Object?>{
      'sessionId': session,
      'configId': id,
      'value': value,
    });
    if (result['configOptions'] != null) {
      _readOptions(result['configOptions']);
    } else {
      _options = <AgentOption>[
        for (final option in _options)
          option.id == id ? option.withValue(value) : option,
      ];
      tell(AgentOptions(_options));
    }
  }

  @override
  Future<void> close() async {
    _closing = true;
    await _reading?.cancel();
    _endWaiting();
    await super.close();
  }

  // ── Messages ──────────────────────────────────────────────────────────

  Future<Map<String, Object?>> _call(
    String method,
    Map<String, Object?> params,
  ) {
    if (_ended) {
      return Future<Map<String, Object?>>.error(
        AgentUnavailable(stoppedRunning(name, channel.said)),
      );
    }
    final id = _nextId++;
    final answered = _waiting[id] = Completer<Map<String, Object?>>();
    _send(<String, Object?>{
      'jsonrpc': '2.0',
      'id': id,
      'method': method,
      'params': params,
    });
    return answered.future;
  }

  void _respond(Object id, Map<String, Object?> result) =>
      _send(<String, Object?>{'jsonrpc': '2.0', 'id': id, 'result': result});

  void _send(Map<String, Object?> message) => channel.send(jsonEncode(message));

  void _read(String line) {
    final Object? message;
    try {
      message = jsonDecode(line);
    } on FormatException {
      return;
    }
    if (message is! Map<String, Object?>) return;
    final id = message['id'];
    final method = message['method'];
    final params = message['params'];
    if (method is String) {
      final asked = params is Map<String, Object?>
          ? params
          : const <String, Object?>{};
      if (id != null) {
        _request(id, method, asked);
      } else if (method == 'session/update') {
        _update(asked['update']);
      }
      return;
    }
    if (id is! int) return;
    final waiting = _waiting.remove(id);
    if (waiting == null) return;
    final error = message['error'];
    if (error is Map<String, Object?>) {
      waiting.completeError(
        _RpcError(
          error['code'] as int? ?? 0,
          (error['message'] as String?) ?? 'It went wrong.',
        ),
      );
    } else {
      final result = message['result'];
      waiting.complete(
        result is Map<String, Object?> ? result : const <String, Object?>{},
      );
    }
  }

  void _request(Object id, String method, Map<String, Object?> params) {
    if (method != 'session/request_permission') {
      _send(<String, Object?>{
        'jsonrpc': '2.0',
        'id': id,
        'error': <String, Object?>{
          'code': -32601,
          'message': 'aantekening does not offer $method',
        },
      });
      return;
    }
    final raw = params['toolCall'];
    final tool = raw is Map<String, Object?>
        ? _tool(raw)
        : const ToolCall(id: '', title: 'A tool');
    final request = PermissionRequest(
      id: 'acp-$id',
      tool: tool,
      choices: <PermissionChoice>[
        for (final option in params['options'] as List<Object?>? ?? const [])
          if (option case {
            'optionId': final String optionId,
            'name': final String label,
            'kind': final String kind,
          })
            PermissionChoice(
              id: optionId,
              label: label,
              kind: switch (kind) {
                'allow_always' => PermissionKind.allowAlways,
                'reject_once' => PermissionKind.rejectOnce,
                'reject_always' => PermissionKind.rejectAlways,
                _ => PermissionKind.allowOnce,
              },
            ),
      ],
    );
    _asking[request.id] = id;
    tell(AgentAsks(request));
  }

  void _update(Object? update) {
    if (update is! Map<String, Object?>) return;
    final kind = update['sessionUpdate'];
    // A conversation taken up is told again; what it says was kept.
    if (_replaying && kind != 'config_option_update') return;
    switch (kind) {
      case 'agent_message_chunk':
        if (_textOf(update['content']) case final text?) tell(AgentText(text));
      case 'agent_thought_chunk':
        if (_textOf(update['content']) case final text?) {
          tell(AgentThought(text));
        }
      case 'tool_call' || 'tool_call_update':
        tell(AgentTool(_tool(update)));
      case 'config_option_update':
        _readOptions(update['configOptions']);
    }
  }

  static String? _textOf(Object? content) => switch (content) {
    {'type': 'text', 'text': final String text} => text,
    _ => null,
  };

  /// The call [raw] tells of, with what was told of it before.
  ToolCall _tool(Map<String, Object?> raw) {
    final id = raw['toolCallId'] as String? ?? '';
    final title = raw['title'] as String?;
    final kind = _kinds[raw['kind']];
    final status = _statuses[raw['status']];
    final detail = _detailOf(raw);
    final known = _tools[id];
    return _tools[id] = known == null
        ? ToolCall(
            id: id,
            title: title ?? 'A tool',
            kind: kind ?? ToolKind.other,
            status: status ?? ToolStatus.waiting,
            detail: detail,
          )
        : known.copyWith(
            title: title,
            kind: kind,
            status: status,
            detail: detail,
          );
  }

  static String? _detailOf(Map<String, Object?> raw) {
    final told = toolDetail(raw['rawInput']);
    if (told != null) return told;
    return switch (raw['locations']) {
      [{'path': final String path}, ...] => oneLine(path),
      _ => null,
    };
  }

  static const Map<String, ToolKind> _kinds = <String, ToolKind>{
    'read': ToolKind.read,
    'edit': ToolKind.edit,
    'delete': ToolKind.delete,
    'move': ToolKind.move,
    'search': ToolKind.search,
    'execute': ToolKind.execute,
    'think': ToolKind.think,
    'fetch': ToolKind.fetch,
  };

  static const Map<String, ToolStatus> _statuses = <String, ToolStatus>{
    'pending': ToolStatus.waiting,
    'in_progress': ToolStatus.running,
    'completed': ToolStatus.done,
    'failed': ToolStatus.failed,
  };

  void _readOptions(Object? raw) {
    if (raw is! List<Object?>) return;
    _options = <AgentOption>[
      for (final option in raw)
        if (option case {
          'id': final String id,
          'name': final String name,
          'type': 'select',
          'currentValue': final String value,
          'options': final List<Object?> choices,
        })
          AgentOption(
            id: id,
            name: name,
            value: value,
            choices: <({String value, String name})>[
              for (final choice in choices)
                if (choice case {
                  'value': final String value,
                  'name': final String name,
                })
                  (value: value, name: name),
            ],
          ),
    ];
    tell(AgentOptions(_options));
  }

  /// It stopped running: what waits for it is told so, and so is the
  /// person, unless it was let go of.
  void _stopped() {
    _ended = true;
    _endWaiting();
    if (!_closing) tell(AgentFailed(stoppedRunning(name, channel.said)));
  }

  void _endWaiting() {
    final waiting = _waiting.values.toList();
    _waiting.clear();
    for (final completer in waiting) {
      completer.completeError(
        AgentUnavailable(stoppedRunning(name, channel.said)),
      );
    }
  }
}

/// An error an agent answered a call with.
final class _RpcError implements Exception {
  const _RpcError(this.code, this.message);

  final int code;
  final String message;

  /// Whether it asks to be signed in first, as the protocol says it does.
  bool get needsSignIn =>
      code == -32000 || message.toLowerCase().contains('auth');

  @override
  String toString() => message;
}
