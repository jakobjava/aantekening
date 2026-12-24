/// The colours, the type and the sizes of the interface, in one place: those
/// of grondwet, the design all of the person's apps follow (ADR 66), under
/// the names it gives them.
library;

import 'package:flutter/painting.dart';

/// The colours the frame is drawn in, and nothing else, each with one job
/// (grondwet 2.1).
abstract final class Chalk {
  /// What the frame is drawn on: the bar, menus, the picker, the chat.
  static const Color board = Color(0xFF262827);

  /// The row picked or under the pointer, a field, a button.
  static const Color raised = Color(0xFF333533);

  /// Hairline rules: under a heading, along the top of the bar, between
  /// parts; the empty part of a slider.
  static const Color rule = Color(0xFF535551);

  /// What is off or cannot be used now, the frame of what floats, dot
  /// leaders, the tabs that are not open: what nobody has to read.
  static const Color dim = Color(0xFF8A8A84);

  /// Quieter text: what is said about something.
  static const Color chalk = Color(0xFFC8C6BE);

  /// Text.
  static const Color bright = Color(0xFFE6E4DC);

  /// Text over a picture.
  static const Color white = Color(0xFFFFFFFF);

  /// Errors; removed by an agent; stop.
  static const Color red = Color(0xFFD47F6E);

  /// To look at; what a search found; select mode, keys pending.
  static const Color yellow = Color(0xFFD4B86A);

  /// Added by an agent; insert mode.
  static const Color green = Color(0xFF8FAE7E);

  /// Places: notebooks, sections, the library.
  static const Color blue = Color(0xFF7F9FB8);

  /// Links, tags.
  static const Color teal = Color(0xFF7FA8A2);

  /// Literal values: numbers, results; draw mode.
  static const Color pink = Color(0xFFB08AA8);
}

/// The colours on the white paper of a page (grondwet 2.5): black for the
/// person's own text, the rest for what the app draws there. The colours of
/// ink, highlighters and plots stay the person's.
abstract final class PaperChalk {
  /// The paper, white in the dark as well.
  static const Color paper = Color(0xFFFFFFFF);

  /// The person's own text.
  static const Color black = Color(0xFF000000);

  /// What the app writes, the caret, the ring round what is picked.
  static const Color ink = Color(0xFF262827);

  /// What is said about the page: its date, its title's line.
  static const Color grey = Color(0xFF6F6F69);

  /// Removed by an agent, as with a red pen; wrong.
  static const Color red = Color(0xFFB4513F);

  /// To look at; select mode.
  static const Color yellow = Color(0xFF8A6D1F);

  /// Added by an agent; insert mode.
  static const Color green = Color(0xFF4F7A3F);

  /// Places.
  static const Color blue = Color(0xFF3F6685);

  /// Links.
  static const Color teal = Color(0xFF3F6F69);

  /// Literal values; draw mode.
  static const Color pink = Color(0xFF7E5574);

  /// Behind what a search found: yellow as a highlighter, let through.
  static const Color match = Color(0x73D4B86A);

  /// Behind text selected: blue, let through.
  static const Color selection = Color(0x383F6685);

  /// Hairlines on the paper, and behind what the pointer is on or code
  /// stands in: ink, let through.
  static const Color rule = Color(0x40262827);
  static const Color shade = Color(0x0D262827);
}

/// The type of the frame: Libertinus Serif at grondwet's sizes (3.2), so a
/// heading in the app and one on the desktop are the same heading.
abstract final class Lettering {
  /// Every word of the frame.
  static const String serif = 'Libertinus Serif';

  /// What is typed as code: a formula's LaTeX, TikZ.
  static const String mono = 'Libertinus Mono';

  /// The paper's: text that names no typeface of its own.
  static const String sans = 'Libertinus Sans';

  /// Running text, on a row of 27.
  static const double body = 18;
  static const double bodyHeight = 27 / body;

