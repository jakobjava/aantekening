/// The chalk look (ADR 61): the colours of the sway config, each with one
/// job, and Libertinus set as basis sets it — the app and the desktop one
/// board.
library;

import 'package:flutter/painting.dart';

/// The colours the frame is drawn in, and nothing else: the sway config's,
/// with the jobs basis gives them (`basis-core/src/theme.rs`).
abstract final class Chalk {
  /// What the frame is drawn on: the bar, menus, the picker, the chat.
  static const Color board = Color(0xFF1D1F1E);

  /// Chalk let through at 8 % over the board: the cursor's row, the line
  /// typed into, a message of the person's.
  static const Color raised = Color(0xFF2A2D2B);

  /// Hairline rules: under a heading, along the top of the bar, between
  /// parts, round what floats.
  static const Color rule = Color(0xFF4A4C48);

  /// Headings, dates, counts, other tabs, what is said about something.
  static const Color dim = Color(0xFF8A8A84);

  /// Text; normal mode.
  static const Color chalk = Color(0xFFC8C6BE);

  /// What has the focus, is picked, is today; titles.
  static const Color bright = Color(0xFFE6E4DC);

  /// Errors; removed by an agent; stop.
  static const Color red = Color(0xFFC9705F);

  /// Select mode; keys pending; to look at; an agent at work.
  static const Color yellow = Color(0xFFD4B86A);

  /// Insert mode; added by an agent.
  static const Color green = Color(0xFF8FAE7E);

  /// Places: notebooks, the menu's layers, the library.
  static const Color blue = Color(0xFF7F9FB8);

  /// Links, tags.
  static const Color teal = Color(0xFF7FA8A2);

  /// Draw mode.
  static const Color pink = Color(0xFFB08AA8);
}

/// The same colours made dark enough to read on the white paper of a page.
/// The colours of ink, highlighters and plots stay the person's.
abstract final class PaperChalk {
  /// The paper, white in the dark as well.
  static const Color paper = Color(0xFFFFFFFF);

  /// Ink: the board's colour. What is picked is ringed in it.
  static const Color ink = Color(0xFF1D1F1E);

  /// What is said about the page: its date, its title's line.
  static const Color said = Color(0xFF6F6F69);

  /// Blue, darkened to read: a link.
  static const Color blue = Color(0xFF3F6685);

  /// Added by an agent.
  static const Color added = Color(0xFF4F7A3F);

  /// Removed by an agent, as a red pen.
  static const Color removed = Color(0xFFB4513F);

  /// Select mode, on the paper: yellow darkened to read.
  static const Color yellow = Color(0xFF8A6D1F);

  /// Draw mode, on the paper: pink darkened to read.
  static const Color pink = Color(0xFF7E5574);

  /// Yellow as a highlighter, let through: what a search found.
  static const Color highlight = Color(0x73D4B86A);
}

/// The type of the frame: Libertinus Serif at basis's sizes, so a heading
/// in the app and one on the board are the same heading.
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

  /// The line typed into.
  static const double line = 24;

  /// A page's title, a dialog's.
  static const double title = 24;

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

  /// A heading: all in small caps, letterspaced, dim, at [size].
  static TextStyle heading({double size = body, Color color = Chalk.dim}) =>
      TextStyle(
        fontFamily: serif,
        fontSize: size,
        height: size == body ? bodyHeight : smallHeight,
        letterSpacing: size * tracking,
        fontFeatures: smallCaps,
        fontWeight: FontWeight.w400,
        color: color,
      );

  /// A kind or a label set beside its value — *page*, *file*, *chat*,
  /// *saving* — in small caps at the secondary size.
  static TextStyle label({Color color = Chalk.dim}) =>
      heading(size: small, color: color);
}
