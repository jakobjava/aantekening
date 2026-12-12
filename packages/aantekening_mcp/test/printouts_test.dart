import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_interchange/aantekening_interchange.dart';
import 'package:aantekening_mcp/aantekening_mcp.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Printouts written on, as most notes are: read with what was typed onto
/// them where it was typed, and drawn with the handwriting over them.
void main() {
  late Directory root;
  late AantekeningStore app;
  late AantekeningStore served;
  late Section section;
  late String worksheet;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('aantekening_printouts_');
    final notes = p.join(root.path, 'Notes');
    app = await AantekeningStore.open(
      notesFolder: notes,
      indexFolder: p.join(root.path, 'app-index'),
      automatic: false,
    );
    final notebook = await app.library.createNotebook(title: 'Physik');
    section = await app.library.createSection(
      notebookId: notebook.id,
      title: 'Sonne',
    );
    worksheet = (await app.assets.importBytes(
      _worksheet(),
      mimeType: 'application/pdf',
    )).id;
    served = await AantekeningStore.open(
      notesFolder: notes,
      indexFolder: p.join(root.path, 'server-index'),
      automatic: false,
    );
  });

  tearDown(() async {
    await served.close();
    await app.close();
    root.deleteSync(recursive: true);
  });

  /// A page of [elements], written to the folder as the app writes it.
  Future<String> page(String title, List<NoteElement> elements) async {
    final made = await app.pages.createPage(
      sectionId: section.id,
      title: title,
    );
    await app.pages.saveDocument(
      made.id,
      PageDocument(id: made.id, elements: elements),
    );
    await app.pages.idle;
    await app.mirror!.flush();
    return made.id;
  }

  /// What `read_notes` answers for [arguments]: its text, and its pictures.
  Future<(String, List<img.Image>)> read(
    Map<String, Object?> arguments, {
    int readingTokens = NoteTools.defaultReadingTokens,
  }) async {
    final server = McpServer(
      name: 'aantekening',
      version: 'test',
      tools: NoteTools(served, readingTokens: readingTokens).tools,
    );
    final answer = (await server.handle(<String, Object?>{
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'tools/call',
      'params': <String, Object?>{'name': 'read_notes', 'arguments': arguments},
    }))!;
    final result = answer['result']! as Map<String, Object?>;
    expect(result['isError'], isFalse, reason: '$result');
    final text = StringBuffer();
    final pictures = <img.Image>[];
    for (final part in result['content']! as List<Object?>) {
      final content = part! as Map<String, Object?>;
      if (content['type'] == 'text') {
        text.writeln(content['text']);
      } else {
        expect(content['mimeType'], 'image/jpeg');
        pictures.add(img.decodeJpg(base64Decode(content['data']! as String))!);
      }
    }
    return (text.toString(), pictures);
  }

  PdfElement printout(String id, {double y = 0}) => PdfElement(
    id: id,
    frame: Frame(x: 0, y: y, width: 595, height: 842),
    createdAt: 0,
    updatedAt: 0,
    assetId: worksheet,
    pageIndex: 0,
    extractedText: 'Name: ________ Aufgabe 1: Berechne die Leuchtkraft.',
  );

  TextElement typed(String id, String text, Frame frame) => TextElement(
    id: id,
    frame: frame,
    createdAt: 0,
    updatedAt: 0,
    z: 1,
    blocks: <TextBlock>[TextBlock.plain(text)],
  );

  InkElement ink(String id, double x, double y) => InkElement(
    id: id,
    frame: Frame(x: x, y: y - 3, width: 100, height: 6),
    createdAt: 0,
    updatedAt: 0,
    z: 2,
    strokes: <InkStroke>[
      InkStroke(
        tool: InkTool.pen,
        color: 0xFF0000FF,
        width: 6,
        points: Float32List.fromList(<double>[x, y, 1, 0, x + 100, y, 1, 0]),
      ),
    ],
  );

  test('a program built with PDFium finds it beside itself', () {
    final bundle = Directory(p.join(root.path, 'bundle'));
    final program = p.join(bundle.path, 'bin', 'aantekening_mcp');
    expect(Printouts.bundledPdfium(program), isNull, reason: 'none there');
    final name = Platform.isWindows
        ? 'pdfium.dll'
        : Platform.isMacOS
        ? 'libpdfium.dylib'
        : 'libpdfium.so';
    final library = File(p.join(bundle.path, 'lib', name))
      ..createSync(recursive: true);
    expect(Printouts.bundledPdfium(program), library.path);
  });

  test('what was typed onto a printout is read in its blanks', () async {
    final id = await page('Arbeitsblatt', <NoteElement>[
      printout('sheet'),
      typed('name', 'Max', const Frame(x: 140, y: 96, width: 90, height: 20)),
      typed(
        'answer',
        r'$L = 3{,}8 \cdot 10^{26}\,\mathrm{W}$',
        const Frame(x: 60, y: 164, width: 300, height: 20),
      ),
    ]);
    final (text, pictures) = await read(<String, Object?>{'id': id});
    expect(text, contains('Name: ⟦Max⟧'));
    final task = text.indexOf('Aufgabe 1');
    final answer = text.indexOf(r'⟦$L = 3{,}8');
    expect(task, greaterThanOrEqualTo(0));
    expect(answer, greaterThan(task), reason: 'under the task it answers');
    final body = text.substring(0, text.indexOf('Elements, for edit_page'));
    expect(
      body.indexOf('Max'),
      body.lastIndexOf('Max'),
      reason: 'read once, in its place, not again after the printout',
    );
    expect(pictures, isEmpty, reason: 'nothing on it is only seen');
  });

  test('handwriting over a printout is drawn where it was written', () async {
    final id = await page('Mitschrift', <NoteElement>[
      printout('sheet'),
      ink('writing', 300, 400),
    ]);
    final (text, pictures) = await read(<String, Object?>{'id': id});
    expect(text, contains('[Picture 1: '));
    expect(text, contains('Picture 1 of Mitschrift:'));
    expect(pictures, hasLength(1));
    final picture = pictures.single;
    expect(
      picture.width > picture.height ? picture.width : picture.height,
      VisualDrawing.longest,
    );
    // The page and the writing, with room round them: page units to pixels.
    final scale = picture.height / (842 + 2 * VisualDrawing.margin);
    img.Pixel at(double x, double y) => picture.getPixel(
      ((x + VisualDrawing.margin) * scale).round(),
      ((y + VisualDrawing.margin) * scale).round(),
    );
    final written = at(350, 400);
    expect(written.b, greaterThan(150), reason: 'the blue ink');
    expect(written.r, lessThan(100));
    final blank = at(350, 600);
    expect(blank.r + blank.g + blank.b, greaterThan(700), reason: 'paper');
  });

  test('handwriting on its own is a picture too', () async {
    final id = await page('Skizze', <NoteElement>[ink('sketch', 100, 100)]);
    final (text, pictures) = await read(<String, Object?>{'id': id});
    expect(text, contains('[Picture 1: Handwriting or a drawing'));
    expect(pictures, hasLength(1));
  });

  test('a page of more pictures than one answer holds goes on in the '
      'next, its text not given again', () async {
    final id = await page('Skript', <NoteElement>[
      printout('one'),
      ink('first', 300, 400),
      printout('two', y: 900),
      ink('second', 300, 1300),
    ]);
    final (first, firstPictures) = await read(<String, Object?>{
      'id': id,
    }, readingTokens: 3000);
    expect(firstPictures, hasLength(1));
    expect(first, contains('[Picture 2: '), reason: 'named in the text');
    expect(first, contains('start 0 and picture 2 goes on'));

    final (rest, restPictures) = await read(<String, Object?>{
      'id': id,
      'picture': 2,
    }, readingTokens: 3000);
    expect(restPictures, hasLength(1));
    expect(rest, contains('Picture 2 of Skript:'));
    expect(rest, isNot(contains('# Skript')));
    expect(rest, isNot(contains('goes on')));
  });
}

/// A worksheet of one A4 page: a line for the name, and a task.
Uint8List _worksheet() {
  final bytes = BytesBuilder();
  PdfWriter(bytes.add)
    ..addPage(
      width: 595,
      height: 842,
      text: <PdfText>[
        (text: 'Name: ________', x: 60, y: 100, width: 180, height: 16),
        (
          text: 'Aufgabe 1: Berechne die Leuchtkraft.',
          x: 60,
          y: 140,
          width: 300,
          height: 16,
        ),
      ],
    )
    ..finish(title: 'Arbeitsblatt');
  return bytes.takeBytes();
}
