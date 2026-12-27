# 72. What one looks for is shown as it looks

**Status:** accepted 27 December 2026. Goes on from
[ADR 70](0070-one-layer-from-space.md): the search, the tabs, what was written
lately, the bin and the sheets come into the layer. The window of Go to and
Commands ([ADR 40](0040-modes-a-menu-and-glass.md)) and the search line are
gone. Recent has the tags and the history as well since
[ADR 74](0074-graph-and-settings-beside-the-page.md)

## Context

With the menu and the pages in one layer, five things still opened elsewhere:
the search as a line over the page, Go to and Commands as a window in the middle
of it, the bin as another, the tabs as a menu of names, and what was written
lately in the library, which takes the tab. Most of them were lists of titles.
A title is what one gave a page before it was written; what one remembers of it
is mostly how it looked: the drawing on the right, the red line under a sum.

There were also two ways to find a page by typing, one by its name and one by
its words, and one had to know beforehand which was wanted.

## Decision

* **A page is shown as a picture of itself** wherever one is looked for: in
  Tabs, in Recent, in the Bin and in Find. A sheet is drawn whole.
* **They work alike.** Side by side in a row that goes on to the edge of the
  window, or two abreast beside a bar that stands upright. h and l go along, the
  page follows the cursor, Enter stays there and Esc puts back what there was.
  What can be done to a page is on the letter it has among the pages.
* **There is one Find,** for a page by its name or its words, a section, a file
  and a command. A page found by its words is shown by a strip cut out of it
  where they are, marked, and not by the words in a row: a formula or a drawing
  beside them is in it too. *>* typed first looks for commands alone, which is
  what Ctrl+Shift+P opens with; Ctrl+P and Ctrl+F both open Find.
* **Names that only have the letters typed somewhere** in their order come last,
  and only where little else was found: otherwise they hide what was meant.
* **Recent has two faces,** for two questions. What was I at: pictures by the
  day they were last written on. What did we do that week: a calendar, with a
  line in the colour of the notebook under each day that has pages. The first
  keeps its order while it is open, so a page looked at does not jump to the
  front.
* **Sheets shows the sheets of the page,** and moves, prints and deletes the one
  the cursor is on, not the one that happens to be in view. It stays open for
  the next; adding one closes it, since that one is to be written on.

## Consequences

* The layer has a kind of place with a field in it: a key the view does not take
  is typed, and those that came before the field was there are typed in it too.
* Strips and pictures are drawn when they come into view, one after another, and
  kept in memory only. Until then they are blank paper of the right size, so
  nothing moves as they come.
* The library keeps its history of everything that happened, with the tags,
  until the library itself comes into the layer. Recent has pages alone.
* A picture says nothing to someone who cannot see it, so the title and the
  section always stand beneath.
