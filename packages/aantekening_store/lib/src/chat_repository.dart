/// Chats with agents, kept with the notes (ADR 60).
library;

import 'dart:convert';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:sqlite3/sqlite3.dart';

import 'database.dart';
import 'fts_query.dart';
import 'row_read.dart';

/// Keeps the chats: saved as they go on, listed and searched, found from
/// the notes they touched, deleted into the bin and out of it.
///
/// A chat is in no section; what ties it to the notes is what it did with
/// them ([ChatNotes]), each thing touched a row of `chat_notes`.
class ChatRepository {
  ChatRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AantekeningDatabase _db;
  final DateTime Function() _clock;

  int get _now => _clock().millisecondsSinceEpoch;

  /// The chats, the latest first: those whose words match [query], if
  /// given, and those that touched [notebookId], if given.
  Future<List<ChatRef>> listChats({
    String? query,
    String? notebookId,
    bool includeDeleted = false,
    int? limit,
  }) async {
    final match = query == null ? null : FtsQuery.build(query);
    if (query != null && match == null && query.trim().isNotEmpty) {
      return const <ChatRef>[];
    }
    final rows = _db.select(
      'SELECT c.id, c.agent, c.title, c.conversation, c.computer, c.notes, '
      '  c.created_at, c.updated_at, c.deleted_at FROM chats c '
      '${match == null ? '' : 'JOIN chat_search ON chat_search.rowid = c.rowid '}'
      'WHERE ${includeDeleted ? '1' : 'c.deleted_at IS NULL'} '
      '${match == null ? '' : 'AND chat_search MATCH ? '}'
      '${notebookId == null ? '' : 'AND c.id IN ($_inNotebook) '}'
      'ORDER BY c.updated_at DESC, c.id DESC '
      '${limit == null ? '' : 'LIMIT $limit'}',
      <Object?>[
        ?match,
        if (notebookId != null) ...List<Object?>.filled(4, notebookId),
      ],
    );
    return <ChatRef>[for (final row in rows) chatOf(row)];
  }

  /// The chats that touched a notebook, or a section, page or file of
  /// it, the notebook given four times.
  static const String _inNotebook =
      'SELECT chat_id FROM chat_notes WHERE note_id = ? '
      'OR note_id IN (SELECT id FROM sections WHERE notebook_id = ?) '
      'OR note_id IN (SELECT p.id FROM pages p '
      '  JOIN sections s ON s.id = p.section_id WHERE s.notebook_id = ?) '
      'OR note_id IN (SELECT f.id FROM files f '
      '  JOIN sections s ON s.id = f.section_id WHERE s.notebook_id = ?)';

  /// Each thing touched and the notebook it is in, as a query's rows of
  /// `note` and `notebook`.
  static const String _notebookOfNote =
      'SELECT id AS note, id AS notebook FROM notebooks '
      'UNION ALL SELECT id, notebook_id FROM sections '
      'UNION ALL SELECT p.id, s.notebook_id FROM pages p '
      '  JOIN sections s ON s.id = p.section_id '
      'UNION ALL SELECT f.id, s.notebook_id FROM files f '
      '  JOIN sections s ON s.id = f.section_id';

  /// Chat [id], or null if there is none.
  Future<ChatRef?> findChat(String id) async {
    final rows = _db.select(_row, <Object?>[id]);
    return rows.isEmpty ? null : chatOf(rows.first);
  }

  static const String _row =
      'SELECT id, agent, title, conversation, computer, notes, created_at, '
      'updated_at, deleted_at FROM chats WHERE id = ?';

  /// Chat [id] whole — what was said in it too — or null.
  ChatFile? chatFile(String id) {
    final rows = _db.select('SELECT * FROM chats WHERE id = ?', <Object?>[id]);
    if (rows.isEmpty) return null;
    return ChatFile(
      chatOf(rows.first),
      transcript: _transcriptOf(rows.first['transcript'] as List<int>),
    );
  }

  /// Keeps [chat] as it is now, with what was said in it, [transcript].
  Future<void> saveChat(ChatRef chat, List<Object?> transcript) async =>
      putChat(ChatFile(chat, transcript: transcript));

  /// Adds to chat [id]'s notes what it did with them, [notes], changing
  /// nothing else about it.
  Future<void> addNotes(String id, ChatNotes notes) async {
    _db.transaction(() {
      final file = chatFile(id);
      if (file == null) return;
      final merged = file.chat.notes.merged(notes);
      if (merged.all.length == file.chat.notes.all.length &&
          jsonEncode(merged.toJson()) == jsonEncode(file.chat.notes.toJson())) {
        return;
      }
      putChat(
        ChatFile(
          file.chat.copyWith(notes: merged),
          transcript: file.transcript,
        ),
      );
    });
  }

  /// Renames chat [id].
  Future<void> renameChat(String id, String title) async {
    _db.run(
      'UPDATE chats SET title = ?, updated_at = ? WHERE id = ?',
      <Object?>[title, _now, id],
    );
    _reindexTitle(id, title);
  }

  /// Moves chat [id] to the bin.
  Future<void> deleteChat(String id) async {
    _db.run('UPDATE chats SET deleted_at = ? WHERE id = ?', <Object?>[
      _now,
      id,
    ]);
  }

  /// Takes chat [id] out of the bin.
  Future<void> restoreChat(String id) async {
    _db.run('UPDATE chats SET deleted_at = NULL WHERE id = ?', <Object?>[id]);
  }

  /// Deletes chat [id] for good.
  void purgeChat(String id) {
    _db.transaction(() {
      final rowId = _rowIdOf(id);
      if (rowId == null) return;
      _db.run('DELETE FROM chat_search WHERE rowid = ?', <Object?>[rowId]);
      _db.run('DELETE FROM chats WHERE id = ?', <Object?>[id]);
    });
  }

