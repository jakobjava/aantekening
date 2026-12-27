/// The colours, the type, the sizes and the movement of the interface, in one
/// place: those of grondwet, the design all of the person's apps follow
/// (ADR 68), under the names it gives them.
library;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// The colours the frame is drawn in, and nothing else, each with one job
/// (grondwet 2.1).
abstract final class Palette {
  /// What is read or worked in lies on this.
  static const Color base = Color(0xFF1F1F1D);

  /// What lies round it: the pane beside a page, the bar.
  static const Color side = Color(0xFF191917);

  /// What floats: panels, menus, labels.
  static const Color float = Color(0xFF282825);

  /// A field, a button, what the pointer is over.
  static const Color raised = Color(0xFF2D2D2A);

  /// The row picked, the open tab, what is pressed.
  static const Color picked = Color(0xFF383833);

  /// Hairlines; the empty part of a slider.
  static const Color line = Color(0xFF35352F);

  /// The edge of what floats.
  static const Color edge = Color(0xFF44443D);

  /// What is off or cannot be used now: what nobody has to read.
  static const Color dim = Color(0xFF8D8B82);

  /// What is said about something: a date, a count.
  static const Color quiet = Color(0xFFA8A69D);

  /// Text.
  static const Color text = Color(0xFFEDECE7);

  /// Text over a picture.
  static const Color white = Color(0xFFFFFFFF);

  /// Errors; removed by an agent; stop.
  static const Color red = Color(0xFFEF9A83);

  /// To look at; what a search found; select mode.
  static const Color yellow = Color(0xFFE6C677);

  /// Added by an agent; normal mode.
  static const Color green = Color(0xFF9CCF9F);

  /// Links, tags and places; what has the focus; insert mode.
  static const Color blue = Color(0xFF9DB8F8);

  /// Names of functions.
  static const Color purple = Color(0xFFC9B0F0);

  /// Results; draw mode.
  static const Color pink = Color(0xFFEBA6C6);

  /// What tells the person's own things apart: a notebook each.
  static const List<Color> things = <Color>[
    Color(0xFF6F9BF5),
    Color(0xFFEF8F6B),
    Color(0xFF58C29A),
    Color(0xFFB592EE),
    Color(0xFFE0B84F),
    Color(0xFFE78FB8),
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
  static const Color match = Color(0x73E6C677);

  /// Behind text selected: blue, let through.
  static const Color selection = Color(0x332F62CF);

  /// Hairlines on the paper, and behind what the pointer is on or code
  /// stands in: ink, let through.
  static const Color rule = Color(0x401B1B19);
  static const Color shade = Color(0x0D1B1B19);
}

/// The type (grondwet 3): Libertinus Sans for the interface, the Serif for
/// titles and what is read, the Mono for code.
abstract final class Lettering {
  /// The interface; and the paper's text that names no typeface of its own.
  static const String sans = 'Libertinus Sans';

  /// Titles, and what is read as text.
  static const String serif = 'Libertinus Serif';

  /// What is typed as code: a formula's LaTeX, TikZ.
  static const String mono = 'Libertinus Mono';

  /// Rows, buttons, sentences.
  static const double body = 15;
  static const double bodyHeight = 21 / body;

  /// What is said about a row, a date, a count.
  static const double small = 13;
  static const double smallHeight = 18 / small;

  /// The same two on a phone.
  static const double touchBody = 17;
  static const double touchSmall = 15;

  /// The line typed into.
  static const double line = 17;
  static const double lineHeight = 24 / line;

  /// The name of what is open, and a number that is the answer.
  static const double name = 27;
  static const double nameHeight = 32 / name;

  /// What is read as text.
  static const double read = 17;
  static const double readHeight = 24 / read;

  /// Code, in [mono].
  static const double code = 14;

  /// Figures as in a book, in what is read.
  static const List<FontFeature> oldStyle = <FontFeature>[
    FontFeature.oldstyleFigures(),
  ];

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
    fontFamily: serif,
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

  /// A sheet of paper.
  static const BorderRadius sheet = BorderRadius.all(Radius.circular(8));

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

/// Under what floats, and under nothing else (grondwet 5).
const List<BoxShadow> floatShadow = <BoxShadow>[
  BoxShadow(
    color: Color(0x73000000),
    offset: Offset(0, 18),
    // What CSS calls 50 wide.
    blurRadius: 42,
  ),
];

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
