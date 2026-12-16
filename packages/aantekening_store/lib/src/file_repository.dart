/// The files of sections, beside their pages (ADR 60).
library;

import 'dart:convert';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:sqlite3/sqlite3.dart';

import 'asset_store.dart';
import 'database.dart';
import 'fts_query.dart';
import 'row_read.dart';
import 'search_repository.dart' show SnippetMarkers;

/// A file search found.
final class FileHit {
  const FileHit({
    required this.file,
    required this.snippet,
    required this.notebookId,
  });

  final FileRef file;

  /// Where the words were found, marked as page hits are
  /// ([SnippetMarkers]).
  final String snippet;

  final String notebookId;
}

/// Keeps the files of sections: brought in, renamed, moved, arranged,
/// replaced and taken back, deleted into the bin and out of it, found.
///
/// A file's bytes are an asset, brought into the [AssetStore] by whoever
/// adds it; its text, for search and for agents, is given with them, read
/// by whoever has what reads it — a PDF needs a PDF engine, which the store
/// does not have.
class FileRepository {
  FileRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AantekeningDatabase _db;
  final DateTime Function() _clock;

  int get _now => _clock().millisecondsSinceEpoch;

  /// The files of [sectionId], as arranged.
  Future<List<FileRef>> listFiles(
    String sectionId, {
    bool includeDeleted = false,
  }) async => <FileRef>[
    for (final row in _db.select(
      'SELECT * FROM files WHERE section_id = ? '
      '${includeDeleted ? '' : 'AND deleted_at IS NULL '}'
      'ORDER BY position, id',
      <Object?>[sectionId],
    ))
      fileOf(row),
  ];

  /// Every file not in the bin, nor in a section or notebook that is.
  Future<List<FileRef>> listAllFiles() async => <FileRef>[
    for (final row in _db.select(
      'SELECT f.* FROM files f JOIN sections s ON s.id = f.section_id '
      'JOIN notebooks n ON n.id = s.notebook_id '
      'WHERE f.deleted_at IS NULL AND s.deleted_at IS NULL '
      'AND n.deleted_at IS NULL ORDER BY f.position, f.id',
    ))
      fileOf(row),
  ];

  /// File [id], or null if there is none.
  Future<FileRef?> findFile(String id) async => _find(id);

  /// The text read from what file [id] holds now.
  Future<String> textOf(String id) async {
    final rows = _db.select(
      'SELECT body FROM file_search WHERE rowid = '
      '(SELECT rowid FROM files WHERE id = ?)',
      <Object?>[id],
    );
    return rows.isEmpty ? '' : str(rows.first, 'body');
  }

  /// Adds a file named [title] to [sectionId], holding [asset] — after the
  /// file [after], or at the end — made by [by] in [chat], if an agent
  /// made it; [text] is what is read from it.
  Future<FileRef> addFile({
    required String sectionId,
    required String title,
    required AssetRef asset,
    String text = '',
    String? by,
    String? chat,
    String? after,
  }) async => _db.transaction(() {
    final now = _now;
    final file = FileRef(
      id: Ulid.generate(),
      sectionId: sectionId,
      title: title,
      position: _db.positionAmong('files', _siblings, <Object?>[
        sectionId,
      ], after: after),
      createdAt: now,
      updatedAt: now,
      contents: FileContents(asset: asset, at: now, by: by, chat: chat),
    );
    _put(file, text);
    return file;
  });

  /// Makes file [id] hold [asset] instead, what it held kept among its
  /// earlier contents ([FileRef.holding]); [text] is what is read from it.
  Future<FileRef> replaceContents(
    String id, {
    required AssetRef asset,
    String text = '',
    String? by,
    String? chat,
  }) async => _db.transaction(() {
    final file = _require(id);
    final now = _now;
    final replaced = file.holding(
      FileContents(asset: asset, at: now, by: by, chat: chat),
      at: now,
    );
    _put(replaced, text);
    return replaced;
  });

  /// Makes file [id] hold again what it held as [sha256], among its
  /// earlier contents, the person's choice now; [text] is what is read
  /// from it.
  Future<FileRef> chooseEarlier(
    String id,
    String sha256, {
    String text = '',
  }) async => _db.transaction(() {
    final file = _require(id);
    final earlier = file.earlier.where((held) => held.asset.sha256 == sha256);
    if (earlier.isEmpty) {
      throw ArgumentError.value(sha256, 'sha256', 'not held before');
    }
    final now = _now;
    final chosen = file.holding(
      earlier.first.copyWith(at: now, chosen: true),
      at: now,
    );
    _put(chosen, text);
    return chosen;
  });

