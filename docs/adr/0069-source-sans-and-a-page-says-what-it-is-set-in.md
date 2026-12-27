# 69. Source Sans, and a page says what it is set in

**Status:** accepted 27 December 2026. Revises the typeface and the greys of
[ADR 68](0068-a-look-with-depth-and-movement.md), and of
[grondwet](https://github.com/jakobjava/grondwet), version 6, which is to
follow. The greys have since become
[ADR 71](0071-clean-greys-strong-colours-and-a-page-that-is-a-sheet.md)'s

## Context

ADR 68 set the interface in Libertinus, Sans and Serif. The person using the
app then compared nine typefaces in a drawing of the whole interface, and
found Source Sans 3 the clearer one in rows, small counts and buttons. The
greys were too dark: the bar at the top looked black against the white page.

The pages themselves are another matter. A page did not say what it was set
in: text with no typeface of its own was drawn in whatever the app thought
right, which was Libertinus Sans. The two typefaces are not equally wide. Drawn
in the other, lines of every page there is would break elsewhere, away from
the handwriting under and beside them.

## Decision

* **Source Sans 3 for every word of the interface,** titles too, and Source
  Code Pro for what is typed as code. Their letters are larger for their size,
  so the sizes are a point less: 14 for a row, 12 for what is said about it.
* **The greys are lighter,** from `#2B2B29` for what lies round things to
  `#494944` for what is picked.
* **A page says what it is set in,** `canvas.typeface` in its file. A page made
  now says Source Sans 3, one brought in from another program too. A page that
  says nothing is in Libertinus Sans, and keeps the room between its letters
  and the monospace it had: it looks as it did, to the pixel.
* **A page can be changed over by hand,** with Space z t, and back with *u*. The
  app never does it by itself, and does not offer to do it to all.

## Consequences

* The app brings two families more, and Libertinus Sans and Serif still, for the
  pages set in them. Libertinus Mono, which only the interface used, is gone.
* Everything that draws text on paper — the editor, the reader on the phone,
  the small page beside it, the printer — asks the page what it is set in
  (`PaperType`).
* A build before this one shows new pages in Libertinus Sans. Nothing is lost
  but the lines' places, unless it changes the page: it then leaves the
  typeface out.
