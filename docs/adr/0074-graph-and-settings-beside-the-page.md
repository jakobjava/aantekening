# 74. The graph and the settings stand beside the page, and the library is gone

**Status:** accepted 27 December 2026. Goes on from
[ADR 62](0062-the-chat-as-a-pane-in-the-split.md), which put the chat there, and
replaces [ADR 63](0063-the-library-as-a-pane.md)

## Context

[ADR 70](0070-one-layer-from-space.md) sorted what the app shows besides pages
into two: what is gone through to come somewhere, which is a layer beside the
bar and goes again, and what is worked with for longer. The chat was of the
second kind and stood beside the page. The settings floated in the middle of the
window and hid the page they were about. The graph was one of three views of the
library, which was a tab in the place of the page: one looked at the notes with
the notes out of sight.

And the library had lost its reason. It was made as the one place to see notes,
files and chats together. By now Pages has the files under their section, Recent
has the pages written on lately, Find looks in all of it, and each of them shows
the page the cursor is on. What was left in the library alone was the history,
the tags to narrow it by, and the chats of a section.

## Decision

* **A window beside the page is one thing, three times.** The chat, the graph
  and the settings each have a head with their name and a cross, and open in the
  split. One key opens it with the keys in it, takes the keys there if they are
  elsewhere, and closes it when it has them; Esc gives the keys to the page and
  leaves it standing; q closes it. One takes the place of another. Space, /, :
  and ? do there what they do on the page. Each is kept with the tabs.
* **In the graph the page follows the cursor**, as it does in the layer: h, j, k
  and l go to the nearest that way, one joined to it before another; Enter stays
  and goes to the page, Esc goes back to the one there was. On a notebook or a
  section Enter goes into it. The dots are in the colour of their notebook, and
  only what the cursor is on and joined to is bright.
* **The settings are rows, worked as a board is**
  ([ADR 73](0073-boards-of-samples-and-sliders.md)): what is set at the left, and
  at the right all there is to choose, as it looks where it has a look. j and k
  go from row to row, `,` and `.` take the one before and after, a digit that
  one, Enter the next. The page beside them shows at once what it did. The page
  called Layout had two rows left and went into Appearance.
* **The library is gone, and what only it had is where one would look for it.**
  The history is a third turn of Recent, after the pictures and the calendar.
  The tags stand along the top of all three, `[` and `]` going from one to the
  next, with # to tag a page and R and X for the tag itself, as in the library.
  In Pages, **c** has the chats about a page, a section or a notebook. Find finds
  chats by their titles and words.
* **Ctrl+Shift+B opens Pages**, for the hand that is used to it.

## Consequences

* Everything besides the page is one of two things now: the layer, which goes
  once one has come somewhere, or a window beside the page, which stays until it
  is closed.
* The graph and the settings are half a window wide. Both do with less: the
  settings have their pages along the top there, and the graph is fitted to the
  room it has.
* What was once narrowed by a kind, pages or files or chats alone, is no longer;
  Find has them under a heading each.
* The phone keeps its Library, which is where it goes from page to page
  ([ADR 65](0065-the-notes-read-on-a-phone.md)).
* The graph shows what lies in what, and not yet the links between pages: they
  are in the text and kept nowhere else, so that would have to be made first.