  /// The chats out of the bin that touched any of [ids] — pages, sections,
  /// files, notebooks — the latest first.
  Future<List<ChatRef>> chatsAbout(Iterable<String> ids) async {
    final list = ids.toList();
    if (list.isEmpty) return const <ChatRef>[];
    final marks = List<String>.filled(list.length, '?').join(', ');
    return <ChatRef>[
      for (final row in _db.select(
        'SELECT id, agent, title, conversation, computer, notes, created_at, '
        'updated_at, deleted_at FROM chats WHERE deleted_at IS NULL AND id IN '
        '(SELECT chat_id FROM chat_notes WHERE note_id IN ($marks)) '
        'ORDER BY updated_at DESC, id DESC',
        list,
      ))
        chatOf(row),
    ];
  }

  /// How many chats out of the bin touched each thing that any did, by its
  /// id.
  Future<Map<String, int>> chatCounts() async => <String, int>{
    for (final row in _db.select(
      'SELECT cn.note_id AS id, COUNT(DISTINCT cn.chat_id) AS n '
      'FROM chat_notes cn JOIN chats c ON c.id = cn.chat_id '
      'WHERE c.deleted_at IS NULL GROUP BY cn.note_id',
    ))
      str(row, 'id'): integer(row, 'n'),
  };

  /// The notebooks each chat out of the bin touched, by the chat's id.
  Future<Map<String, Set<String>>> chatNotebooks() async {
    final out = <String, Set<String>>{};
    for (final row in _db.select(
      'SELECT DISTINCT cn.chat_id AS chat, w.notebook AS notebook '
      'FROM chat_notes cn JOIN chats c ON c.id = cn.chat_id '
      'JOIN ($_notebookOfNote) w ON w.note = cn.note_id '
      'WHERE c.deleted_at IS NULL',
    )) {
      (out[str(row, 'chat')] ??= <String>{}).add(str(row, 'notebook'));
    }
    return out;
  }

  /// Puts [file] in place of the chat it keeps, or adds it, as the notes
  /// folder has it.
  void putChat(ChatFile file) {
    _db.transaction(() {
      final chat = file.chat;
      _db.run(
        'INSERT INTO chats '
        '(id, agent, title, conversation, computer, notes, transcript, '
        ' created_at, updated_at, deleted_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
        'ON CONFLICT(id) DO UPDATE SET agent = excluded.agent, '
        '  title = excluded.title, conversation = excluded.conversation, '
        '  computer = excluded.computer, notes = excluded.notes, '
        '  transcript = excluded.transcript, '
        '  created_at = excluded.created_at, '
        '  updated_at = excluded.updated_at, deleted_at = excluded.deleted_at',
        <Object?>[
          chat.id,
          chat.agent,
          chat.title,
          chat.conversation,
          chat.computer,
          jsonEncode(chat.notes.toJson()),
          pageCompression.encode(utf8.encode(jsonEncode(file.transcript))),
          chat.createdAt,
          chat.updatedAt,
          chat.deletedAt,
        ],
      );
      _db.run('DELETE FROM chat_notes WHERE chat_id = ?', <Object?>[chat.id]);
      for (final (how, ids) in <(String, List<String>)>[
        ('given', chat.notes.given),
        ('read', chat.notes.read),
        ('made', chat.notes.made),
        ('edited', chat.notes.edited),
      ]) {
        for (final id in ids) {
          _db.run(
            'INSERT OR IGNORE INTO chat_notes (chat_id, note_id, how) '
            'VALUES (?, ?, ?)',
            <Object?>[chat.id, id, how],
          );
        }
      }
      final rowId = _rowIdOf(chat.id)!;
      _db.run('DELETE FROM chat_search WHERE rowid = ?', <Object?>[rowId]);
      _db.run(
        'INSERT INTO chat_search (rowid, title, body) VALUES (?, ?, ?)',
        <Object?>[rowId, chat.title, transcriptText(file.transcript)],
      );
    });
  }

  void _reindexTitle(String id, String title) {
    final rowId = _rowIdOf(id);
    if (rowId == null) return;
    final rows = _db.select(
      'SELECT body FROM chat_search WHERE rowid = ?',
      <Object?>[rowId],
    );
    final body = rows.isEmpty ? '' : str(rows.first, 'body');
    _db.run('DELETE FROM chat_search WHERE rowid = ?', <Object?>[rowId]);
    _db.run(
      'INSERT INTO chat_search (rowid, title, body) VALUES (?, ?, ?)',
      <Object?>[rowId, title, body],
    );
  }

  int? _rowIdOf(String id) {
    final rows = _db.select(
      'SELECT rowid AS rid FROM chats WHERE id = ?',
      <Object?>[id],
    );
    return rows.isEmpty ? null : integer(rows.first, 'rid');
  }

  static List<Object?> _transcriptOf(List<int> stored) {
    try {
      final json = jsonDecode(utf8.decode(pageCompression.decode(stored)));
      return json is List<Object?> ? json : const <Object?>[];
    } on Object {
      return const <Object?>[];
    }
  }

  /// The chat a row of the chats table describes, without its transcript.
  static ChatRef chatOf(Row row) => ChatRef(
    id: str(row, 'id'),
    agent: str(row, 'agent'),
    title: str(row, 'title'),
    conversation: strOrNull(row, 'conversation'),
    computer: strOrNull(row, 'computer'),
    createdAt: integer(row, 'created_at'),
    updatedAt: integer(row, 'updated_at'),
    deletedAt: intOrNull(row, 'deleted_at'),
    notes: ChatNotes.fromJson(
      (jsonDecode(str(row, 'notes')) as Map).cast<String, Object?>(),
    ),
  );
}
