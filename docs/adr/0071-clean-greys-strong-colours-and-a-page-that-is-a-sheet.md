# 71. Clean greys, strong colours, and a page that is a sheet

**Status:** accepted 27 December 2026. Revises the colours of
[ADR 68](0068-a-look-with-depth-and-movement.md) and the greys of
[ADR 69](0069-source-sans-and-a-page-says-what-it-is-set-in.md), the bar of
[ADR 70](0070-one-layer-from-space.md), and of
[grondwet](https://github.com/jakobjava/grondwet), version 6, which is to
follow

## Context

With the layer built, the app still looked flat, and a little washed out. The
greys were warm and close to each other, so that a pane hardly stood out from
what it lay on. The colours were pastel, all equally light, and there was
little of them. Where the keys were was shown in a grey among greys.

The page was a card with a strip of dark round it, which reads as one more pane
and not as the paper everything else is about. A black line ran under its title,
the title began further to the left than the text, and in the bar stood the word
*Normal* and *100 %* nearly all the time, which say that nothing is the matter.

The two were tried in a drawing of the whole interface, each to be turned on
and off. Livelier things were tried there too: ink that splashes, a cursor that
springs, icons that move by themselves. They were turned down at once.

## Decision

* **The greys are neutral, with a clear step from each to the next,** from
  `#2A2A2C` for what lies round things to `#56565C` for what is picked.
* **The colours are strong.** They are marks: a dot, a line, a band, an icon.
  Words in blue and red, which have to be read on grey, are in a lighter shade
  of their own (`Palette.blueWords`, `Palette.redWords`).
* **Where one is has the colour of the notebook.** The band behind the row the
  keys are on, the line under the tab showing, the edge of the field typed in
  and of the window with the keys, and the stroke before a page's date are all
  in it: one sees which notebook one is in without reading. What is picked and
  does not have the keys stays grey, or there would be two of them. A colour too
  dark to be seen on the greys is lightened first (`look/here.dart`).
* **The band is mixed,** a third of the colour in the grey, with an edge of
  more of it. ADR 66 has it that a colour is used as it is or not at all. The
  whole of it behind a row would be the loudest thing there is, and white words
  on yellow are not read.
* **The page is a sheet that goes on past the window.** It reaches the three
  edges the bar is not at, has corners only towards the bar, and lies over it
  with a soft shadow, a deeper one while the layer is open. In a split window
  each half has all its corners.
* **Light comes from above:** the grey round things is a little lighter at the
  top, and each pane has a lighter upper edge. Nothing else has a gradient.
* **What is as usual is not said.** Normal mode is a green dot; the other modes
  have their name, and a line in their colour along the edge of the window. The
  zoom is there when it is not the actual size. The scroll bars are there while
  the page moves or the pointer is where they are.
* **A page has one edge down its left.** The title is bold and begins where the
  text does; the line under it is gone, and before the date stands a short
  stroke in the notebook's colour. It is the same on a phone, in a PDF, on paper
  and in the small pictures of pages.
* **Lively is not playful.** Colour, depth and what the notes themselves look
  like make the app lively. Movement stays what ADR 68 says it is: the
  answer to what is done, short, and never with a bounce.

## Consequences

* The theme depends on the notebook. It is built once for each colour and kept
  (`app.dart`); the picker, where the cursor passes from notebook to notebook,
  has the colour of the one it is on (`Here`).
* A new thing that says where the keys are takes `context.here`, and not a
  colour of the palette.
* Pages exported before have the line under their title, and those exported now
  have the stroke. The title takes the same room, so nothing on a page moves.
