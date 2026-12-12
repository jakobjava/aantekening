/// The Model Context Protocol, as much of it as a server of tools needs:
/// JSON-RPC 2.0 messages, one to a line, over standard input and output.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A tool an agent can call: what it is called, what it does, the
/// arguments it takes as a JSON Schema, and what calling it answers.
final class McpTool {
  const McpTool({
    required this.name,
    required this.title,
    required this.description,
    required this.parameters,
    required this.call,
    this.required = const <String>[],
    this.readOnly = true,
  });

  final String name;
  final String title;
  final String description;

  /// Each argument's JSON Schema, by its name.
  final Map<String, Map<String, Object?>> parameters;

  /// The arguments that must be given.
  final List<String> required;

  /// Whether it only reads, changing nothing.
  final bool readOnly;

  /// Answers a call with [arguments], in text and pictures; throws
  /// [ToolFailure] for what the agent should hear went wrong.
  final Future<List<ToolPart>> Function(Map<String, Object?> arguments) call;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'title': title,
    'description': description,
    'inputSchema': <String, Object?>{
      'type': 'object',
      'properties': parameters,
      if (required.isNotEmpty) 'required': required,
    },
    'annotations': <String, Object?>{
      'title': title,
      'readOnlyHint': readOnly,
      'destructiveHint': false,
      'idempotentHint': readOnly,
      'openWorldHint': false,
    },
  };
}

/// A part of what a tool answers: text, or a picture.
sealed class ToolPart {
  const ToolPart();

  Map<String, Object?> toJson();
}

final class TextPart extends ToolPart {
  const TextPart(this.text);

  final String text;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': 'text',
    'text': text,
  };
}

final class ImagePart extends ToolPart {
  const ImagePart(this.bytes, {this.mimeType = 'image/jpeg'});

  final Uint8List bytes;
  final String mimeType;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': 'image',
    'data': base64Encode(bytes),
    'mimeType': mimeType,
  };
}

/// What a tool tells the agent went wrong — an id that names nothing, an
/// argument missing — as its answer, rather than as a fault of the server.
final class ToolFailure implements Exception {
  const ToolFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Serves [tools] over the Model Context Protocol.
final class McpServer {
  McpServer({
    required this.name,
    required this.version,
    required List<McpTool> tools,
    this.instructions,
    IOSink? log,
  }) : tools = <String, McpTool>{for (final tool in tools) tool.name: tool},
       _log = log ?? stderr;

  final String name;
  final String version;

  /// What the client calling names itself, once it has said: `claude-code`.
  String? clientName;
  final Map<String, McpTool> tools;

  /// What the agent is told of the tools as a whole, as it starts.
  final String? instructions;

  /// Where what goes wrong in the server is written: never standard
  /// output, which carries only the protocol.
  final IOSink _log;

  /// The versions of the protocol this server speaks, the newest first.
  static const List<String> protocolVersions = <String>[
    '2025-11-25',
    '2025-06-18',
    '2025-03-26',
    '2024-11-05',
  ];

  /// Answers each line of [input] on [output], one at a time, until the
  /// input ends.
  Future<void> serve(Stream<List<int>> input, IOSink output) async {
    final lines = input.transform(utf8.decoder).transform(const LineSplitter());
    await for (final line in lines) {
      if (line.trim().isEmpty) continue;
      Object? message;
      try {
        message = jsonDecode(line);
      } on FormatException {
        output.writeln(jsonEncode(_error(null, -32700, 'Parse error')));
        await output.flush();
        continue;
      }
      final answer = await handle(message);
      if (answer == null) continue;
      output.writeln(jsonEncode(answer));
      await output.flush();
    }
  }

  /// The answer to [message], one JSON-RPC message, or null for a
  /// notification, which is answered by nothing.
  Future<Map<String, Object?>?> handle(Object? message) async {
    if (message is! Map<String, Object?>) {
      return _error(null, -32600, 'Invalid request');
    }
    final notification = !message.containsKey('id');
    final id = message['id'];
    final method = message['method'];
    if (method is! String) {
      return notification ? null : _error(id, -32600, 'Invalid request');
    }
    final params = switch (message['params']) {
      final Map<String, Object?> params => params,
      _ => const <String, Object?>{},
    };
    final Map<String, Object?>? result;
    try {
      result = switch (method) {
        'initialize' => _initialize(params),
        'ping' => const <String, Object?>{},
        'tools/list' => <String, Object?>{
          'tools': <Object?>[for (final tool in tools.values) tool.toJson()],
        },
        'tools/call' => await _call(params),
        _ => null,
      };
    } on _InvalidParams catch (invalid) {
      return notification ? null : _error(id, -32602, invalid.message);
    }
    if (notification) return null;
    if (result == null) return _error(id, -32601, 'No method $method');
    return <String, Object?>{'jsonrpc': '2.0', 'id': id, 'result': result};
  }

  Map<String, Object?> _initialize(Map<String, Object?> params) {
    if (params['clientInfo'] case {'name': final String client}) {
      clientName = client;
    }
    final asked = params['protocolVersion'];
    return <String, Object?>{
      'protocolVersion': protocolVersions.contains(asked)
          ? asked
          : protocolVersions.first,
      'capabilities': <String, Object?>{
        'tools': <String, Object?>{'listChanged': false},
      },
      'serverInfo': <String, Object?>{'name': name, 'version': version},
      'instructions': ?instructions,
    };
  }

  Future<Map<String, Object?>> _call(Map<String, Object?> params) async {
    final name = params['name'];
    final tool = tools[name];
    if (tool == null) throw _InvalidParams('No tool $name');
    final arguments = switch (params['arguments']) {
      final Map<String, Object?> arguments => arguments,
      _ => const <String, Object?>{},
    };
    try {
      return _answer(await tool.call(arguments));
    } on ToolFailure catch (failure) {
      return _answer(<ToolPart>[TextPart(failure.message)], error: true);
    } on Object catch (error, stack) {
      _log.writeln('$name failed: $error\n$stack');
      return _answer(<ToolPart>[TextPart('$name failed: $error')], error: true);
    }
  }

  static Map<String, Object?> _answer(
    List<ToolPart> parts, {
    bool error = false,
  }) => <String, Object?>{
    'content': <Object?>[for (final part in parts) part.toJson()],
    'isError': error,
  };

  static Map<String, Object?> _error(Object? id, int code, String message) =>
      <String, Object?>{
        'jsonrpc': '2.0',
        'id': id,
        'error': <String, Object?>{'code': code, 'message': message},
      };
}

final class _InvalidParams implements Exception {
  const _InvalidParams(this.message);

  final String message;
}