  /// Renames file [id].
  Future<void> renameFile(String id, String title) async {
    _db.transaction(() {
      final file = _require(id);
      _put(file.copyWith(title: title, updatedAt: _now), null);
    });
  }

  /// Moves file [id] into [sectionId], after the file [after] there, or at
  /// the end.
  Future<void> moveFile(
    String id, {
    required String sectionId,
    String? after,
  }) async {
    _db.transaction(() {
      final position = _db.positionAmong('files', _siblings, <Object?>[
        sectionId,
      ], after: after);
      _db.run(
        'UPDATE files SET section_id = ?, position = ?, updated_at = ? '
        'WHERE id = ?',
        <Object?>[sectionId, position, _now, id],
      );
    });
  }

  /// Puts file [id] after the file [after] among its section's files, or
  /// else first, as the person arranges them. It is no change to the file.
  Future<void> arrangeFile(String id, {String? after}) async {
    _db.transaction(() {
      final file = _require(id);
      final position = _db.positionAmong(
        'files',
        _siblings,
        <Object?>[file.sectionId],
        after: after,
        first: true,
      );
      _db.run('UPDATE files SET position = ? WHERE id = ?', <Object?>[
        position,
        id,
      ]);
    });
  }

  /// Arranges the files [ids] in that order. It is no change to them.
  Future<void> arrangeFilesAs(List<String> ids) async =>
      _db.transaction(() => _db.arrangeAs('files', ids));

  /// Moves file [id] to the bin.
  Future<void> deleteFile(String id) async {
    _db.run('UPDATE files SET deleted_at = ? WHERE id = ?', <Object?>[
      _now,
      id,
    ]);
  }

  /// Takes file [id] out of the bin.
  Future<void> restoreFile(String id) async {
    _db.run(
      'UPDATE files SET deleted_at = NULL, updated_at = ? WHERE id = ?',
      <Object?>[_now, id],
    );
  }

  /// Deletes file [id] for good. Synchronous, as the notes folder's own
  /// deletions are.
  void purgeFile(String id) {
    _db.transaction(() {
      final rowId = _rowIdOf(id);
      if (rowId == null) return;
      _db.run('DELETE FROM file_search WHERE rowid = ?', <Object?>[rowId]);
      // Its links to assets cascade.
      _db.run('DELETE FROM files WHERE id = ?', <Object?>[id]);
    });
  }

  /// File [id] whole, as the notes folder keeps it, or null if there is
  /// none.
  FileFile? fileFile(String id) {
    final file = _find(id);
    if (file == null) return null;
    final rows = _db.select(
      'SELECT body FROM file_search WHERE rowid = ?',
      <Object?>[_rowIdOf(id)],
    );
    return FileFile(file, text: rows.isEmpty ? '' : str(rows.first, 'body'));
  }

  /// Puts [file] in place of the file it keeps, or adds it, as the notes
  /// folder has it: the assets it names that are not here added, those
  /// here under another id named by that id.
  void putFile(FileFile file) {
    _db.transaction(() {
      final renamed = <String, String>{};
      for (final asset in file.assets) {
        if (!AssetStore.isDigest(asset.sha256)) continue;
        final same = _db.select(
          'SELECT id FROM assets WHERE sha256 = ?',
          <Object?>[asset.sha256],
        );
        if (same.isEmpty) {
          AssetStore.addRow(_db, asset);
        } else if (str(same.first, 'id') != asset.id) {
          renamed[asset.id] = str(same.first, 'id');
        }
      }
      FileContents named(FileContents held) => switch (renamed[held.asset.id]) {
        final id? => FileContents(
          asset: AssetRef(
            id: id,
            sha256: held.asset.sha256,
            mimeType: held.asset.mimeType,
            byteSize: held.asset.byteSize,
            createdAt: held.asset.createdAt,
            originalName: held.asset.originalName,
          ),
          at: held.at,
          by: held.by,
          chat: held.chat,
          chosen: held.chosen,
        ),
        null => held,
      };
      final ref = file.file;
      _put(
        renamed.isEmpty
            ? ref
            : ref.copyWith(
                contents: named(ref.contents),
                earlier: <FileContents>[
                  for (final held in ref.earlier) named(held),
                ],
              ),
        file.text,
      );
    });
  }

