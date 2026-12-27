/// How the rich-text model looks: block and run styles shared by the text-box
/// editor and every read-only rendering of rich text.
library;

import 'package:aantekening_canvas/aantekening_canvas.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../look/palette.dart';
import 'typefaces.dart';

/// Says to what is drawn on a page what that page is set in: for text that
/// names no typeface of its own, its title, and what is said on it.
class PaperType extends InheritedWidget {
  const PaperType({required this.typeface, required super.child, super.key});

  /// [child], on the page [canvas] shows, whatever that is set in by then.
  static Widget ofCanvas(CanvasController canvas, {required Widget child}) =>
      ListenableBuilder(
        listenable: canvas.contents,
        builder: (context, child) =>
            PaperType(typeface: canvas.document.canvas.typeface, child: child!),
        child: child,
      );

  final String typeface;

  /// What the page [context] is on is set in, or a page made now where it is
  /// on none.
  static String of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PaperType>()?.typeface ??
      PageTypefaces.current;

  @override
  bool updateShouldNotify(PaperType oldWidget) =>
      typeface != oldWidget.typeface;
}

abstract final class RichTextStyles {
  /// Page units per typographic point: the page is laid out at 96 units per
  /// inch, as screens are, and a point is 1/72 inch.
  static const double unitsPerPoint = 96 / 72;

  /// The default body size, in points, as in OneNote.
  static const double defaultPoints = 11;

  /// Body text size in page units.
  static const double bodySize = defaultPoints * unitsPerPoint;

