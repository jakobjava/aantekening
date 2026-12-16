/// The files of sections as tools for an agent (ADR 60): listed with the
/// pages, found by search, read, and added or replaced as anyone adds one.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:path/path.dart' as p;

import 'chat_trace.dart';
import 'mcp_server.dart';
import 'page_reading.dart';
import 'printouts.dart';

/// What the tools say of the files of [_store], and `add_file`.
final class FileTools {
  FileTools(
    this._store,
    this._printouts, {
    required this.agent,
    this.trace,
    this.readingTokens = 20000,
  });

  final AantekeningStore _store;
  final Printouts _printouts;

  /// What the agent calling is called, as the person is shown it.
  final String Function() agent;

  /// The chat the agent is in, if it is in one of the app's.
  final ChatTrace? trace;

  /// About how many tokens of a file one call of `read_notes` gives.
  final int readingTokens;

  /// The most a file brought in from a path may hold.
  static const int largest = 256 * 1024 * 1024;

  /// The files of [sectionId], a line to each, for `list_pages`; empty if
  /// it has none.
  Future<String> listing(String sectionId) async {
    final files = await _store.files.listFiles(sectionId);
    if (files.isEmpty) return '';
    final out = StringBuffer('Files of the section, read with read_notes:\n');
    for (final file in files) {
      out.writeln('- ${_line(file)}');
    }
    return out.toString();
  }

  /// [file] in a line: its name, id, kind, day and maker.
  static String _line(FileRef file) {
    final made = file.contents.by == null
        ? ''
        : ', made by ${file.contents.by}';
    return '${file.title}  (file ${file.id}, ${file.mimeType}, '
        '${PageReader.dayOf(DateTime.fromMillisecondsSinceEpoch(file.updatedAt))}'
        '$made)';
  }

  /// The files [query] finds, as `search_notes` gives them; empty if none.
  Future<String> found(
    String query, {
    required int limit,
    String? notebookId,
    String? sectionId,
    required Future<String> Function(Section section) pathOf,
  }) async {
    final hits = await _store.files.search(
      query,
      limit: limit,
      notebookId: notebookId,
      sectionId: sectionId,
    );
    if (hits.isEmpty) return '';
    final out = StringBuffer();
    for (final hit in hits) {
      final section = await _store.library.findSection(hit.file.sectionId);
      final path = section == null ? '' : ' — ${await pathOf(section)}';
      final words = hit.snippet
          .replaceAll(SnippetMarkers.start, '**')
          .replaceAll(SnippetMarkers.end, '**')
          .replaceAll('\n', ' ');
      out
        ..writeln('- ${hit.file.title}$path (file ${hit.file.id})')
        ..writeln('  $words');
    }
    return out.toString();
  }

