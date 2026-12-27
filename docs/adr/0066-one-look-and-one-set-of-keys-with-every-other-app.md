# 66. One look and one set of keys with every other app

**Status:** accepted 25 December 2026. Follows
[grondwet](https://github.com/jakobjava/grondwet), version 5. Revises the
measures and colours of ADR 61, the status line of ADR 40, the gestures and
the line at the foot of ADR 65, and takes out the glide and the stretch of
ADR 27. Its colours and measures, and *nothing moves by itself* for the frame,
are replaced by ADR 68 and those after it, from which version 6 of grondwet was
written; the keys, the window, the page under the wheel and where the app does
otherwise stand

## Context

ADR 61 took the look of the person's desktop over by hand: its palette, its
type, its square corners. Since then there is a document that says how
everything of theirs looks and behaves — *grondwet*, a constitution — which
the desktop, the terminal and every app follow. It was written from the
desktop and from this app, and settles what the two did differently.

Held against it, the app was close and not the same. The board was another
black. Headings were dim, where they are to be in the colour of the text.
Rows, panels and buttons were a few units off. A field said what it was for
in grey words within it, and a caret blinked in it. Every list had keys of
its own: `d` deleted in one and `dd` in another app. The page still glided
after the wheel and stretched at its end. On the phone the line at the foot
held the page's title among the places to go.

## Decision

**What grondwet says holds here.** This file says only how, and where the app
does otherwise. A question of looks is answered there; a change to the look
is made there first.

**The colours, sizes and type are in one file,** `look/chalk.dart`: `Chalk`
for the board, `PaperChalk` for white paper, `Sizes`, `Lettering`. `Tones`
names the job each does, and has the sizes for a finger beside those for a
pointer. The rest of `look/` is what every part is made of: headings, rows,
tabs, fields, buttons, panels. No part draws its own.

**Fields.** What is typed goes into one kind of line, `TypeLine`: raised, 40
high, its words at 24, and no words of its own in it. What it is for is in
the heading over it.

**Keys, the same in every list.** The library and the picker have `gg` and
`G`, `dd`, `yy`, `r`, `u` for what was deleted last, `o` to open, `{` and
`}`, `:`, `?`, and a number before a key: `3j`. The order of a list is
**O**, what the library shows **f**. In every field Ctrl+W, Ctrl+U, Ctrl+A,
Ctrl+E, Ctrl+N and Ctrl+P do what they do in a terminal (`TypingKeys`).
Whatever a German keyboard has only with AltGr has a second key: `.` and `,`
make thicker and thinner, as `]` and `[` do.

**Nothing moves by itself.** The page follows the wheel and stops with it,
stops at its ends, and does not stretch. Only a flick runs out, as a flick
does everywhere. The caret stands still. The graph is laid out first and
shown when it is done.

**The bar is at the foot,** always; there is no setting for it. It is 34
high, and the tab showing has a line under it.

**The window.** Its title is what is open and then the app: *Golven –
aantekening*. The app draws no title bar of its own, on GNOME neither. When
an agent is done, or asks something, and the window is not the one in use, it
asks the desktop to mark it — on Wayland over xdg-activation, elsewhere by
the urgency hint.

**The phone.** The bar at the foot has four words and nothing else:
**library · recent · search · contents**, or **page** while no page is
showing. Over a page it goes as one scrolls down, and is back at once on
scrolling up or a tap. Nothing to touch is smaller than 48. What the person chooses from comes up from the
foot. What the app has to say stands over the bar until the next touch. From
840 wide the library stands beside the page. The app opens on the board, not
on white.

## Where it does otherwise

* **A text box on the page** is typed in with a word processor's keys:
  Ctrl+A selects everything in it, Ctrl+U underlines, Ctrl+E is code. They
  are what someone coming from OneNote knows, and they were there first.
  Ctrl+W takes back a word there as well.
* **Text selected in a field** is not reversed, only laid on a ground of
  rule: Flutter draws the ground of a selection and leaves its words as they
  are.
* **Sizes on the paper** — the date under a title, the name on a file's tile
  — belong to the page, not to the frame, and are kept as they were: larger,
  they would push down what is written under them on every page there is.
* **A phone on its side** keeps one column, though it is wider than 840:
  under 480 high, two columns would each show five rows.
* **A message on the desktop** still goes by itself after a moment, and `u`
  takes back what it told of after that too.
* **Pen, highlighter and plots** keep the person's own colours, and draw
  mode is pink.

## Consequences

* What the app looks like can be decided in one place for everything the
  person uses, and is no longer decided here.
* Zooming to a text box by a double tap on the phone is gone, with the wait
  for a second tap that it put before every first one. **Fit it to the
  width**, among the contents, and two fingers do what it did.
* `d`, `y`, `g` and `o` in the lists, and `1` to `4` in the library, do
  something else than they did, or wait for a second key.
* Whoever had the status line along the top has it at the foot.
* On GNOME the window has GTK's own title bar, taller than the one the app
  drew.
