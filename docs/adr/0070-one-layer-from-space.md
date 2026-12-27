# 70. One layer, opened by Space

**Status:** accepted 27 December 2026. Revises where the menu and the picker
open, which [ADR 66](0066-one-look-and-one-set-of-keys-with-every-other-app.md)
and [ADR 68](0068-a-look-with-depth-and-movement.md) had in the middle of the
window. [ADR 72](0072-what-one-looks-for-is-shown-as-it-looks.md) brings the
search, the tabs, the recent pages, the bin and the sheets into it, and
[ADR 73](0073-boards-of-samples-and-sliders.md) gives Draw, Text and View
boards, and [ADR 74](0074-graph-and-settings-beside-the-page.md) says what stands
beside the page instead

## Context

Nothing but the page and a bar shows until it is asked for, and all there is
to ask for is behind Space. But each thing asked for came as a window of its
own: the menu in the middle, the picker elsewhere and in another size, the
search a line somewhere else again. From one to the next everything jumped, and
none of it seemed to belong to the rest. The menus were lists of words, which
say what a key does and nothing of the notes they act on.

A sidebar with toolbars would have tied it together, and taken room from the
page all day for what is wanted for a moment.

## Decision

* **There is one layer.** Space opens it against the bar, and all that is
  opened from there opens in the same place: the menu, its further layers, the
  pages. The bar names the way there, and a name clicked goes back to it.
* **The page is moved along by it, or stays in place under it.** Moved, it is
  not laid out again, only shown further on. Which of the two is a setting. It
  starts at what suits the side the bar is on: at the top and the left the page
  moves; at the bottom and the right, where the page's own beginning would go
  out of sight, it stays.
* **It moves in one line, straight from the bar and back,** what is in it with
  it. What opens in it is in its place at once: only the edge goes to where the
  layer ends then. At first that came in from the right as well, as it does on a
  phone, and the two together went aslant.
* **The bar is at any of the four sides,** and the layer with it. At the left
  and the right it stands upright, each tab a small picture of its page with
  the name beneath. Text is never turned on its side.
* **The menu shows what it is about:** panes with a head each, cards with the
  section one is in, the pages last open and the tabs as they look, the pen in
  its colour. What is there to see is an addition: the keys are the same.
* **The cursor goes by where things stand.** h j k l go to what is beside,
  above and below, and Enter opens it, so that nothing has to be known by heart.
  A letter works at once, whether or not anything has been drawn yet.
* **The keys are not shown** until *?* is pressed, and then only while the layer
  is open. **Settings → Appearance → Key tips** shows them always.
* **In the pages, the page shown follows the cursor.** Enter stays there, Esc is
  back where one was. A page only gone past is in neither the history nor the
  pages open lately.

## Consequences

* A key with nothing to do leaves the layer open, where it used to close the
  menu: a slip costs one key and not two. Typed ahead, before the layer shows,
  it ends the sequence as before.
* The menu and the pages are no longer moved and sized by hand. What is left
  floating, the search line and the plotter among them, is.
* Pictures of pages are drawn one at a time while nothing else is to be done,
  and kept in memory only. Nothing is added to the notes folder.
* A place in the layer is either a layer of keys or a view with keys of its own
  (`LayerPlace`), so the search, the tabs and the bin can come into it one by
  one.
