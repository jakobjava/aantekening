/// A paragraph that draws its own caret, selection and search matches, and
/// the source of the formula being edited, drawn over the text it is in.
library;

import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../look/chalk.dart';
import 'block_view.dart';

/// What to draw over and under one block's text, in laid-out offsets.
@immutable
class BlockDecoration {
  const BlockDecoration({
    this.selection,
    this.caret,
    this.caretAffinity = TextAffinity.downstream,
    this.typingStyle,
    this.composing,
    this.matches = const <TextRange>[],
    this.misspellings = const <TextRange>[],
    this.added = const <TextRange>[],
    this.hiddenAt = const <int>[],
  });

  static const BlockDecoration none = BlockDecoration();

  /// The part of this block that is selected, if any.
  final TextSelection? selection;

  /// Where the caret is, when it is in this block.
  final int? caret;

  /// Which side of a line break the caret belongs to.
  final TextAffinity caretAffinity;

  /// The style what is typed next will have, when it differs from the text
  /// at the caret: a font size chosen with nothing selected. The caret is
  /// drawn at its size, as it will be once something is typed.
  final TextStyle? typingStyle;

  /// Text the input method is still composing, underlined.
  final TextRange? composing;

  /// Words a search found, marked behind the text.
  final List<TextRange> matches;

  /// Words spelled wrongly, underlined with a wavy line.
  final List<TextRange> misspellings;

  /// What agents added, tinted, while their changes are shown (ADR 59).
  final List<TextRange> added;

  /// Where agents hid text, marked, while their changes are shown.
  final List<int> hiddenAt;

  @override
  bool operator ==(Object other) =>
      other is BlockDecoration &&
      other.selection == selection &&
      other.caret == caret &&
      other.caretAffinity == caretAffinity &&
      other.typingStyle == typingStyle &&
      other.composing == composing &&
      listEquals(other.matches, matches) &&
      listEquals(other.misspellings, misspellings) &&
      listEquals(other.added, added) &&
      listEquals(other.hiddenAt, hiddenAt);

  @override
  int get hashCode => Object.hash(
    selection,
    caret,
    caretAffinity,
    typingStyle,
    composing,
    Object.hashAll(matches),
    Object.hashAll(misspellings),
    Object.hashAll(added),
    Object.hashAll(hiddenAt),
  );
}

/// Colours and sizes for [BlockParagraph].
@immutable
class BlockPaint {
  const BlockPaint({
    required this.caretColor,
    required this.selectionColor,
    required this.formulaColor,
    required this.composingColor,
    required this.matchColor,
    required this.misspellingColor,
    this.formulaOutline,
    this.caretWidth = 1.6,
    this.addedColor = const Color(0x3D4F7A3F),
    this.hiddenColor = PaperChalk.removed,
  });

  /// Behind what agents added, while their changes are shown.
  final Color addedColor;

  /// What marks where agents hid text.
  final Color hiddenColor;

  final Color caretColor;
  final Color selectionColor;
  final Color formulaColor;

  /// Behind the words a search found.
  final Color matchColor;

  /// The wavy line beneath a word spelled wrongly.
  final Color misspellingColor;

  /// Behind the source of the formula being edited, and the line round it.
  final Color? formulaOutline;
  final Color composingColor;

  /// Caret width in screen pixels. It is converted to the paragraph's own
  /// units when painted, so the caret stays a crisp line at any zoom without
  /// the text box having to rebuild whenever the zoom changes.
  final double caretWidth;

  @override
  bool operator ==(Object other) =>
      other is BlockPaint &&
      other.caretColor == caretColor &&
      other.selectionColor == selectionColor &&
      other.formulaColor == formulaColor &&
      other.formulaOutline == formulaOutline &&
      other.composingColor == composingColor &&
      other.matchColor == matchColor &&
      other.misspellingColor == misspellingColor &&
      other.caretWidth == caretWidth &&
      other.addedColor == addedColor &&
      other.hiddenColor == hiddenColor;

  @override
  int get hashCode => Object.hash(
    caretColor,
    selectionColor,
    formulaColor,
    formulaOutline,
    composingColor,
    matchColor,
    misspellingColor,
    caretWidth,
    addedColor,
    hiddenColor,
  );
}

/// Wraps a [RichText] and paints the editing decorations around it.
///
/// Drawing these here rather than in an overlay keeps them in the paragraph's
/// own coordinate space, so they move, wrap and scale with the text for free.
class BlockParagraph extends SingleChildRenderObjectWidget {
  const BlockParagraph({
    required this.decoration,
    required this.paint,
    required this.caretVisible,
    required RichText super.child,
    this.view,
    super.key,
  });