  /// File [id], if it is one out of the bin: its text from part [start],
  /// for `read_notes`; null if [id] names no file.
  Future<List<ToolPart>?> read(String id, {required int start}) async {
    final file = await _store.files.findFile(id);
    if (file == null || file.isDeleted) return null;
    trace?.record('read', file.id);
    var text = await _store.files.textOf(file.id);
    if (text.isEmpty && file.mimeType == 'application/pdf') {
      text = await _printouts.textOf(file.contents.asset.id);
    }
    if (text.trim().isEmpty) {
      return <ToolPart>[
        TextPart(
          'The file ${file.title} (${file.mimeType}) holds no text that can '
          'be read here: a scan, a picture, or a kind of file not read.',
        ),
      ];
    }
    final size = readingTokens * 3;
    final parts = (text.length / size).ceil();
    final part = start.clamp(0, parts - 1);
    final end = ((part + 1) * size).clamp(0, text.length);
    return <ToolPart>[
      TextPart(
        '# ${file.title}\n'
        '(file ${file.id}, ${file.mimeType}${parts > 1 ? ', part ${part + 1} '
                  'of $parts' : ''})\n\n'
        '${text.substring(part * size, end)}'
        '${part + 1 < parts ? '\n\nread_notes with id ${file.id} and start '
                  '${part + 1} goes on.' : ''}',
      ),
    ];
  }

  McpTool tool(
    Future<List<ToolPart>> Function(Future<Object> Function()) fresh,
  ) => McpTool(
    name: 'add_file',
    title: 'Add file',
    description:
        'Adds a file to a section, beside its pages, as the person '
        'adds one: a summary as a PDF, a Lernskript or overview as a '
        'page of HTML, a sheet of exercises. The person opens it with '
        'the program their computer opens its kind with — a page of '
        'HTML in their browser. Give its content as text (HTML, '
        'Markdown, LaTeX, CSV …), or the path of a file you wrote, for '
        'a PDF or anything not text. Given file_id, replaces what that '
        'file holds instead; what it held is kept, and the person can '
        'take it back. Use create_page instead for notes to be read '
        'and written in the app.',
    parameters: const <String, Map<String, Object?>>{
      'section_id': <String, Object?>{
        'type': 'string',
        'description':
            'The id of the section it goes into, from list_notebooks; '
            'not needed with file_id.',
      },
      'name': <String, Object?>{
        'type': 'string',
        'description':
            'Its name, with the extension that says its kind: '
            '"Integrale.html", "Zusammenfassung.pdf". Not needed with '
            'file_id, unless it is to be renamed.',
      },
      'content': <String, Object?>{
        'type': 'string',
        'description': 'What it holds, as text.',
      },
      'path': <String, Object?>{
        'type': 'string',
        'description':
            'Instead of content: the absolute path of a file on this '
            'computer to copy in.',
      },
      'file_id': <String, Object?>{
        'type': 'string',
        'description':
            'The id of a file of the notes whose contents to replace, '
            'from list_pages or search_notes.',
      },
    },
    readOnly: false,
    call: (arguments) => fresh(() => _add(arguments)),
  );

  Future<String> _add(Map<String, Object?> arguments) async {
    String? given(String name) => switch (arguments[name]) {
      final String value when value.trim().isNotEmpty => value,
      _ => null,
    };
    final content = arguments['content'];
    final path = given('path');
    if ((content is String) == (path != null)) {
      throw const ToolFailure('Give either content or path, one of them.');
    }
    final fileId = given('file_id');
    final existing = fileId == null
        ? null
        : await _store.files.findFile(fileId);
    if (fileId != null && (existing == null || existing.isDeleted)) {
      throw ToolFailure('No file has the id $fileId; list_pages gives them.');
    }
    final name =
        given('name')?.trim() ?? existing?.title ?? p.basename(path ?? '');
    if (name.isEmpty || name.contains('/') || name.contains(r'\')) {
      throw const ToolFailure('name is the file\'s name, with no folders.');
    }
    final Uint8List bytes;
    if (path != null) {
      final file = File(path);
      if (!p.isAbsolute(path) || !file.existsSync()) {
        throw ToolFailure('There is no file at $path.');
      }
      if (file.lengthSync() > largest) {
        throw const ToolFailure('The file is larger than 256 MiB.');
      }
      bytes = await file.readAsBytes();
    } else {
      bytes = Uint8List.fromList(utf8.encode(content! as String));
    }
    final mimeType = path == null
        ? mimeTypeOfName(name)
        : mimeTypeOf(bytes, name: name);
    final asset = await _store.assets.importBytes(
      bytes,
      mimeType: mimeType,
      originalName: name,
    );
    var text = readableText(bytes, mimeType) ?? '';
    if (mimeType == 'application/pdf') {
      text = await _printouts.textOf(asset.id);
    }
    final FileRef file;
    final Section section;
    if (existing != null) {
      section = await _section(existing.sectionId);
      file = await _store.files.replaceContents(
        existing.id,
        asset: asset,
        text: text,
        by: agent(),
        chat: trace?.chat,
      );
      if (name != existing.title) await _store.files.renameFile(file.id, name);
      trace?.record('edited', file.id);
    } else {
      final sectionId = given('section_id');
      if (sectionId == null) {
        throw const ToolFailure('section_id is missing: it is a string.');
      }
      section = await _section(sectionId);
      file = await _store.files.addFile(
        sectionId: section.id,
        title: name,
        asset: asset,
        text: text,
        by: agent(),
        chat: trace?.chat,
      );
      trace?.record('made', file.id);
    }
    // Written to the notes folder now, for the app to read.
    await _store.mirror?.flush();
    return '${existing == null ? 'Added' : 'Replaced what is in'} the file '
        '$name in ${section.title} (file ${file.id}, $mimeType'
        '${text.isEmpty ? ', no text read from it' : ''}). The app shows it '
        'within a moment.';
  }

  Future<Section> _section(String id) async {
    final section = await _store.library.findSection(id);
    if (section == null || section.isDeleted) {
      throw ToolFailure(
        'No section has the id $id; list_notebooks gives the sections.',
      );
    }
    return section;
  }
}