  /// The files [match] matches, not in the bin nor in a section or
  /// notebook that is, in [notebookId] or [sectionId] if given.
  Future<List<FileHit>> search(
    String query, {
    int limit = 20,
    String? notebookId,
    String? sectionId,
    bool prefixLastTerm = true,
  }) async {
    final match = FtsQuery.build(query, prefixLastTerm: prefixLastTerm);
    if (match == null) return const <FileHit>[];
    return <FileHit>[
      for (final row in _db.select(
        '''
        SELECT f.*, s.notebook_id AS notebook_id,
          snippet(file_search, 1, ?, ?, ?, 14) AS snippet
        FROM file_search
        JOIN files f     ON f.rowid = file_search.rowid
        JOIN sections s  ON s.id = f.section_id
        JOIN notebooks n ON n.id = s.notebook_id
        WHERE file_search MATCH ?
          AND f.deleted_at IS NULL AND s.deleted_at IS NULL
          AND n.deleted_at IS NULL
          ${notebookId == null ? '' : 'AND s.notebook_id = ?'}
          ${sectionId == null ? '' : 'AND f.section_id = ?'}
        ORDER BY bm25(file_search, 12, 1)
        LIMIT ?
        ''',
        <Object?>[
          SnippetMarkers.start,
          SnippetMarkers.end,
          SnippetMarkers.ellipsis,
          match,
          ?notebookId,
          ?sectionId,
          limit,
        ],
      ))
        FileHit(
          file: fileOf(row),
          snippet: str(row, 'snippet'),
          notebookId: str(row, 'notebook_id'),
        ),
    ];
  }

  // ------------------------------------------------------------------ helpers

  /// Puts [file]'s row in place of the one it names, or adds it, linked to
  /// the assets it holds and held, and indexed with [text] — or the text it
  /// was indexed with, if null.
  void _put(FileRef file, String? text) {
    final kept = text ?? _textHere(file.id);
    _db.run(
      'INSERT INTO files '
      '(id, section_id, title, position, color, contents, earlier, '
      ' created_at, updated_at, deleted_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET section_id = excluded.section_id, '
      '  title = excluded.title, position = excluded.position, '
      '  color = excluded.color, contents = excluded.contents, '
      '  earlier = excluded.earlier, created_at = excluded.created_at, '
      '  updated_at = excluded.updated_at, deleted_at = excluded.deleted_at',
      <Object?>[
        file.id,
        file.sectionId,
        file.title,
        file.position,
        file.color,
        jsonEncode(file.contents.toJson()),
        jsonEncode(<Object?>[for (final held in file.earlier) held.toJson()]),
        file.createdAt,
        file.updatedAt,
        file.deletedAt,
      ],
    );
    _db.run('DELETE FROM file_assets WHERE file_id = ?', <Object?>[file.id]);
    for (final held in <FileContents>[file.contents, ...file.earlier]) {
      _db.run(
        'INSERT OR IGNORE INTO file_assets (file_id, asset_id) '
        'SELECT ?, id FROM assets WHERE id = ?',
        <Object?>[file.id, held.asset.id],
      );
    }
    final rowId = _rowIdOf(file.id)!;
    _db.run('DELETE FROM file_search WHERE rowid = ?', <Object?>[rowId]);
    _db.run(
      'INSERT INTO file_search (rowid, title, body) VALUES (?, ?, ?)',
      <Object?>[rowId, file.title, kept],
    );
  }

  String _textHere(String id) {
    final rowId = _rowIdOf(id);
    if (rowId == null) return '';
    final rows = _db.select(
      'SELECT body FROM file_search WHERE rowid = ?',
      <Object?>[rowId],
    );
    return rows.isEmpty ? '' : str(rows.first, 'body');
  }

  FileRef _require(String id) =>
      _find(id) ?? (throw ArgumentError.value(id, 'id', 'no such file'));

  FileRef? _find(String id) {
    final rows = _db.select('SELECT * FROM files WHERE id = ?', <Object?>[id]);
    return rows.isEmpty ? null : fileOf(rows.first);
  }

  int? _rowIdOf(String id) {
    final rows = _db.select(
      'SELECT rowid AS rid FROM files WHERE id = ?',
      <Object?>[id],
    );
    return rows.isEmpty ? null : integer(rows.first, 'rid');
  }

  /// The files of one section.
  static const String _siblings = 'section_id = ?';

  /// The file a row of the files table describes.
  static FileRef fileOf(Row row) => FileRef(
    id: str(row, 'id'),
    sectionId: str(row, 'section_id'),
    title: str(row, 'title'),
    position: real(row, 'position'),
    createdAt: integer(row, 'created_at'),
    updatedAt: integer(row, 'updated_at'),
    color: intOrNull(row, 'color'),
    deletedAt: intOrNull(row, 'deleted_at'),
    contents: FileContents.fromJson(
      (jsonDecode(str(row, 'contents')) as Map).cast<String, Object?>(),
    ),
    earlier: <FileContents>[
      for (final held in jsonDecode(str(row, 'earlier')) as List<Object?>)
        if (held is Map) FileContents.fromJson(held.cast<String, Object?>()),
    ],
  );
}
