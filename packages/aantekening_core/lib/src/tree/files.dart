/// Files of a section, beside its pages (ADR 60): an old exam, a sheet of
/// exercises, a summary an agent made as a PDF or a page of HTML.
library;

import '../util/json_read.dart';
import 'tree.dart';

/// What a file holds, at one time: its bytes, as an asset, and who put
/// them there.
class FileContents {
  const FileContents({
    required this.asset,
    required this.at,
    this.by,
    this.chat,
    this.chosen = false,
  });

  /// The bytes, in the notes folder's assets.
  final AssetRef asset;

  /// When the file came to hold them.
  final int at;

  /// The agent that made them, by its name — "Claude Code" — or null for
  /// the person.
  final String? by;

  /// The chat they were made in, if an agent made them in one.
  final String? chat;

  /// Whether the person chose them, putting them back as the file's
  /// contents, though an agent made them.
  final bool chosen;

  /// Whether they are the person's: brought in or chosen by them.
  bool get isPersons => by == null || chosen;

  FileContents copyWith({int? at, bool? chosen}) => FileContents(
    asset: asset,
    at: at ?? this.at,
    by: by,
    chat: chat,
    chosen: chosen ?? this.chosen,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'asset': asset.toJson(),
    'at': at,
    if (by != null) 'by': by,
    if (chat != null) 'chat': chat,
    if (chosen) 'chosen': true,
  };

  static FileContents fromJson(Map<String, Object?> json) => FileContents(
    asset: AssetRef.fromJson(readObject(json, 'asset')),
    at: readInt(json, 'at'),
    by: readStringOrNull(json, 'by'),
    chat: readStringOrNull(json, 'chat'),
    chosen: readBool(json, 'chosen'),
  );
}

/// A file of a section: its name — the [title] — and place among the
/// section's files, what it holds now, and what it held before.
class FileRef extends TreeNode {
  const FileRef({
    required super.id,
    required this.sectionId,
    required super.title,
    required super.position,
    required super.createdAt,
    required super.updatedAt,
    required this.contents,
    this.earlier = const <FileContents>[],
    super.color,
    super.deletedAt,
  });

  final String sectionId;

  /// What it holds now.
  final FileContents contents;

  /// What it held before, the latest first: as many as [keptEarlier], and
  /// the person's last besides, if an agent has replaced it since.
  final List<FileContents> earlier;

  /// How many earlier contents a file keeps, beside the person's last.
  static const int keptEarlier = 5;

  /// Its media type, as its contents have it.
  String get mimeType => contents.asset.mimeType;

  /// The chats that made what it holds or held, the latest first, each once.
  List<String> get chats => <String>{
    for (final held in <FileContents>[contents, ...earlier]) ?held.chat,
  }.toList();

  /// This file holding [next], what it held kept among [earlier]: the last
  /// [keptEarlier], and the person's last, however long ago — so what an
  /// agent did to a file of the person's can always be undone. Contents
  /// already among the earlier ones are not kept twice.
  FileRef holding(FileContents next, {required int at}) {
    final before = <FileContents>[
      contents,
      for (final held in earlier)
        if (held.asset.sha256 != contents.asset.sha256) held,
    ].where((held) => held.asset.sha256 != next.asset.sha256).toList();
    final kept = before.take(keptEarlier).toList();
    if (!next.isPersons && !kept.any((held) => held.isPersons)) {
      final persons = before.skip(keptEarlier).where((held) => held.isPersons);
      if (persons.isNotEmpty) kept.add(persons.first);
    }
    return copyWith(contents: next, earlier: kept, updatedAt: at);
  }

  FileRef copyWith({
    String? sectionId,
    String? title,
    double? position,
    int? updatedAt,
    FileContents? contents,
    List<FileContents>? earlier,
    int? color,
    int? deletedAt,
    bool clearDeletedAt = false,
  }) => FileRef(
    id: id,
    sectionId: sectionId ?? this.sectionId,
    title: title ?? this.title,
    position: position ?? this.position,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    contents: contents ?? this.contents,
    earlier: earlier ?? this.earlier,
    color: color ?? this.color,
    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'sectionId': sectionId,
    'title': title,
    'position': position,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    if (color != null) 'color': color,
    if (deletedAt != null) 'deletedAt': deletedAt,
    'contents': contents.toJson(),
    if (earlier.isNotEmpty)
      'earlier': <Object?>[for (final held in earlier) held.toJson()],
  };

  static FileRef fromJson(Map<String, Object?> json) => FileRef(
    id: readString(json, 'id'),
    sectionId: readString(json, 'sectionId'),
    title: readString(json, 'title'),
    position: readDouble(json, 'position'),
    createdAt: readInt(json, 'createdAt'),
    updatedAt: readInt(json, 'updatedAt'),
    color: readIntOrNull(json, 'color'),
    deletedAt: readIntOrNull(json, 'deletedAt'),
    contents: FileContents.fromJson(readObject(json, 'contents')),
    earlier: <FileContents>[
      for (final held in readObjectList(json, 'earlier'))
        FileContents.fromJson(held),
    ],
  );
}
