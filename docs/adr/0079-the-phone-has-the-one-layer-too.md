# 79. The phone has the one layer too

**Status:** accepted 27 December 2026. Replaces how the window of
[ADR 65](0065-the-notes-read-on-a-phone.md) is laid out, and its bar of words
from [ADR 66](0066-one-look-and-one-set-of-keys-with-every-other-app.md); what
ADR 65 says on where the notes are, and on their only being read, stands

## Context

The desktop had become another app: a grey frame with the page as a sheet in it,
one layer that comes from behind the bar with all there is to go to, panes and
cards with what is in them to be seen
([70](0070-one-layer-from-space.md),
[71](0071-clean-greys-strong-colours-and-a-page-that-is-a-sheet.md),
[72](0072-what-one-looks-for-is-shown-as-it-looks.md)). The phone had stayed at
what it was before: four words along the foot, each to a screen of its own that
was a list of names on grey. To go from one page to another one left the page,
and the list, and looked at nothing on the way that looked like the notes.

A phone has no Space to press. It has a thumb, at the foot of the screen.

## Decision

* **What is read is always there**, as a sheet in the grey frame. The page never
  goes for a list to be shown.
* **The bar says what is being read**, in the colour of its notebook. A press on
  it is the phone's Space: the layer comes up from behind the bar, over the
  page, which stays where it is. Drawn up, it comes along with the finger. A
  press on the page, drawing the layer down, its key or Android's back puts it
  away.
* **The layer has the desktop's panes**: the pages written last, each as it
  looks; the notebooks as cards in their colours, the one being read in lit; and
  at the very foot, by the thumb, the field to search in. All three are in view
  however many notebooks there are. From there it goes to
  a notebook, to all that happened lately, and to what was found, each page with
  the piece of it the words are on.
* **A finger does one thing.** What there is more of where the layer opens goes
  on to the side, and up and down is the layer's own. A long list, a notebook's,
  goes up and down, and there a finger only scrolls: the layer is drawn by the
  name over the list, or by the bar. That a list at its beginning took the layer
  down with it was tried, and felt as if both moved at once.
* **What it goes to is in its place at once**, and only its edge glides to where
  that ends, as on the desktop.
* **Contents is in it too**, not a panel of its own kind. The pages of a PDF are
  in it as they look, with what was written on them.
* **Back is the way one came.** Out of what is in the layer, then out of the
  layer; and from a page picked in it to where it was picked, to pick the next.
  Once put away, the layer is not come back to.
* **Two keys are beside the name**, contents and search, as one wants those
  while reading. The bar goes as one reads on and comes back with a tap, as it
  did.
* **On a tablet the layer stands beside the page**, for good.
* **The desktop and the phone are drawn by the same code**: the frame and the
  sheet (`look/frame.dart`), the panes, the pictures of the pages.

## Consequences

* From a page to another in its notebook is a press more than it was: the bar,
  the notebook, the page. All three are where the thumb is, and the first two
  are there before one asks.
* What the layer opens with is kept in memory while one reads, for it to come up
  with everything in it.
* grondwet asks for a bar of words on Android, up to four. Its next version is
  to be written from this.