  /// The block as it is laid out, for what reads the text as it was
  /// written — a formula as its source — where it lies.
  final BlockView? view;

  final BlockDecoration decoration;
  final BlockPaint paint;

  /// Toggled by the editor to blink the caret without rebuilding anything.
  final ValueListenable<bool> caretVisible;

  @override
  RenderBlockParagraph createRenderObject(BuildContext context) =>
      RenderBlockParagraph(
        decoration: decoration,
        blockPaint: paint,
        caretVisible: caretVisible,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderBlockParagraph renderObject,
  ) {
    renderObject
      ..decoration = decoration
      ..blockPaint = paint
      ..caretVisible = caretVisible;
  }
}

class RenderBlockParagraph extends RenderProxyBox {
  RenderBlockParagraph({
    required this._decoration,
    required this._blockPaint,
    required this._caretVisible,
  });

  /// The laid-out text; offsets in [BlockDecoration] refer to it.
  RenderParagraph get paragraph => child! as RenderParagraph;

  BlockDecoration get decoration => _decoration;
  BlockDecoration _decoration;
  set decoration(BlockDecoration value) {
    if (value == _decoration) return;
    _decoration = value;
    markNeedsPaint();
  }

  BlockPaint get blockPaint => _blockPaint;
  BlockPaint _blockPaint;
  set blockPaint(BlockPaint value) {
    if (value == _blockPaint) return;
    _blockPaint = value;
    markNeedsPaint();
  }

  ValueListenable<bool> get caretVisible => _caretVisible;
  ValueListenable<bool> _caretVisible;
  set caretVisible(ValueListenable<bool> value) {
    if (identical(value, _caretVisible)) return;
    if (attached) _caretVisible.removeListener(_onBlink);
    _caretVisible = value;
    if (attached) _caretVisible.addListener(_onBlink);
    markNeedsPaint();
  }

  void _onBlink() {
    if (_decoration.caret != null) markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _caretVisible.addListener(_onBlink);
  }

  @override
  void detach() {
    _caretVisible.removeListener(_onBlink);
    super.detach();
  }

  @override
  void performLayout() {
    final text = paragraph..layout(constraints, parentUsesSize: true);
    // Spaces at the end of the text take no room in the framework's measure
    // of a line, yet the caret goes after them; the paragraph widens to
    // hold them, so a box sizing itself to its text widens as a space is
    // typed, as it does for a letter.
    final spaces = _trailingSpaces();
    size = constraints.constrain(
      Size(
        spaces == null ? text.size.width : math.max(text.size.width, spaces),
        text.size.height,
      ),
    );
  }

