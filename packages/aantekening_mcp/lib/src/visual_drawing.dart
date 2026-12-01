/// What on a page can only be seen — a printout written on, a picture,
/// handwriting — drawn as a picture for an agent to look at.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:image/image.dart' as img;

import 'printouts.dart';

/// A picture drawn: a JPEG, and how many pixels wide and high it is.
typedef Picture = ({Uint8List jpeg, int width, int height});

/// Draws a page's visuals (see the library comment) as JPEGs: the printout
/// or picture as it is, and the ink over it as it was written. Typed text
/// is not drawn; it is read, where it stands, with the page's text.
final class VisualDrawing {
  VisualDrawing(this._printouts);

  final Printouts _printouts;

  /// The longest side of a picture, in pixels: a sheet of A4 at some 135
  /// dots an inch, which handwriting can be read at, and as large as a
  /// model takes a picture without making it smaller first.
  static const int longest = 1568;

  /// How much larger than the page a small drawing is drawn, at most.
  static const double largest = 2;

  /// The room left round what is drawn, in page units.
  static const double margin = 12;

  /// [visual] of [document] as a JPEG; null where nothing of it could be
  /// drawn.
  Future<Picture?> draw(PageDocument document, DigestVisual visual) async {
    final bounds = visual.bounds;
    if (bounds == null || bounds.isEmpty) return _alone(visual);
    final region = Aabb(
      bounds.left - margin,
      bounds.top - margin,
      bounds.right + margin,
      bounds.bottom + margin,
    );
    final scale = math.min(
      longest / math.max(region.width, region.height),
      largest,
    );
    final canvas = img.Image(
      width: math.max(1, (region.width * scale).round()),
      height: math.max(1, (region.height * scale).round()),
    );
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    final place = _Place(region, scale);
    final shown = visual.elementIds.toSet();
    var drawn = false;
    // Sheets first, then the ink over them, each as the page layers it.
    for (final element in document.sortedByZ) {
      if (!shown.contains(element.id) || element is InkElement) continue;
      drawn |= await _sheet(canvas, place, element);
    }
    for (final element in document.sortedByZ) {
      if (element is! InkElement || !shown.contains(element.id)) continue;
      for (final stroke in element.strokes) {
        _stroke(canvas, place, stroke);
        drawn = true;
      }
    }
    return drawn ? _jpeg(canvas) : null;
  }

  /// A PDF page or picture in a text box, with nothing on it: drawn by
  /// itself.
  Future<Picture?> _alone(DigestVisual visual) async {
    final assetId = visual.assetId;
    if (assetId == null) return null;
    final pageIndex = visual.pdfPageIndex;
    img.Image? image;
    if (pageIndex != null) {
      final aspect = await _printouts.aspectOf(assetId, pageIndex);
      if (aspect == null) return null;
      final (width, height) = aspect >= 1
          ? (longest, (longest / aspect).round())
          : ((longest * aspect).round(), longest);
      image = await _printouts.drawPage(
        assetId,
        pageIndex,
        width: width,
        height: height,
      );
    } else {
      final picture = await _printouts.picture(assetId);
      if (picture == null) return null;
      image = math.max(picture.width, picture.height) > longest
          ? img.copyResize(
              picture,
              width: picture.width >= picture.height ? longest : null,
              height: picture.width >= picture.height ? null : longest,
              interpolation: img.Interpolation.average,
            )
          : picture;
    }
    return image == null ? null : _jpeg(_opaque(image));
  }

  /// Draws [element] — a printout, a picture, or a text box holding them —
  /// onto [canvas], saying whether anything of it was drawn.
  Future<bool> _sheet(
    img.Image canvas,
    _Place place,
    NoteElement element,
  ) async {
    final frame = element.frame;
    switch (element) {
      case PdfElement(:final assetId, :final pageIndex):
        return _pdf(canvas, place, assetId, pageIndex, frame.bounds);
      case ImageElement(:final assetId, :final fit):
        return _picture(canvas, place, assetId, frame.bounds, fit);
      case TextElement(:final blocks):
        // Its printouts and pictures, a line under another down the box,
        // as wide as it lets them be: where the box's text lays them out,
        // near enough to see the writing over them where it was written.
        var top = frame.y;
        var drew = false;
        for (final block in blocks) {
          final embed = block.embed;
          if (embed == null ||
              (embed.kind != EmbedKind.pdfPage &&
                  embed.kind != EmbedKind.image)) {
            continue;
          }
          final width = embed.width > 0
              ? math.min(embed.width, frame.width)
              : frame.width;
          final aspect = embed.kind == EmbedKind.pdfPage
              ? await _printouts.aspectOf(embed.assetId, embed.pageIndex) ??
                    embed.aspectRatio
              : embed.aspectRatio;
          final box = Aabb(frame.x, top, frame.x + width, top + width / aspect);
          drew |= embed.kind == EmbedKind.pdfPage
              ? await _pdf(canvas, place, embed.assetId, embed.pageIndex, box)
              : await _picture(
                  canvas,
                  place,
                  embed.assetId,
                  box,
                  MediaFit.stretch,
                );
          top = box.bottom;
        }
        return drew;
      default:
        return false;
    }
  }

