/// The colours, the type, the sizes and the movement of the interface, in one
/// place: those of grondwet, the design all of the person's apps follow
/// (ADR 68), under the names it gives them.
library;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// The colours the frame is drawn in, and nothing else, each with one job
/// (grondwet 2.1): greys that lean to no colour, each a clear step from the
/// next, and colours at their full strength (ADR 71).
abstract final class Palette {
  /// What is read or worked in lies on this.
  static const Color base = Color(0xFF303033);

  /// What lies round it: the pane beside a page, the bar.
  static const Color side = Color(0xFF2A2A2C);

  /// What floats: panels, menus, labels.
  static const Color float = Color(0xFF38383C);

  /// A field, a button, what the pointer is over.
  static const Color raised = Color(0xFF45454A);

  /// The row picked, the open tab, what is pressed.
  static const Color picked = Color(0xFF56565C);

  /// Hairlines; the empty part of a slider.
  static const Color line = Color(0xFF4B4B51);

  /// The edge of what floats.
  static const Color edge = Color(0xFF6B6B73);

  /// What is off or cannot be used now: what nobody has to read.
  static const Color dim = Color(0xFF96969E);

  /// What is said about something: a date, a count.
  static const Color quiet = Color(0xFFC0C0C6);

  /// Text.
  static const Color text = Color(0xFFF4F4F5);

  /// Text over a picture.
  static const Color white = Color(0xFFFFFFFF);

  /// Errors; removed by an agent; stop.
  static const Color red = Color(0xFFF0623F);

  /// To look at; what a search found; select mode.
  static const Color yellow = Color(0xFFF2B632);

  /// Added by an agent; normal mode.
  static const Color green = Color(0xFF4CC76A);

  /// Insert mode, and where one is while that is in no notebook.
  static const Color blue = Color(0xFF5E94FF);

  /// Names of functions.
  static const Color purple = Color(0xFF9B6BF2);

  /// Results; draw mode.
  static const Color pink = Color(0xFFEE5FA0);

  /// Two of them where they are words, or a key's letter, and small: lighter,
  /// to be read on what floats. Links, tags and places; and what went wrong.
  static const Color blueWords = Color(0xFFA3C3FF);
  static const Color redWords = Color(0xFFFF9C82);

  /// What tells the person's own things apart: a notebook each.
  static const List<Color> things = <Color>[
    Color(0xFF5E94FF),
    Color(0xFFF0623F),
    Color(0xFF4CC76A),
    Color(0xFF9B6BF2),
    Color(0xFFF2B632),
    Color(0xFFEE5FA0),
  ];
}

/// The colours on the white paper of a page (grondwet 2.5): black for the
/// person's own text, the rest for what the app draws there. The colours of
/// ink, highlighters and plots stay the person's.
abstract final class PaperPalette {
  /// The paper, white in the dark as well.
  static const Color paper = Color(0xFFFFFFFF);

  /// The person's own text.
  static const Color black = Color(0xFF000000);

  /// What the app writes, the caret, the ring round what is picked.
  static const Color ink = Color(0xFF1B1B19);

  /// What is said about the page: its date.
  static const Color grey = Color(0xFF66645D);

  /// Removed by an agent, as with a red pen; wrong.
  static const Color red = Color(0xFFC2452A);

  /// To look at; select mode.
  static const Color yellow = Color(0xFF8A6A12);

  /// Added by an agent; normal mode.
  static const Color green = Color(0xFF3B7A45);

  /// Links and places; insert mode.
  static const Color blue = Color(0xFF2F62CF);

  /// Results; draw mode.
  static const Color purple = Color(0xFF7A4FC0);
  static const Color pink = Color(0xFFB03A78);

  /// Behind what a search found: yellow as a highlighter, let through.
  static const Color match = Color(0xCCFFD84D);

  /// Behind text selected: blue, let through.
  static const Color selection = Color(0x332F62CF);

  /// Hairlines on the paper, and behind what the pointer is on or code
  /// stands in: ink, let through.
  static const Color rule = Color(0x401B1B19);
  static const Color shade = Color(0x0D1B1B19);
}

/// The type: Source Sans 3 for every word, Source Code Pro for code. Pages say
/// for themselves what they are set in (ADR 69).
abstract final class Lettering {
  /// Every word of the interface.
  static const String sans = 'Source Sans 3';

  /// What is typed as code: a formula's LaTeX, TikZ.
  static const String mono = 'Source Code Pro';