  /// Code, and the source of formulas, on a page of before pages said what
  /// they are set in: the platform's monospace face, and those most systems
  /// have in case it has none.
  static const TextStyle monospace = TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: <String>[
      'DejaVu Sans Mono',
      'Noto Sans Mono',
      'Liberation Mono',
      'Courier New',
    ],
  );

  /// Code, and the source of formulas, on a page set in Source Sans 3: the
  /// face drawn to go with it, which the app carries.
  static const TextStyle sourceCode = TextStyle(
    fontFamily: Typefaces.sourceCode,
    fontFamilyFallback: <String>[],
  );

  /// What code is set in within text set as [text] is.
  static TextStyle codeWithin(TextStyle text) => switch (text.fontFamily) {
    PageTypefaces.current || Typefaces.sourceCode => sourceCode,
    _ => monospace,
  };

  /// The default text colour. The paper is white in light and dark mode alike,
  /// so text is black rather than following the interface's theme.
  static const Color ink = PaperPalette.black;

  /// How round a text box's corners are, as its frame is drawn.
  static const double boxCorner = 6;

  /// What the pointer is over on the paper, shaded lightly: the same in
  /// light and dark mode, as the paper is.
  static const Color paperHover = PaperPalette.shade;

  /// Text that says something about the page rather than being on it: the
  /// date and time beneath the title, and the title's hint.
  static const Color inkMuted = PaperPalette.grey;

  /// The line beneath a page's title.
  static const Color titleRule = PaperPalette.rule;

  /// Behind a block of code.
  static const Color codeFill = PaperPalette.shade;

  /// How round the corners behind a block of code are.
  static const BorderRadius codeCorners = BorderRadius.all(Radius.circular(6));

  /// The lines round a table's cells.
  static const Color tableRule = PaperPalette.rule;

  /// The font sizes offered, in points.
  static const List<double> pointSizes = <double>[
    8,
    9,
    10,
    11,
    12,
    14,
    16,
    18,
    20,
    24,
    28,
    32,
    36,
    48,
    72,
  ];

  /// Indentation per nesting level, in page units.
  static const double indentStep = 22;

  /// Width reserved for a bullet, number or checkbox.
  static const double markerWidth = 22;

  /// The type of the page [context] is on: the typeface that page is set in
  /// ([PaperType]), which the app carries, so a page reads, breaks its lines
  /// and prints the same on every computer — never the interface's, nor
  /// whatever the computer has.
  ///
  /// The signs that typeface lacks are drawn in Libertinus Sans, which has
  /// many, before the computer is asked for them.
  static TextStyle paperType(BuildContext context) {
    final typeface = PaperType.of(context);
    return _paper.copyWith(
      fontFamily: typeface,
      fontFamilyFallback: const <String>[PageTypefaces.unsaid],
      // The pages made before keep the room between letters they were made
      // with, and so their lines.
      letterSpacing: typeface == PageTypefaces.unsaid ? null : 0,
    );
  }

  static final TextStyle _paper = () {
    final typography = Typography.material2021(platform: defaultTargetPlatform);
    return typography.englishLike.bodyMedium!.merge(
      typography.black.bodyMedium,
    );
  }();

  /// The style every text box starts from.
  static TextStyle base(BuildContext context) =>
      paperType(context).copyWith(fontSize: bodySize, height: 1.4, color: ink);

  /// The size, in points, of text in [block] that has no size of its own:
  /// the body size, or a heading's.
  static double defaultPointsFor(TextBlock block) {
    final size = blockStyle(
      block.isEmbed ? TextBlockKind.paragraph : block.kind,
      const TextStyle(fontSize: bodySize),
    ).fontSize!;
    return (size / unitsPerPoint * 10).roundToDouble() / 10;
  }

  /// The style of a whole block, before its runs' own formatting.
  static TextStyle blockStyle(TextBlockKind kind, TextStyle base) {
    final size = base.fontSize ?? bodySize;
    return switch (kind) {
      TextBlockKind.heading1 => base.copyWith(
        fontSize: size * 1.7,
        fontWeight: FontWeight.w600,
        height: 1.25,
      ),
      TextBlockKind.heading2 => base.copyWith(
        fontSize: size * 1.4,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
      TextBlockKind.heading3 => base.copyWith(
        fontSize: size * 1.15,
        fontWeight: FontWeight.w600,
      ),
      TextBlockKind.code =>
        base.merge(codeWithin(base)).copyWith(fontSize: size * 0.92),
      TextBlockKind.quote => base.copyWith(fontStyle: FontStyle.italic),
      _ => base,
    };
  }

  /// The style of [block], before its runs' own formatting: its kind's,
  /// its lines as high as its spacing says if it has any.
  static TextStyle blockStyleOf(TextBlock block, TextStyle base) {
    final style = blockStyle(
      block.isEmbed ? TextBlockKind.paragraph : block.kind,
      base,
    );
    final spacing = block.spacing;
    return spacing == null ? style : spacedStyle(style, spacing);
  }

  /// How what is in [NoteColors.inverse] is drawn: white, laid on what lies
  /// beneath it so that it shows that inverted. One paint for all of it, so
  /// styles holding it are equal.
  static final Paint inverse = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..blendMode = BlendMode.difference;

  /// The style a run's marks add on top of its block's style, [on], or null
  /// for an unformatted run. Linked text with no colour of its own is drawn in
  /// [link] — the interface's mark on paper, `Tones.paperEmphasis`.
  static TextStyle? runStyle(
    TextMarks marks, {
    required TextStyle on,
    Color link = ink,
  }) {
    if (marks.isEmpty) return null;
    final inverted = marks.color == NoteColors.inverse;
    final style = TextStyle(
      fontWeight: marks.bold ? FontWeight.w700 : null,
      fontStyle: marks.italic ? FontStyle.italic : null,
      decoration: TextDecoration.combine(<TextDecoration>[
        if (marks.underline || marks.link != null) TextDecoration.underline,
        if (marks.strikethrough) TextDecoration.lineThrough,
      ]),
      color: inverted
          ? null
          : marks.color != null
          ? Color(marks.color!)
          : marks.link != null
          ? link
          : null,
      foreground: inverted ? inverse : null,
      backgroundColor: marks.highlight != null ? Color(marks.highlight!) : null,
      fontSize: marks.size != null ? marks.size! * unitsPerPoint : null,
      fontFamily: marks.font,
      fontFamilyFallback: marks.font == null ? null : typefacesFor(marks.font!),
      fontFeatures: switch (marks.script) {
        TextScript.superscript => const <FontFeature>[
          FontFeature.superscripts(),
        ],
        TextScript.subscript => const <FontFeature>[FontFeature.subscripts()],
        null => null,
      },
    );
    return marks.code ? style.merge(codeWithin(on)) : style;
  }

  /// The typefaces text set in [font] is drawn in where [font] is not
  /// installed: those drawn to the same measure — Carlito for Calibri,
  /// [consolasMeasure] for Consolas, Liberation for Arial, Times and
  /// Courier — so a page brought from
  /// elsewhere keeps its lines where they were, then ones of its kind.
  static List<String> typefacesFor(String font) =>
      _substitutes[font.toLowerCase()] ?? const <String>[];

  /// Inconsolata set to Consolas's measure, which the app carries: text set
  /// in Consolas is drawn in it where Consolas is not installed. No other
  /// face will do — in the one a system offers, Noto Sans Mono say, lines
  /// broke elsewhere, stood a sixth taller, and sank.
  static const String consolasMeasure = 'Inconsolata Aantekening';

  static const Map<String, List<String>> _substitutes = <String, List<String>>{
    'calibri': <String>['Carlito'],
    'calibri light': <String>['Carlito'],
    'cambria': <String>['Caladea', 'Liberation Serif'],
    'cambria math': <String>['Caladea', 'Liberation Serif'],
    'arial': <String>['Liberation Sans', 'Arimo', 'Helvetica'],
    'helvetica': <String>['Liberation Sans', 'Arimo', 'Arial'],
    'times new roman': <String>['Liberation Serif', 'Tinos', 'Times'],
    'courier new': <String>['Liberation Mono', 'Cousine', 'monospace'],
    'consolas': <String>[consolasMeasure],
    'segoe ui': <String>['Selawik', 'Open Sans', 'Noto Sans'],
    'verdana': <String>['DejaVu Sans', 'Noto Sans'],
    'georgia': <String>['Gelasio', 'Liberation Serif'],
    'comic sans ms': <String>['Comic Neue'],
    'sans': <String>['Noto Sans', 'DejaVu Sans'],
    'serif': <String>['Noto Serif', 'DejaVu Serif'],
  };

  /// [style] with no line height of its own: lines as high as its typeface
  /// sets them, as the program a page came from set them.
  static TextStyle withNaturalHeight(TextStyle style) => TextStyle(
    color: style.color,
    fontSize: style.fontSize,
    fontWeight: style.fontWeight,
    fontStyle: style.fontStyle,
    letterSpacing: style.letterSpacing,
    wordSpacing: style.wordSpacing,
    textBaseline: style.textBaseline,
    locale: style.locale,
    fontFamily: style.fontFamily,
    fontFamilyFallback: style.fontFamilyFallback,
    decoration: style.decoration,
  );

  /// How the lines of [block] sit across its box.
  static TextAlign alignOf(TextBlock block) => switch (block.align) {
    BlockAlign.start => TextAlign.start,
    BlockAlign.center => TextAlign.center,
    BlockAlign.end => TextAlign.end,
  };

  /// [style] for a block laid out with [spacing]: its lines as high as the
  /// spacing says, or as its typeface sets them.
  ///
  /// Lines set closer than the type is tall are set as the typeface sets
  /// them, as OneNote shows them: a paragraph it keeps with lines exactly
  /// three points apart shows its fourteen-point text a line at a time, not
  /// written over itself.
  static TextStyle spacedStyle(TextStyle style, BlockSpacing spacing) {
    final natural = withNaturalHeight(style);
    final line = spacing.line;
    final size = style.fontSize ?? bodySize;
    if (line == null || line * unitsPerPoint < size) return natural;
    return natural.copyWith(height: line * unitsPerPoint / size);
  }

  /// The source of the formula being edited: code-like, in [accent] — that
  /// its box is marked with — at the formula's own size, the size of the
  /// text it is written in.
  static TextStyle formulaSource(
    TextStyle blockStyle,
    TextMarks marks, {
    required Color accent,
  }) {
    final size =
        (marks.size != null ? marks.size! * unitsPerPoint : null) ??
        blockStyle.fontSize ??
        bodySize;
    return codeWithin(blockStyle).copyWith(
      fontSize: size,
      fontWeight: FontWeight.w400,
      fontStyle: FontStyle.normal,
      color: accent,
    );
  }

  /// How wide a new formula's place in the text is while it is typed.
  static const double emptyFormulaWidth = 18;

  /// How opaque a text highlight is: enough to mark the words, not so much
  /// that dark colours hide them.
  static const int highlightAlpha = 0x66;

  /// The highlight colour for a palette colour.
  static int highlightFor(int color) =>
      (color & 0x00FFFFFF) | (highlightAlpha << 24);

  /// The default highlight: yellow.
  static const int highlightYellow = 0x66FFD60A;

  /// [argb], a translucent colour, as it looks on the white paper, as 24-bit
  /// RGB: how a highlight inside a formula is kept, since LaTeX's colours
  /// are opaque.
  static int onPaper(int argb) {
    final alpha = (argb >>> 24) / 255;
    int channel(int shift) =>
        (255 - (255 - ((argb >> shift) & 0xFF)) * alpha).round();
    return channel(16) << 16 | channel(8) << 8 | channel(0);
  }
}
