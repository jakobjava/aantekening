# 75. One ladder of shadows

**Status:** accepted 27 December 2026. Goes on from
[ADR 71](0071-clean-greys-strong-colours-and-a-page-that-is-a-sheet.md)

## Context

The page cast a shadow on the bar, a pane of the menu a small one on its ground,
and a dialog a wide one on the page, each written down where it was drawn and
made in its own way. Between a page and the settings beside it there was none:
the grey there was as light as the bar is far from the page, so that two windows
which lie on the bar seemed to lie flat next to each other.

## Decision

* **How high a thing lies says what shadow it has**, and there are three heights:
  a *card* on the ground of its window, a *window* on the grey round it, and what
  *floats* over a window. The higher, the wider and deeper. A window that lies
  over the menu is lifted and casts more.
* **Each is made alike**, of a close shadow that draws the edge and a wide one,
  the light coming from above. They are in `look/palette.dart` and nowhere else.
* **Two windows beside each other each cast theirs** on the grey between them, as
  on the bar.
* **All else is flat**: rows, buttons, choices, pictures of pages, and the sheets
  of a page on their desk, which are told apart by their edge or their ground.

## Consequences

* The seam between two windows is as dark as the one under the bar, whichever
  side the bar is at.
* Something new is one of the three, or has no shadow.