  /// Rows, buttons, sentences.
  static const double body = 14;
  static const double bodyHeight = 21 / body;

  /// What is said about a row, a date, a count.
  static const double small = 12;
  static const double smallHeight = 18 / small;

  /// The same two on a phone.
  static const double touchBody = 16;
  static const double touchSmall = 14;

  /// The line typed into.
  static const double line = 16;
  static const double lineHeight = 24 / line;

  /// The name of what is open, and a number that is the answer.
  static const double name = 24;
  static const double nameHeight = 32 / name;

  /// Code, in [mono].
  static const double code = 13;

  /// Figures of one height and one width: the interface's.
  static const List<FontFeature> lining = <FontFeature>[
    FontFeature.liningFigures(),
    FontFeature.tabularFigures(),
  ];

  /// How the room of a line is shared out: as much above the letters as
  /// below, so that capitals stand in the middle of a row or a button to a
  /// tenth of a pixel. By itself Flutter puts most of it above, and every
  /// word a pixel too low.
  static const TextLeadingDistribution even = TextLeadingDistribution.even;

  /// Numbers set to be compared: [style] with [lining] figures.
  static TextStyle figures(TextStyle style) =>
      style.copyWith(fontFeatures: lining);

  /// The name of what is open: a notebook, a chat, a page of the settings.
  static const TextStyle title = TextStyle(
    fontFamily: sans,
    fontSize: name,
    height: nameHeight,
    leadingDistribution: even,
    fontWeight: FontWeight.w600,
    fontFeatures: lining,
    color: Palette.text,
  );

  /// A heading over a part of it.
  static const TextStyle heading = TextStyle(
    fontFamily: sans,
    fontSize: body,
    height: bodyHeight,
    leadingDistribution: even,
    fontWeight: FontWeight.w700,
    fontFeatures: lining,
    color: Palette.text,
  );

  /// A kind, set beside what is of it: *page*, *file*, *chat*.
  static TextStyle label({Color color = Palette.quiet}) => TextStyle(
    fontFamily: sans,
    fontSize: small,
    height: smallHeight,
    leadingDistribution: even,
    fontWeight: FontWeight.w400,
    fontFeatures: lining,
    color: color,
  );

  /// What is said about something rather than the thing itself: a count
  /// beside a heading, an empty list, *3 h ago*.
  static const TextStyle aside = TextStyle(
    fontFamily: sans,
    fontSize: small,
    height: smallHeight,
    leadingDistribution: even,
    fontFeatures: lining,
    color: Palette.quiet,
  );
}

/// The sizes of the frame (grondwet 4 and 6): those for a pointer and a
/// keyboard, and those for a finger.
abstract final class Sizes {
  /// A row of a list, and of one that opens over the page.
  static const double row = 27;
  static const double panelRow = 32;

  /// A row something is set in, a button at its right.
  static const double settingRow = 38;

  /// A button, a field in a form.
  static const double button = 30;

  /// The head of a panel or a pane: its name, over a hairline.
  static const double head = 40;

  /// The least anything to click is high.
  static const double click = 27;

  /// The least anything to touch is, but for a row as wide as the screen;
  /// and one with a second line.
  static const double touch = 48;
  static const double touchRow = 44;
  static const double touchTwoLines = 60;

  /// An icon in a row, and how far from where it begins the name does; and
  /// both in a row for a finger (grondwet 6.2, 7, A3).
  static const double icon = 16;
  static const double iconRoom = 24;
  static const double touchIcon = 18;
  static const double touchIconRoom = 28;

  /// How far what lies in something is set in.
  static const double indent = 16;
  static const double touchIndent = 20;

  /// A panel: how wide, wide enough for sentences, and to search in; round
  /// what it says, round rows in it, and to what it belongs to.
  static const double panel = 340;
  static const double panelWide = 420;
  static const double panelSearch = 540;
  static const double panelPadding = 16;
  static const double panelRows = 6;
  static const double panelAway = 8;

  /// How far the band behind a row reaches past what is in it.
  static const double band = 8;

  /// Between groups of a list, and between the parts of a page.
  static const double groupGap = 10;
  static const double partGap = 26;

  /// Round a sheet of paper in the window.
  static const double sheetGap = 6;

  /// The bar along the top; between two things in it, and between a sign
  /// and its number.
  static const double bar = 34;
  static const double barGap = 16;
  static const double barNear = 7;
}

