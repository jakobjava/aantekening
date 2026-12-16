/// Chats with agents, kept with the notes (ADR 60): in no section, but
/// tied to the notes by what was done with them.
library;

import '../util/json_read.dart';

/// What a chat did with the notes, each a notebook, section, page or file
/// by its id: worked out as it went, never filled in by the person.
class ChatNotes {
  const ChatNotes({
    this.given = const <String>[],
    this.read = const <String>[],
    this.made = const <String>[],
    this.edited = const <String>[],
  });

  /// What the agent was handed: the page open as something was asked.
  final List<String> given;

  /// What it read through the notes' tools.
  final List<String> read;

  /// The pages and files it made.
  final List<String> made;

  /// The pages and files it changed.
  final List<String> edited;

  static const ChatNotes none = ChatNotes();

  bool get isEmpty =>
      given.isEmpty && read.isEmpty && made.isEmpty && edited.isEmpty;

  /// Everything it touched, each once.
  Set<String> get all => <String>{...given, ...read, ...made, ...edited};

  /// These and [other] together, each kept once, in the order first met.
  ChatNotes merged(ChatNotes other) => ChatNotes(
    given: _joined(given, other.given),
    read: _joined(read, other.read),
    made: _joined(made, other.made),
    edited: _joined(edited, other.edited),
  );

  /// These with [id] added as [how] — `given`, `read`, `made` or `edited`.
  ChatNotes adding(String how, String id) => merged(switch (how) {
    'given' => ChatNotes(given: <String>[id]),
    'read' => ChatNotes(read: <String>[id]),
    'made' => ChatNotes(made: <String>[id]),
    'edited' => ChatNotes(edited: <String>[id]),
    _ => none,
  });

  static List<String> _joined(List<String> a, List<String> b) =>
      b.every(a.contains) ? a : <String>{...a, ...b}.toList();

  Map<String, Object?> toJson() => <String, Object?>{
    if (given.isNotEmpty) 'given': given,
    if (read.isNotEmpty) 'read': read,
    if (made.isNotEmpty) 'made': made,
    if (edited.isNotEmpty) 'edited': edited,
  };

  static ChatNotes fromJson(Map<String, Object?> json) => ChatNotes(
    given: readStringList(json, 'given'),
    read: readStringList(json, 'read'),
    made: readStringList(json, 'made'),
    edited: readStringList(json, 'edited'),
  );
}

/// A chat, but for what was said in it.
class ChatRef {
  const ChatRef({
    required this.id,
    required this.agent,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.conversation,
    this.computer,
    this.notes = ChatNotes.none,
    this.deletedAt,
  });

  final String id;

  /// Which agent it is with, by the name the app knows it by: `claudeCode`,
  /// `opencode`.
  final String agent;

  /// What it is called: what was first asked in it, unless renamed.
  final String title;

  final int createdAt;
  final int updatedAt;

  /// The agent's own id for the conversation, by which it takes it up.
  final String? conversation;

  /// The computer the agent keeps its side of the conversation on.
  final String? computer;

  final ChatNotes notes;

  /// When it went into the bin, or null while it is out of it.
  final int? deletedAt;

  bool get isDeleted => deletedAt != null;

  ChatRef copyWith({
    String? agent,
    String? title,
    int? updatedAt,
    String? conversation,
    String? computer,
    ChatNotes? notes,
    int? deletedAt,
    bool clearDeletedAt = false,
  }) => ChatRef(
    id: id,
    agent: agent ?? this.agent,
    title: title ?? this.title,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    conversation: conversation ?? this.conversation,
    computer: computer ?? this.computer,
    notes: notes ?? this.notes,
    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'agent': agent,
    'title': title,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    if (conversation != null) 'conversation': conversation,
    if (computer != null) 'computer': computer,
    if (deletedAt != null) 'deletedAt': deletedAt,
  };

  static ChatRef fromJson(
    Map<String, Object?> json, {
    ChatNotes notes = ChatNotes.none,
  }) => ChatRef(
    id: readString(json, 'id'),
    agent: readString(json, 'agent'),
    title: readString(json, 'title'),
    createdAt: readInt(json, 'createdAt'),
    updatedAt: readInt(json, 'updatedAt'),
    conversation: readStringOrNull(json, 'conversation'),
    computer: readStringOrNull(json, 'computer'),
    deletedAt: readIntOrNull(json, 'deletedAt'),
    notes: notes,
  );
}

/// The words of a transcript, as kept, for search: what was asked and
/// answered, not what tools were called on.
String transcriptText(List<Object?> transcript) {
  final out = StringBuffer();
  for (final item in transcript) {
    if (item is! Map) continue;
    for (final key in const <String>['prompt', 'answer']) {
      if (item[key] case final String text) {
        if (out.isNotEmpty) out.write('\n');
        out.write(text);
      }
    }
  }
  return out.toString();
}
