/// The files the notes folder keeps: one for each notebook, section, page,
/// file of a section and chat. They are here, beside the page format, rather than in the store
/// that keeps them, so that what reads them from an export needs nothing
/// of the store.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../chats/chats.dart';
import '../document/page_document.dart';
import '../tree/files.dart';
import '../tree/tree.dart';
import '../util/json_read.dart';
import '../util/media_types.dart';

/// The name of the list of what an export holds, beside the files of the
/// notes folder it is made of: written by the store's `ArchiveExport`,
/// read by what brings an export back.
const String exportManifestName = 'aantekening-export.json';

/// How many bytes of a page make reading or writing it heavy: a page of
/// handwriting past this takes long enough to parse, write out or compress
/// that the window would stop while it did.
const int heavyBytes = 128 * 1024;

/// A kind of thing the notes folder keeps a file for, and the folder it
/// keeps them in.
enum EntityKind {
  notebook('notebooks', compressed: false),
  section('sections', compressed: false),
  page('pages', compressed: true),

  /// A file of a section (ADR 60): gzipped, as the text of a long PDF
  /// read for search is kept in it.
  file('files', compressed: true),

  /// A chat with an agent, and all that was said in it (ADR 60).
  chat('chats', compressed: true);

  const EntityKind(this.folder, {required this.compressed});

  final String folder;

  /// Whether its files are gzipped: pages, which hold handwriting, are.
  final bool compressed;

  /// The name of the file keeping the thing [id] of this kind.
  String fileName(String id) => compressed ? '$id.json.gz' : '$id.json';

  static EntityKind? named(String name) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    return null;
  }
}

/// How pages are compressed, in the notes folder and in the index: at a
/// level that writes a page of handwriting four times as fast as gzip's
/// default, for a file about a seventh larger. Pages are written each time
/// someone stops writing for a moment.
final GZipCodec pageCompression = GZipCodec(level: 4);

/// What one file of the notes folder holds.
sealed class EntityFile {
  const EntityFile();

  EntityKind get kind;
  String get id;

  /// The file's bytes: JSON, gzipped for the kinds that are.
  Uint8List encode() {
    final json = utf8.encode(_json());
    return Uint8List.fromList(
      kind.compressed ? pageCompression.encode(json) : json,
    );
  }

  String _json();

  /// Reads a file's [bytes], gzipped or not; null if they are not one this
  /// build understands — damaged, cut short, or from a newer build.
  static EntityFile? decode(Uint8List bytes) {
    try {
      final json = _read(bytes);
      if (json is! Map<String, Object?>) return null;
      if (readInt(json, 'format', 1) > newestFormat) return null;
      final kind = EntityKind.named(readString(json, 'kind'));
      if (kind == null) return null;
      if (json['purgedAt'] != null) {
        return Tombstone(
          kind,
          readString(json, 'id'),
          readInt(json, 'purgedAt'),
        );
      }
      return switch (kind) {
        EntityKind.notebook => NotebookFile(
          Notebook.fromJson(readObject(json, 'notebook')),
        ),
        EntityKind.section => SectionFile(
          Section.fromJson(readObject(json, 'section')),
        ),
        EntityKind.page => PageFile(
          page: PageRef.fromJson(readObject(json, 'page')),
          document: PageDocument.fromJson(readObject(json, 'document')),
          assets: <AssetRef>[
            for (final asset in readObjectList(json, 'assets'))
              AssetRef.fromJson(asset),
          ],
          tags: readStringList(json, 'tags'),
        ),
        EntityKind.file => FileFile(
          FileRef.fromJson(readObject(json, 'file')),
          text: readString(json, 'text'),
        ),
        EntityKind.chat => ChatFile(
          ChatRef.fromJson(
            readObject(json, 'chat'),
            notes: ChatNotes.fromJson(readObject(json, 'notes')),
          ),
          transcript: switch (json['transcript']) {
            final List<Object?> transcript => transcript,
            _ => const <Object?>[],
          },
        ),
      };
    } on Object {
      // Whatever a damaged file — or one from a build that writes what
      // this one cannot take — makes reading it throw, it is not one this
      // build understands.
      return null;
    }
  }

  /// Whether [bytes] are a file a newer build wrote, in a format this one
  /// does not know: whole, but not to be read here, nor written over.
  static bool isNewer(Uint8List bytes) {
    try {
      final json = _read(bytes);
      return json is Map<String, Object?> &&
          readInt(json, 'format', 1) > newestFormat;
    } on Object {
      return false;
    }
  }

  /// The JSON [bytes] hold, gzipped or not.
  static Object? _read(Uint8List bytes) => jsonDecode(
    isGzipped(bytes) ? utf8.decode(gzip.decode(bytes)) : utf8.decode(bytes),
  );

  /// The version of the files this build writes: all but a page agents
  /// have changed, which is of [newestFormat] (ADR 59).
  static const int format = 1;

  /// The newest version of the files this build reads: a page agents have
  /// changed, whose text holds what they hid — which a build that did not
  /// know it would show, and lose when it wrote the page.
  static const int newestFormat = 2;

  static String _header(EntityKind kind, [int format = format]) =>
      '{"kind":${jsonEncode(kind.name)},"format":$format';
}

final class NotebookFile extends EntityFile {
  const NotebookFile(this.notebook);

  final Notebook notebook;

  @override
  EntityKind get kind => EntityKind.notebook;

  @override
  String get id => notebook.id;

  @override
  String _json() =>
      '${EntityFile._header(kind)},"notebook":${jsonEncode(notebook.toJson())}}';
}