  Future<bool> _pdf(
    img.Image canvas,
    _Place place,
    String assetId,
    int pageIndex,
    Aabb box,
  ) async {
    final at = place.box(box);
    final page = await _printouts.drawPage(
      assetId,
      pageIndex,
      width: at.width.round(),
      height: at.height.round(),
    );
    if (page == null) return false;
    img.compositeImage(
      canvas,
      page,
      dstX: at.left.round(),
      dstY: at.top.round(),
    );
    return true;
  }

  Future<bool> _picture(
    img.Image canvas,
    _Place place,
    String assetId,
    Aabb box,
    MediaFit fit,
  ) async {
    final picture = await _printouts.picture(assetId);
    if (picture == null || picture.width < 1 || picture.height < 1) {
      return false;
    }
    var at = place.box(box);
    if (fit == MediaFit.contain) {
      final scale = math.min(
        at.width / picture.width,
        at.height / picture.height,
      );
      final width = picture.width * scale;
      final height = picture.height * scale;
      at = Aabb.fromLTWH(
        at.centerX - width / 2,
        at.centerY - height / 2,
        width,
        height,
      );
    }
    final width = math.max(1, at.width.round());
    final height = math.max(1, at.height.round());
    img.compositeImage(
      canvas,
      img.copyResize(
        picture,
        width: width,
        height: height,
        interpolation: img.Interpolation.average,
      ),
      dstX: at.left.round(),
      dstY: at.top.round(),
    );
    return true;
  }

  /// Draws [stroke] as it was written: a pen's width following the
  /// pressure, a highlighter's translucent.
  static void _stroke(img.Image canvas, _Place place, InkStroke stroke) {
    final points = stroke.points;
    final count = points.length ~/ InkStroke.stride;
    if (count == 0) return;
    final argb = stroke.color;
    final highlighter = stroke.tool == InkTool.highlighter;
    final color = img.ColorRgba8(
      (argb >> 16) & 0xFF,
      (argb >> 8) & 0xFF,
      argb & 0xFF,
      highlighter ? 90 : (argb >> 24) & 0xFF,
    );
    final evenly = highlighter || stroke.tool == InkTool.marker;
    double widthAt(int i) {
      final pressure = points[i * InkStroke.stride + 2].clamp(0.0, 1.0);
      final width = stroke.width * place.scale;
      return math.max(1, evenly ? width : width * (0.5 + 0.5 * pressure));
    }

    double x(int i) => place.x(points[i * InkStroke.stride]);
    double y(int i) => place.y(points[i * InkStroke.stride + 1]);
    if (count == 1) {
      img.fillCircle(
        canvas,
        x: x(0).round(),
        y: y(0).round(),
        radius: math.max(1, (widthAt(0) / 2).round()),
        color: color,
        antialias: true,
      );
      return;
    }
    for (var i = 1; i < count; i++) {
      final width = widthAt(i);
      img.drawLine(
        canvas,
        x1: x(i - 1).round(),
        y1: y(i - 1).round(),
        x2: x(i).round(),
        y2: y(i).round(),
        color: color,
        thickness: width,
        antialias: !highlighter,
      );
      // Round joints, so a thick line has no notches where it turns.
      if (width >= 3 && !highlighter) {
        img.fillCircle(
          canvas,
          x: x(i).round(),
          y: y(i).round(),
          radius: (width / 2).round(),
          color: color,
        );
      }
    }
  }

  static Picture _jpeg(img.Image image) => (
    jpeg: img.encodeJpg(image, quality: 85),
    width: image.width,
    height: image.height,
  );

  /// [image] on white, for a JPEG, which keeps no transparency.
  static img.Image _opaque(img.Image image) {
    if (!image.hasAlpha) return image;
    final white = img.Image(width: image.width, height: image.height);
    img.fill(white, color: img.ColorRgb8(255, 255, 255));
    return img.compositeImage(white, image);
  }
}

/// Where page units fall on a picture of [region], drawn [scale] pixels to
/// a unit.
final class _Place {
  const _Place(this.region, this.scale);

  final Aabb region;
  final double scale;

  double x(double pageX) => (pageX - region.left) * scale;
  double y(double pageY) => (pageY - region.top) * scale;

  Aabb box(Aabb page) =>
      Aabb(x(page.left), y(page.top), x(page.right), y(page.bottom));
}
