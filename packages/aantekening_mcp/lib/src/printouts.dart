/// The PDFs and pictures the notes show, read and drawn without the app:
/// a printout's words where they stand on the page, and its pages and
/// pictures as pixels.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfrx_engine/pdfrx_engine.dart';

/// Reads and draws the printouts and pictures in [_assets] (see the library
/// comment), with PDFium, as the app does.
///
/// What it opens stays open until [close]: for one answer, whose pages
/// may show the same PDF many times.
final class Printouts {
  Printouts(this._assets, {IOSink? log}) : _log = log ?? stderr;

  final AssetStore _assets;
  final IOSink _log;

  /// Whether PDFium could be loaded: tried once, the first time a PDF is
  /// asked for. Without it, printouts are read from the text kept with
  /// them, and are not drawn.
  static Future<bool> get pdfium => _pdfium ??= () async {
    try {
      // Built by `dart build cli`, PDFium is beside the program, where
      // nothing else looks for it: elsewhere it is found as `dart run`
      // and `dart test` leave it.
      Pdfrx.pdfiumModulePath ??= bundledPdfium(Platform.resolvedExecutable);
      await pdfrxInitialize();
      return true;
    } on Object catch (error) {
      stderr.writeln('PDFium could not be loaded: $error');
      return false;
    }
  }();
  static Future<bool>? _pdfium;

  /// The PDFium a program at [executable] was built with, in the `lib`
  /// folder beside its `bin`, as `dart build cli` lays it out; null if
  /// there is none there.
  static String? bundledPdfium(String executable) {
    final name = Platform.isWindows
        ? 'pdfium.dll'
        : Platform.isMacOS
        ? 'libpdfium.dylib'
        : 'libpdfium.so';
    final file = File(p.join(p.dirname(p.dirname(executable)), 'lib', name));
    return file.existsSync() ? file.path : null;
  }

  final Map<String, Future<PdfDocument?>> _documents =
      <String, Future<PdfDocument?>>{};
  final Map<String, Future<img.Image?>> _pictures =
      <String, Future<img.Image?>>{};

  /// The words of [printout] and where each lies on the note's page, in
  /// page units, from its PDF's own text, as the PDF of the page reads
  /// them: none for a page whose PDF has no text or cannot be read, or
  /// that is turned.
  Future<List<SheetGlyph>> wordsOn(PdfElement printout) async {
    final frame = printout.frame;
    if (frame.rotation != 0) return const <SheetGlyph>[];
    final page = await _page(printout.assetId, printout.pageIndex);
    if (page == null) return const <SheetGlyph>[];
    try {
      final text = await page.loadStructuredText();
      if (text.charRects.length != text.fullText.length) {
        return const <SheetGlyph>[];
      }
      return wordsOf(text.fullText, <Aabb>[
        for (final rect in text.charRects) _share(rect, page),
      ], frame);
    } on Object catch (error) {
      _log.writeln('The text of a printout could not be read: $error');
      return const <SheetGlyph>[];
    }
  }