  /// Secondary text — what is said about a row, a label in the bar — on a
  /// row of 21.
  static const double small = 15;
  static const double smallHeight = 21 / small;

  /// The line typed into, a page's title.
  static const double line = 24;
  static const double lineHeight = 40 / line;

  /// One number that is the answer.
  static const double result = 30;

  /// The one big word of a page.
  static const double day = 34;

  /// Code inside the interface, in [mono].
  static const double code = 13.5;

  /// Figures as in a book, in running text.
  static const List<FontFeature> oldStyle = <FontFeature>[
    FontFeature.oldstyleFigures(),
  ];

  /// Figures of one height and one width, where numbers are read and
  /// compared: a time, a count, a percentage, the zoom.
  static const List<FontFeature> lining = <FontFeature>[
    FontFeature.liningFigures(),
    FontFeature.tabularFigures(),
  ];

  /// All in small capitals, the capitals too: a heading, a kind in a list.
  static const List<FontFeature> smallCaps = <FontFeature>[
    FontFeature.enable('smcp'),
    FontFeature.enable('c2sc'),
  ];

  /// How far apart small capitals are set, in ems.
  static const double tracking = 0.1;

  /// Numbers set to be compared: [style] with [lining] figures.
  static TextStyle figures(TextStyle style) =>
      style.copyWith(fontFeatures: lining);

  /// A heading: all in small capitals, letterspaced, in the full colour of
  /// the text.
  static const TextStyle heading = TextStyle(
    fontFamily: serif,
    fontSize: body,
    height: 24 / body,
    letterSpacing: body * tracking,
    fontFeatures: smallCaps,
    fontWeight: FontWeight.w400,
    color: Chalk.bright,
  );

  /// A kind, set beside what is of it: *page*, *file*, *chat*. In small
  /// capitals too, at the smaller size and without the letterspacing.
  static TextStyle label({Color color = Chalk.chalk}) => TextStyle(
    fontFamily: serif,
    fontSize: small,
    height: smallHeight,
    fontFeatures: smallCaps,
    fontWeight: FontWeight.w400,
    color: color,
  );

  /// What is said about something rather than the thing itself: a count
  /// beside a heading, an empty list, *3 h ago*.
  static const TextStyle aside = TextStyle(
    fontFamily: serif,
    fontSize: small,
    height: smallHeight,
    fontStyle: FontStyle.italic,
    fontFeatures: oldStyle,
    color: Chalk.chalk,
  );
}

/// The sizes of the frame (grondwet 4 and 6): those for a pointer and a
/// keyboard, and those for a finger.
abstract final class Sizes {
  /// A row of a list, and of one that opens over the page.
  static const double row = 27;
  static const double panelRow = 31;

  /// A button, a field in a form.
  static const double button = 31;

  /// The least anything to click is high.
  static const double click = 27;

  /// The same three for a finger: nothing to touch is smaller.
  static const double touch = 48;

  /// A row with a second line, for a finger.
  static const double touchTwoLines = 64;

  /// An icon in a row, and how far from it the name begins; one beside two
  /// lines of text; and both in a row for a finger (grondwet 6.2, 7).
  static const double icon = 22;
  static const double iconRoom = 34;
  static const double iconBeside = 42;
  static const double touchIcon = 24;
  static const double touchIconRoom = 40;

  /// A panel: how wide, and wide enough for sentences; within it, and to
  /// what it belongs to.
  static const double panel = 340;
  static const double panelWide = 420;
  static const double panelPadding = 16;
  static const double panelAway = 8;

  /// How far the band behind what is picked sticks out: in a page, and in a
  /// panel.
  static const double band = 10;
  static const double panelBand = 8;

  /// Between groups of a list, and between the parts of a page.
  static const double groupGap = 12;
  static const double partGap = 34;

  /// The bar along the foot, its rule included; between two things in it,
  /// and between a sign and its number.
  static const double bar = 34;
  static const double barGap = 22;
  static const double barNear = 7;
}
