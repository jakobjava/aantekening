# 68. A look with depth and movement

**Status:** accepted 26 December 2026. Departs from
[grondwet](https://github.com/jakobjava/grondwet), version 5, whose next version
is to be written from this app once its look is settled. Supersedes the chalk
look of ADR 61 and the icons of ADR 67; revises the colours, the measures and
the stillness of ADR 66. The typeface is [ADR
69](0069-source-sans-and-a-page-says-what-it-is-set-in.md)'s, where the menu
opens [ADR 70](0070-one-layer-from-space.md)'s, and the colours, the greys and
the sheet the page is [ADR
71](0071-clean-greys-strong-colours-and-a-page-that-is-a-sheet.md)'s

## Context

The chalk look was made for a desktop worked by keys: square, two shades and a
rule, headings in small capitals, nothing that moves. On a phone it did not
work. A list that reached its end looked like one that was stuck, as nothing
answered the finger. A section opened and the rows were simply elsewhere. The
app felt dead in the hand.

The contents had a fault of their own. Numerals stood before the sections at
the top alone, so a section in a section began further to the left than the
one it was in. "Pages", "Files" and "chats that worked here" stood between a
section and what it held. A section said *0 pages · 0 files · 0 chats* with
three subsections full of pages in it. The levels could not be seen.

The person using it had grown tired of the look on the computer as well. New
ones were drawn: the first were rejected as too round and too airy. What was
chosen is dark, dense, list-like and softly rounded, and set in Libertinus
throughout.

## Decision

**The look comes first, and the rules for every app after it.** Grondwet's
version 5 holds for the keys, the window and how the app is built (ADR 66), but
not for how it looks. The colours, sizes, type, corners and lengths of a
movement are in `look/palette.dart`.

**Surfaces, not rules.** The window is the darkest grey, the page a sheet with
corners on it, a little in from its edges, and what floats is lighter, with an
edge and one shadow. Of two sheets beside each other the one with the keys has
a blue edge.

**Libertinus Sans for the interface,** the Serif for the name of the place one
is at, the Mono for code. No small capitals, no numerals before things, no
italics for asides: what is said on the side is quieter.

**A list shows how deep things lie.** Every level is set in as far as the one
above it, and a line runs down beside what something holds. There are no heads
between a section and its contents: the icons say what is a page, a file or a
chat. A count is of everything that lies beneath, and what there is none of is
not mentioned. The library, the picker and the phone draw the same row
(`look/tree_row.dart`): what unfolds has a chevron where its icon would be, and
folds away with all that is in it, the sections too.

**The app draws its icons,** in lines of one width on a square of 16. A
notebook is a square in a colour of its own; one without gets a colour that
follows from its id and so stays the same everywhere. Papirus, the set of
ADR 67, is coloured for a file manager and was the loudest thing in the list;
and it put the packages for Android and Windows under the GPL-3.0, which they
are no longer.

**What is done is answered by a movement,** and nothing moves without that.
The band behind the row goes along to the next one; rows make room for what a
section holds; a panel comes up; on the phone, what lies deeper slides in from
the right and back out. A movement never holds up the next key: everything is
already so while it is drawn on its way, and a key held down goes from row to
row without one. Where the system asks for less movement there is none.

**On the phone a list stretches where it ends,** and springs back. On the
computer it stops: a wheel needs no such answer. The page, on either, does not
glide after the wheel, as ADR 66 has it.

**A thing has one way to look, wherever it is.** Every dialog is a panel
with the same head as a pane: its name, small and bold, what it is about, and
a cross at the end (`look/panel_dialog.dart`). A line that is typed in to find
or add something lies bare under that head; a field to fill in has a hairline
edge, and so has a button. One of several is chosen on a drop-down
(`look/drop_down.dart`); all of them stand there only where each needs a
sentence to be understood. Settings are rows: what is set at the left, what it
is set to at the right. On the page, a text box, the box a formula is typed
in, what is picked and the scrollbars have the same soft corners, and the blue
of what has the keys.

## Where it does otherwise

What ADR 66 lists stays so. Besides:

* **The bar is along the top of the window on the computer.** Grondwet has it
  along the foot. The tabs are read before the page they belong to, and the
  search line and Go to open beneath it, where one looks already. On the phone
  it stays at the foot, under the thumb.
* **One of several is a drop-down.** Grondwet shows all of them, one marked. A
  page of settings was then mostly what was not chosen: the pen's two buttons
  alone took ten rows.
* **An ordinary button and a field have a hairline edge.** Grondwet tells them
  from what they lie on by their ground alone, which on a panel is so nearly
  the same that a button looked like a word.
* **A dialog's name is small and bold,** as a pane's is, and not a title in
  the Serif. That is kept for the places one goes to.
* **What is picked on the page is outlined in blue** and not in ink, which
  could be taken for something drawn.

* **The text on a page** without a typeface of its own stays Libertinus Sans,
  though grondwet has the Serif for what is read. The two are not equally
  wide: every page there is would break its lines elsewhere, away from the ink
  and the pictures beside them.

## Consequences

* A list whose rows open and shut has to say what tells its rows apart
  (`CursorList.keys`), for them to be followed to where they go.
* Two views are there for the third of a second in which one slides over the
  other. Whatever holds on to the page showing, as the phone's bar does, has
  to take the one that comes.
* Letters stand in the middle of their line, rather than where the typeface
  puts them, which was a little high beside an icon or in a button
  (`Lettering.even`). The text on a page keeps its own lines.
* Tests that press something and look at once see it on its way; they wait
  for it to settle.
* The packages for Android and Windows are under the app's own licences again.