  /// Where the spaces the text ends with end, if it ends with any.
  double? _trailingSpaces() {
    final length = paragraph.text.toPlainText().length;
    if (length == 0 || !_isSpaceAt(length - 1)) return null;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: length - 1, extentOffset: length),
    );
    return boxes.isEmpty ? null : boxes.last.right;
  }

  bool _isSpaceAt(int index) {
    final unit = paragraph.text.codeUnitAt(index);
    return unit != null &&
        (unit == 0x20 ||
            unit == 0x09 ||
            unit == 0x1680 ||
            (unit >= 0x2000 && unit <= 0x200A) ||
            unit == 0x205F ||
            unit == 0x3000);
  }

  /// The caret's rectangle for laid-out offset [offset], in local
  /// coordinates: as tall as the text beside it on its line, or as text in
  /// [typingStyle] would be there.
  ///
  /// The height is measured from a character beside the caret rather than
  /// taken from the framework's caret metrics, which at the end of the text
  /// size and place the caret by the paragraph's base style: in a line of
  /// large text the caret was small and hung below it.
  Rect caretRect(
    int offset, [
    TextAffinity affinity = TextAffinity.downstream,
    TextStyle? typingStyle,
  ]) {
    final width = _caretWidth;
    final position = TextPosition(offset: offset, affinity: affinity);
    var x = paragraph
        .getOffsetForCaret(position, Rect.fromLTWH(0, 0, width, 0))
        .dx;

    final (box, boxOffset) = _caretNeighbour(offset, affinity);
    double top;
    double bottom;
    if (box == null) {
      // No character on the line: an empty paragraph.
      top = paragraph.getOffsetForCaret(position, Rect.zero).dy;
      bottom = top + paragraph.getFullHeightForCaret(position);
    } else {
      top = box.top;
      bottom = box.bottom;
      // After a space at the end of a line the framework puts the caret
      // against the last letter, as if the space were not there. The space
      // is measured instead, so typing one moves the caret on.
      if (boxOffset == offset - 1 && _isSpaceAt(boxOffset)) x = box.right;
    }

    final style = typingStyle;
    if (style != null) {
      // Placed on the line's baseline, found from the character beside it.
      final line = box == null ? null : _styleAt(boxOffset);
      final baseline = box == null
          ? top + _StyleMetrics.of(paragraph.text.style!).lineBaseline
          : line == null
          ? bottom - _StyleMetrics.of(paragraph.text.style!).descent
          : top + _StyleMetrics.of(line).ascent;
      final typing = _StyleMetrics.of(style);
      top = baseline - typing.ascent;
      bottom = baseline + typing.descent;
    }

    return Rect.fromLTRB(
      x.clamp(0, math.max(0, size.width - width / 2)),
      top,
      x.clamp(0, math.max(0, size.width - width / 2)) + width,
      bottom > top ? bottom : top + _lineHeight,
    );
  }

  /// The box of the character the caret at [offset] takes its height from,
  /// and that character's offset: the one before it on its line, or the one
  /// after where none is before; a letter rather than an object in the
  /// text, a formula, where there is one.
  (Rect?, int) _caretNeighbour(int offset, TextAffinity affinity) {
    final length = paragraph.text
        .toPlainText(includeSemanticsLabels: false)
        .length;
    Rect? boxOf(int at) {
      if (at < 0 || at >= length) return null;
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: at, extentOffset: at + 1),
      );
      return boxes.isEmpty ? null : boxes.first.toRect();
    }

    var before = boxOf(offset - 1);
    var after = boxOf(offset);
    // At a wrap, the caret is on one line or the other.
    if (before != null && after != null && before.bottom <= after.top + 0.5) {
      if (affinity == TextAffinity.downstream) {
        before = null;
      } else {
        after = null;
      }
    }
    final candidates = <(Rect, int)>[
      if (before != null) (before, offset - 1),
      if (after != null) (after, offset),
    ];
    if (candidates.isEmpty) return (null, -1);
    for (final candidate in candidates) {
      if (!_isObjectAt(candidate.$2)) return candidate;
    }
    return candidates.first;
  }

  bool _isObjectAt(int index) => paragraph.text.codeUnitAt(index) == 0xFFFC;

  /// The style the character at laid-out [offset] is drawn in, or null for
  /// an object in the text.
  TextStyle? _styleAt(int offset) {
    TextStyle? found;
    var position = 0;
    bool visit(InlineSpan span, TextStyle? inherited) {
      final own = span.style;
      final style = own == null ? inherited : (inherited?.merge(own) ?? own);
      if (span is TextSpan) {
        final text = span.text;
        if (text != null) {
          if (offset < position + text.length) {
            found = style;
            return false;
          }
          position += text.length;
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          if (!visit(child, style)) return false;
        }
        return true;
      }
      if (offset == position) return false;
      position++;
      return true;
    }

    visit(paragraph.text, null);
    return found;
  }

  /// [BlockPaint.caretWidth] converted from screen pixels to local units.
  double get _caretWidth => _blockPaint.caretWidth * _pixel;

  double get _pixel => screenPixelIn(this);

  /// A mark where agents hid text: a thin upright line, with a small
  /// wedge atop it, as a proofreader marks something taken out.
  void _paintHidden(Canvas canvas, Offset offset) {
    final paint = Paint()
      ..color = _blockPaint.hiddenColor
      ..strokeWidth = _caretWidth * 0.8
      ..style = PaintingStyle.stroke;
    final wedge = Paint()..color = _blockPaint.hiddenColor;
    for (final at in _decoration.hiddenAt) {
      final rect = caretRect(at).shift(offset);
      final x = rect.center.dx;
      final size = rect.height * 0.22;
      canvas
        ..drawLine(Offset(x, rect.top + size), Offset(x, rect.bottom), paint)
        ..drawPath(
          Path()
            ..moveTo(x - size * 0.7, rect.top)
            ..lineTo(x + size * 0.7, rect.top)
            ..lineTo(x, rect.top + size)
            ..close(),
          wedge,
        );
    }
  }

  /// Draws a wavy line beneath each word spelled wrongly, the same size on
  /// screen at any zoom, as word processors draw it.
  void _paintMisspellings(Canvas canvas, Offset offset) {
    final pixel = _pixel;
    final amplitude = 1.2 * pixel;
    final wavelength = 4 * pixel;
    final paint = Paint()
      ..color = _blockPaint.misspellingColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = pixel;
    for (final word in _decoration.misspellings) {
      for (final box in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: word.start, extentOffset: word.end),
      )) {
        final rect = box.toRect().shift(offset);
        final y = rect.bottom - amplitude;
        final path = Path()..moveTo(rect.left, y);
        var up = true;
        for (var x = rect.left; x < rect.right; x += wavelength / 2) {
          final end = math.min(x + wavelength / 2, rect.right);
          path.quadraticBezierTo(
            (x + end) / 2,
            y + (up ? -amplitude : amplitude) * 2,
            end,
            y,
          );
          up = !up;
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  double get _lineHeight {
    final style = paragraph.text.style;
    final fontSize = style?.fontSize ?? 15;
    return fontSize * (style?.height ?? 1.3);
  }

  /// The rectangles covering laid-out range [start]..[end].
  List<Rect> rangeRects(int start, int end) => <Rect>[
    for (final box in paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: end),
      boxHeightStyle: BoxHeightStyle.max,
    ))
      box.toRect(),
  ];

  /// Where the caret is drawn, or null where none is.
  Rect? get drawnCaret {
    final caret = _decoration.caret;
    if (caret == null) return null;
    return caretRect(caret, _decoration.caretAffinity, _decoration.typingStyle);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    if (_decoration.added.isNotEmpty) {
      final paint = Paint()..color = _blockPaint.addedColor;
      for (final added in _decoration.added) {
        for (final rect in rangeRects(added.start, added.end)) {
          canvas.drawRect(rect.shift(offset), paint);
        }
      }
    }
    if (_decoration.matches.isNotEmpty) {
      final paint = Paint()..color = _blockPaint.matchColor;
      for (final match in _decoration.matches) {
        for (final rect in rangeRects(match.start, match.end)) {
          canvas.drawRect(rect.shift(offset), paint);
        }
      }
    }

    super.paint(context, offset);

    // Over the text, translucent, so it shows on highlighted text too.
    final selection = _decoration.selection;
    if (selection != null && !selection.isCollapsed) {
      final paint = Paint()..color = _blockPaint.selectionColor;
      for (final rect in rangeRects(selection.start, selection.end)) {
        canvas.drawRect(rect.shift(offset), paint);
      }
    }

    if (_decoration.misspellings.isNotEmpty) {
      _paintMisspellings(canvas, offset);
    }

    if (_decoration.hiddenAt.isNotEmpty) _paintHidden(canvas, offset);

    final composing = _decoration.composing;
    if (composing != null && composing.isValid && !composing.isCollapsed) {
      final paint = Paint()
        ..color = _blockPaint.composingColor
        ..strokeWidth = 1;
      for (final rect in rangeRects(composing.start, composing.end)) {
        final y = offset.dy + rect.bottom - 1;
        canvas.drawLine(
          Offset(offset.dx + rect.left, y),
          Offset(offset.dx + rect.right, y),
          paint,
        );
      }
    }

    final caret = drawnCaret;
    if (caret != null && _caretVisible.value) {
      canvas.drawRect(
        caret.shift(offset),
        Paint()..color = _blockPaint.caretColor,
      );
    }
  }
}