/// The corners (grondwet 4): soft, and never round.
abstract final class Corners {
  /// A row, a button, a field.
  static const BorderRadius row = BorderRadius.all(Radius.circular(7));

  /// A pane of the layer; what stands on a page.
  static const BorderRadius sheet = BorderRadius.all(Radius.circular(8));

  /// A page in the window: one of several beside each other; and one alone,
  /// which goes on past the window's other sides, on the side it comes [from]
  /// the bar on, going [inward].
  static const Radius _page = Radius.circular(12);
  static const BorderRadius page = BorderRadius.all(_page);
  static BorderRadius pageBy(AxisDirection inward) => switch (inward) {
    AxisDirection.down => const BorderRadius.vertical(top: _page),
    AxisDirection.up => const BorderRadius.vertical(bottom: _page),
    AxisDirection.right => const BorderRadius.horizontal(left: _page),
    AxisDirection.left => const BorderRadius.horizontal(right: _page),
  };

  /// What floats; and what comes up from the foot of a phone.
  static const BorderRadius float = BorderRadius.all(Radius.circular(10));
  static const BorderRadius foot = BorderRadius.vertical(
    top: Radius.circular(10),
  );

  /// A tab, a key, a small button.
  static const BorderRadius tab = BorderRadius.all(Radius.circular(6));

  /// A mark of 10, a tick box, a knob.
  static const BorderRadius mark = BorderRadius.all(Radius.circular(3));
}

/// What a thing casts on what lies under it, the light coming from above: the
/// higher it lies, the wider and deeper. Each has a close part, which draws its
/// edge, and a wide one. Whatever else is drawn lies flat (ADR 75).
abstract final class Shadows {
  /// A card on the ground of its window: a pane of the layer.
  static const List<BoxShadow> card = <BoxShadow>[
    BoxShadow(color: Color(0x33000000), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(color: Color(0x33000000), offset: Offset(0, 2), blurRadius: 8),
  ];

  /// A window on the grey round it: a page, and what stands beside one. It is
  /// cast to every side, as the bar may be at any.
  static const List<BoxShadow> window = <BoxShadow>[
    BoxShadow(color: Color(0x33000000), spreadRadius: 1),
    BoxShadow(color: Color(0x66000000), blurRadius: 12),
    BoxShadow(color: Color(0x44000000), blurRadius: 30),
  ];

  /// The same as it lies over the layer.
  static const List<BoxShadow> windowLifted = <BoxShadow>[
    BoxShadow(color: Color(0x44000000), spreadRadius: 1),
    BoxShadow(color: Color(0x99000000), blurRadius: 18),
    BoxShadow(color: Color(0x99000000), blurRadius: 52),
  ];

  /// What floats over a window: a dialog, a drop-down, a label.
  static const List<BoxShadow> float = <BoxShadow>[
    BoxShadow(color: Color(0x44000000), offset: Offset(0, 3), blurRadius: 10),
    BoxShadow(color: Color(0x73000000), offset: Offset(0, 18), blurRadius: 42),
  ];

  /// Draws [shadows] of [shape] on [canvas].
  static void paint(Canvas canvas, RRect shape, List<BoxShadow> shadows) {
    for (final shadow in shadows) {
      canvas.drawRRect(
        shape.shift(shadow.offset).inflate(shadow.spreadRadius),
        shadow.toPaint(),
      );
    }
  }
}

/// How things move (grondwet 9.3): only as an answer, fast at first and then
/// settling, and over before one looks for it.
abstract final class Motion {
  static const Curve ease = Cubic(0.2, 0.8, 0.2, 1);

  /// The band of the row picked, going to the next.
  static const Duration glide = Duration(milliseconds: 180);

  /// What lies in a row, opening and shutting.
  static const Duration fold = Duration(milliseconds: 220);

  /// What was pressed, once let go.
  static const Duration release = Duration(milliseconds: 300);

  /// A view that takes the place of another: the old one goes, the new one
  /// comes; a panel comes as the latter does.
  static const Duration leave = Duration(milliseconds: 90);
  static const Duration arrive = Duration(milliseconds: 200);

  /// A panel that goes.
  static const Duration go = Duration(milliseconds: 120);

  /// What a search found, finding its place while one types.
  static const Duration sort = Duration(milliseconds: 140);

  /// A page of a phone sliding in, and back.
  static const Duration slide = Duration(milliseconds: 300);
}
