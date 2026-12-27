# 78. What is in hand has a strip of its own

**Status:** accepted 27 December 2026. Goes on from
[ADR 73](0073-boards-of-samples-and-sliders.md), whose board for drawing it
splits, and whose word on toolbars it narrows

## Context

There was one board for drawing. It was about the pen whatever one was doing.

* With ink picked, **Space d** still set the pen, and even took it up, which let
  go of what was picked. A drawing could be given another colour only by a key
  of its own, **s**, which nothing on the way there spoke of.
* With the pen in hand, the board had the shapes on it, and their fill, and a
  sight of what the pen would draw: a third of the window, over the page one was
  drawing on. It was a thing to go to and come back from. Yet it is while
  drawing that one changes colour, again and again, and with a pen in the hand
  that would be at the keys.

## Decision

* **The drawing menu is about what one is at.** With ink picked it sets that ink
  and leaves the pen alone. With something in hand it sets that. With neither it
  is the whole board, as it was.
* **What is in hand has a strip**, one row high in a window of usual width: the
  tools, and what there is to set of the one in hand. The pen has a colour, a
  width and a line, the highlighter no line, the shapes also their kinds and
  their fill. Nothing is on it that does nothing there.
* **It is asked for, and stays.** **d** opens it in draw mode, and so does a
  press on what the bar says is in hand, with the mouse or with the pen itself.
  One draws on with it open. **d**, Esc or the same press closes it, and so does
  putting the pen down.
* **It is beside what one does, not in its place.** The bar goes on naming the
  tabs. A key the strip has nothing for is the page's, and the strip goes. Words
  typed in a field are typed there.
* **With the lasso in hand it is about what the lasso has picked**, so that one
  thing after the other can be picked and coloured.
* **Every letter does what it did.** Those of the shapes and their fill bring
  these on where they are not on the strip.

## Consequences

* This is a toolbar while it is open. ADR 73 said the app was not to have one,
  and what it meant stands: none is there that was not asked for.
* **d** in draw mode is spent.
* In a narrow window the strip takes two rows, and with the shapes four.
* The board shows no more what the pen will draw once the pen is in hand: the
  page does.
