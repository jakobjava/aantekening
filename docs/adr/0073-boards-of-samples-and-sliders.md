# 73. What can be set is a board of samples and sliders

**Status:** accepted 27 December 2026; the board for drawing is split in
[ADR 78](0078-what-is-in-hand-has-a-strip-of-its-own.md). Goes on from
[ADR 70](0070-one-layer-from-space.md): Draw, Text and View, which were lists of
commands with further lists behind them, and the ink picked

## Context

Everything about the pen, the text and the view was behind Space, in lists of
names with a letter each. They were fast, and dead: *Thicker* and *Thinner* said
nothing of how thick the pen was, *Colour ...* opened another list, and what the
pen would draw with the three together was seen only once one drew. The usual
answer is a toolbar, which this app does not have and is not to get; and the
usual panel of sliders is for a pointer alone.

Those who use the app have its letters in their fingers. Whatever took the place
of the lists had to do the same for the same keys.

## Decision

* **A board shows everything of one kind at once, as it is set now.** It has
  panes, and a pane has rows. A row is either samples, each shown as what it
  makes (a colour, a line, a heading in its own size), or a slider for what goes
  from little to much: width, size, strength, zoom.
* **What is in hand is drawn** on a strip of paper, with the same ink as on the
  page, so the three settings are seen together before the pen is down.
* **The letters do what they did.** A letter goes to its row or does what it
  names; the samples of the row it went to come before the letters of the board,
  as they did when they were a list of their own. The cursor always begins on
  the same row, so a sequence of keys does the same each time.
* **j and k go from row to row, `,` and `.` set the row less and more,**
  whatever the row is, and a digit takes that sample. h and l do as `,` and `.`
  do where the board has no such letter. In Text, **k** was the letter of the
  code block: it is still that as the first key, and the block's shown letter is
  **C**.
* **A key that chooses is done with the board, unless one has begun to look
  about:** gone from row to row, or used the pointer. Then it stays until Enter
  or Esc. What is stepped, and the marks of text, always leave it open.
* **The pen writes while its board is open.** A colour or a width is tried on
  the page itself. With no pen in hand a press on the page closes the board, as
  it does every other place of the layer.
* **A drag of a slider is one step of undo.** A slider goes to values between
  the steps the keys take; the next key goes on to the step after it, or before.
* **Nothing moves but the slider's grip.** No ink runs and nothing springs.

## Consequences

* One description of a board, in `layer/board.dart`, gives the picture, the keys
  and the pointer. What a key does cannot differ from what a press does.
* A row that would be too long for its pane goes on beneath, and panes that do
  not fit beside each other stand under each other, so the same board serves a
  bar at the side and a small window.
* A sample that only its look names has its name in a tooltip, and is read out
  by it. A slider tells what it is at in its own unit, and can be stepped by
  whoever does not see it.
* The canvas can hold its undo open while something is dragged.
* The formulas and the galleries stay lists: they are things to put in, not
  things to set.