/// A screen pixel in [object]'s own units, which differ from pixels as the
/// page is zoomed: one of the display's own, however it scales the window.
///
/// What is drawn on the paper to work with rather than to keep — a caret,
/// the source of a formula — is sized in screen pixels through this, so it
/// stays the same size however far the page is zoomed.
double screenPixelIn(RenderObject object) => _pixelIn(object, ancestor: null);

/// A logical pixel in [object]'s own units: what the page measures its
/// handles and how near a press must come to them in, on a display that
/// scales the window as much as on one that does not.
double logicalPixelIn(RenderObject object) {
  final root = object.owner?.rootNode;
  return root is RenderView && root.child != null
      ? _pixelIn(object, ancestor: root.child)
      : 1;
}

double _pixelIn(RenderObject object, {required RenderObject? ancestor}) {
  if (!object.attached) return 1;
  final scale = object.getTransformTo(ancestor).getMaxScaleOnAxis();
  return scale > 0 ? 1 / scale : 1;
}

/// How far text in a style reaches above and below its baseline, as the
/// layout measures a character's box, and where the baseline is in a line
/// of it.
final class _StyleMetrics {
  const _StyleMetrics(this.ascent, this.descent, this.lineBaseline);

  static final Map<TextStyle, _StyleMetrics> _cache =
      <TextStyle, _StyleMetrics>{};

  static _StyleMetrics of(TextStyle style) {
    final cached = _cache[style];
    if (cached != null) return cached;
    final painter = TextPainter(
      text: TextSpan(text: 'x', style: style),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final box = painter
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 1),
        )
        .first;
    final baseline = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    painter.dispose();
    if (_cache.length > 64) _cache.clear();
    return _cache[style] = _StyleMetrics(
      baseline - box.top,
      box.bottom - baseline,
      baseline,
    );
  }

  final double ascent;
  final double descent;

  /// How far below the top of a line the baseline is.
  final double lineBaseline;
}