  /// [text]'s words, each with the box round its characters, in [frame]:
  /// the text split where it has a space or a break, or where the next
  /// character stands on another line. [boxes] are the characters', one
  /// to each, in shares of the page from its top-left corner.
  ///
  /// A font with no shapes of its own — the unseen text a scan read by
  /// machine, or a PDF this app wrote, lays over its pictures — gives its
  /// characters boxes with no height, only a baseline; each is given one,
  /// as high as it is wide and a half again, rising from it, so its line
  /// is found.
  static List<SheetGlyph> wordsOf(String text, List<Aabb> boxes, Frame frame) {
    Aabb place(Aabb share) {
      final box = Aabb(
        frame.x + share.left * frame.width,
        frame.y + share.top * frame.height,
        frame.x + share.right * frame.width,
        frame.y + share.bottom * frame.height,
      );
      if (box.width <= 0 || box.height >= box.width * 0.2) return box;
      return Aabb(
        box.left,
        box.bottom - box.width * 1.5,
        box.right,
        box.bottom,
      );
    }

    final out = <SheetGlyph>[];
    final word = StringBuffer();
    Aabb? box;
    void end() {
      final around = box;
      if (word.isNotEmpty && around != null) {
        out.add((text: word.toString(), box: around));
      }
      word.clear();
      box = null;
    }

    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      final at = place(boxes[i]);
      if (char.trim().isEmpty || at.isEmpty) {
        end();
        continue;
      }
      final around = box;
      if (around != null &&
          (at.top >= around.bottom || at.bottom <= around.top)) {
        end();
      }
      word.write(char);
      box = around == null
          ? at
          : Aabb(
              math.min(around.left, at.left),
              math.min(around.top, at.top),
              math.max(around.right, at.right),
              math.max(around.bottom, at.bottom),
            );
    }
    end();
    return out;
  }

  /// [rect], measured up from the foot of [page] as PDF measures it, in
  /// shares of the page as it is shown, down from its top-left corner.
  static Aabb _share(PdfRect rect, PdfPage page) {
    final shown = rect.rotate(page.rotation.index, page);
    return Aabb(
      shown.left / page.width,
      (page.height - shown.top) / page.height,
      shown.right / page.width,
      (page.height - shown.bottom) / page.height,
    );
  }

  /// How wide page [index] of the PDF [assetId] is for how high it is, as
  /// it is shown; null where it cannot be read.
  Future<double?> aspectOf(String assetId, int index) async {
    final page = await _page(assetId, index);
    return page == null || page.height <= 0 ? null : page.width / page.height;
  }

  /// Page [index] of the PDF [assetId], drawn [width] by [height] pixels
  /// on white; null where it cannot be.
  Future<img.Image?> drawPage(
    String assetId,
    int index, {
    required int width,
    required int height,
  }) async {
    final page = await _page(assetId, index);
    if (page == null || width < 1 || height < 1) return null;
    try {
      final drawn = await page.render(
        width: width,
        height: height,
        fullWidth: width.toDouble(),
        fullHeight: height.toDouble(),
        backgroundColor: 0xFFFFFFFF,
      );
      if (drawn == null) return null;
      try {
        return img.Image.fromBytes(
          width: drawn.width,
          height: drawn.height,
          bytes: Uint8List.fromList(drawn.pixels).buffer,
          numChannels: 4,
          order: img.ChannelOrder.bgra,
        );
      } finally {
        drawn.dispose();
      }
    } on Object catch (error) {
      _log.writeln('A printout could not be drawn: $error');
      return null;
    }
  }

  /// The picture [assetId], as its pixels; null where it cannot be read.
  Future<img.Image?> picture(String assetId) =>
      _pictures[assetId] ??= () async {
        final file = await _file(assetId);
        if (file == null) return null;
        try {
          return img.decodeImage(await file.readAsBytes());
        } on Object catch (error) {
          _log.writeln('A picture could not be read: $error');
          return null;
        }
      }();

  /// Lets go of every PDF and picture opened.
  Future<void> close() async {
    final documents = _documents.values.toList();
    _documents.clear();
    _pictures.clear();
    for (final document in documents) {
      try {
        await (await document)?.dispose();
      } on Object {
        // Gone with the program, if not now.
      }
    }
  }

  /// The text of the PDF asset [assetId], its pages one after another, as
  /// its own text has it: empty for a PDF with none, such as a scan, or
  /// without PDFium.
  Future<String> textOf(String assetId) async {
    final document = await (_documents[assetId] ??= _open(assetId));
    if (document == null) return '';
    final out = StringBuffer();
    for (final page in document.pages) {
      try {
        final text = (await page.loadText())?.fullText.trim() ?? '';
        if (text.isEmpty) continue;
        if (out.isNotEmpty) out.write('\n\n');
        out.write(text);
      } on Object catch (error) {
        _log.writeln('The text of a PDF\'s page could not be read: $error');
      }
      if (out.length > readableTextLimit) break;
    }
    return out.length > readableTextLimit
        ? out.toString().substring(0, readableTextLimit)
        : out.toString();
  }

  Future<PdfPage?> _page(String assetId, int index) async {
    final document = await (_documents[assetId] ??= _open(assetId));
    if (document == null || index < 0 || index >= document.pages.length) {
      return null;
    }
    return document.pages[index];
  }

  Future<PdfDocument?> _open(String assetId) async {
    if (!await pdfium) return null;
    final file = await _file(assetId);
    if (file == null) return null;
    try {
      return await PdfDocument.openFile(file.path);
    } on Object catch (error) {
      _log.writeln('A PDF could not be opened: $error');
      return null;
    }
  }

  Future<File?> _file(String assetId) async {
    final asset = await _assets.find(assetId);
    if (asset == null) return null;
    final file = _assets.fileFor(asset);
    return file.existsSync() ? file : null;
  }
}