final class SectionFile extends EntityFile {
  const SectionFile(this.section);

  final Section section;

  @override
  EntityKind get kind => EntityKind.section;

  @override
  String get id => section.id;

  @override
  String _json() =>
      '${EntityFile._header(kind)},"section":${jsonEncode(section.toJson())}}';
}

/// A page whole: where it is and what it is called, its tags, the
/// pictures and files it shows — so their bytes, in the folder's assets,
/// can be found — and its contents.
final class PageFile extends EntityFile {
  PageFile({
    required this.page,
    PageDocument? document,
    this.assets = const <AssetRef>[],
    this.tags = const <String>[],
    List<int>? documentJson,
    this.documentGzipped,
  }) : assert(
         document != null || documentJson != null || documentGzipped != null,
       ),
       _document = document,
       _documentJson = documentJson;

  final PageRef page;
  final List<AssetRef> assets;
  final List<String> tags;

  /// The document already written as JSON, in UTF-8, as the database
  /// keeps it: put in the file as it is, it is neither written again nor
  /// read until [document] is asked for.
  List<int>? get documentJson => _documentJson ??= switch (documentGzipped) {
    final gzipped? => gzip.decode(gzipped),
    null => null,
  };
  List<int>? _documentJson;

  /// The document's JSON gzipped, as the database keeps a long page: not
  /// unpacked until [documentJson] is asked for — as the file is written,
  /// which a long page is away from the window.
  final List<int>? documentGzipped;

  /// Whether writing the file takes long enough that it is written away
  /// from the window: past [heavyBytes] of JSON, or a quarter of that
  /// gzipped, as reading a page is.
  bool get isHeavy => switch (documentGzipped) {
    final gzipped? => gzipped.length >= heavyBytes ~/ 4,
    null => (_documentJson?.length ?? 0) >= heavyBytes,
  };

  /// The page's contents.
  PageDocument get document =>
      _document ??= PageDocument.decode(utf8.decode(documentJson!));
  PageDocument? _document;

  @override
  Uint8List encode() {
    final json = documentJson;
    if (json == null) return super.encode();
    return pageCompression.encode(
      (BytesBuilder(copy: false)
            ..add(utf8.encode(_head()))
            ..add(json)
            ..addByte(0x7D))
          .takeBytes(),
    ) as Uint8List;
  }

  @override
  EntityKind get kind => EntityKind.page;

  @override
  String get id => page.id;

  @override
  String _json() => '${_head()}${document.encode()}}';

  /// The version of the file: of a page agents have changed, if its
  /// document is one — which its JSON says first.
  int get _format {
    if (_document case final document?) {
      return document.formatVersion >= PageDocument.agentFormatVersion
          ? EntityFile.newestFormat
          : EntityFile.format;
    }
    final json = documentJson;
    return json != null && _startsWith(json, _agentHead)
        ? EntityFile.newestFormat
        : EntityFile.format;
  }

  static final List<int> _agentHead = utf8.encode(
    '{"formatVersion":${PageDocument.agentFormatVersion},',
  );

  static bool _startsWith(List<int> bytes, List<int> start) {
    if (bytes.length < start.length) return false;
    for (var i = 0; i < start.length; i++) {
      if (bytes[i] != start[i]) return false;
    }
    return true;
  }

  /// All the file holds up to its document.
  String _head() =>
      '${EntityFile._header(kind, _format)},'
      '"page":${jsonEncode(page.toJson())},'
      '"tags":${jsonEncode(tags)},'
      '"assets":${jsonEncode(<Object?>[for (final asset in assets) asset.toJson()])},'
      '"document":';
}

/// A file of a section, as the notes folder keeps it: its name, place and
/// contents — which are in the folder's assets, by their SHA-256 — and
/// what it held before; and its [text], read from it, so search finds it
/// and an agent reads it on every computer, as a page's is.
final class FileFile extends EntityFile {
  const FileFile(this.file, {this.text = ''});

  final FileRef file;
  final String text;

  /// The assets it holds or held, whose bytes the folder must keep.
  List<AssetRef> get assets => <AssetRef>[
    file.contents.asset,
    for (final held in file.earlier) held.asset,
  ];

  @override
  EntityKind get kind => EntityKind.file;

  @override
  String get id => file.id;

  @override
  String _json() =>
      '${EntityFile._header(kind)},"file":${jsonEncode(file.toJson())},'
      '"text":${jsonEncode(text)}}';
}

/// A chat, as the notes folder keeps it: with whom, what it did with the
/// notes, and what was said — the [transcript] as the app keeps it, which
/// this package does not read.
final class ChatFile extends EntityFile {
  const ChatFile(this.chat, {this.transcript = const <Object?>[]});

  final ChatRef chat;
  final List<Object?> transcript;

  @override
  EntityKind get kind => EntityKind.chat;

  @override
  String get id => chat.id;

  @override
  String _json() =>
      '${EntityFile._header(kind)},"chat":${jsonEncode(chat.toJson())},'
      '"notes":${jsonEncode(chat.notes.toJson())},'
      '"transcript":${jsonEncode(transcript)}}';
}

/// What is left of something deleted for good: that it was, and when, so
/// every copy of the notes lets it go.
final class Tombstone extends EntityFile {
  const Tombstone(this.kind, this.id, this.purgedAt);

  @override
  final EntityKind kind;

  @override
  final String id;
  final int purgedAt;

  @override
  String _json() =>
      '${EntityFile._header(kind)},"id":${jsonEncode(id)},"purgedAt":$purgedAt}';
}
