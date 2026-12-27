# 63. The library as a pane

**Status:** replaced by [ADR 74](0074-graph-and-settings-beside-the-page.md):
Pages, Recent and Find have what the library had. The contents and the history
as they are read here are still the phone's. It followed ADRs 60, 61 and 62, and
folded the timeline (ADR 55) and the graph into the library, leaving the picker
(ADR 40) for going quickly from page to page

## Context

The notes, the chats and the files are one body of knowledge (ADR 60),
but there is no one place to see it. The picker floats over the page and
shows notebooks, sections and pages in three narrow columns; a section's
files follow its pages there, but chats are only under **Chats** in the
chat, as a flat list, and the timeline lists pages alone. The user: "I
currently do not feel like I have good overview of the AI chats, my notes,
the files etc. … the current state is bad."

The user works in vim and wants no sidebar: an overview is called up by a
key and goes again. vim's own answer is the directory buffer — netrw,
oil.nvim — a list in the window where a file would be, worked with the
same keys, which becomes the file opened from it. The chat became a pane
in the split (ADR 62); the library can be one too. The concept canvas
drew it as a table of contents beside a list of what happened recently.

## Decision

**Going to a page and looking round are two things.** To go to another
page in a section known, a whole pane is too much: the picker stays for
that, floating and gone again as now. To see what there is — notes,
files and chats together — the library is a pane. As a vim user keeps a
fuzzy finder beside a directory buffer, the app keeps both, each a key
of its own.

**Space p is the quick picker, for what has the keys.** On a page it is
the picker: notebooks, sections and pages in its columns, a section's
files after its pages, as now. In the chat it is the list of chats, to
go back to one. The chat's field takes Space as a space, so there it is
Ctrl+Shift+E, the picker's own key, which does the same. Ctrl+P, Go to,
stays for a jump by name.

**The library is a tab, as the chat is.** **Space l** (Ctrl+Shift+B)
turns the tab showing into the library, open where that tab's page is:
its notebook, its section unfolded, the cursor on the page. **Enter**
opens the page, file or chat under the cursor in that same tab, which
becomes it — the library is gone until called again, as oil's buffer is.
**v** opens it in the split beside, **s** beneath, **t** in a new tab.
Ctrl+O, or Esc, goes back to what the tab showed before. Being a tab, it
can be split beside a page and kept there while working, but nothing
docks it: it is there because it was asked for.

**A table of contents.** The left of the pane is the notebook as a book
lists itself, in the chalk look (ADR 61): the notebook's name, then its
sections numbered i, ii, iii, each with how many pages, files and chats
it has — "9 pages · 2 files · 5 chats". **l** unfolds a section, **h**
folds it, **j k** move, **-** goes up to all the notebooks. An unfolded
section lists, under small-capital heads, its **pages** with their dates,
its **files** with their kind and who made them, and **chats that worked
here** — those that read, made or changed something in the section,
taken from the chats' own record (ADR 60) — with what they did: "read
2 · changed 1". Chats that touched the notebook but no one section come
last, as *chats about the whole notebook*; at the top, chats that
touched no notebook have their own line.

**What happened, everywhere.** The right of the pane is a history of
every notebook, whichever is open, by day: pages made — at the date
beneath their titles — and edited; files put in and given new versions;
chats talked in, and what their agents made and changed, in yellow, to
be looked at; what went into the bin, in red. Each line says what
happened, to what and where (`Activity`). It is the timeline (ADR 55)
grown: its tags stay along its top, a click or, the keys in the history,
**h** and **l** narrowing it to one; **#** tags a page, and **R** and
**X** rename a tag or take it off every page. Its choice between a page's
own date and when it last changed goes, both being lines of their own
now. Enter opens what a line is about — the page an agent changed, not
the chat — and for what is in the bin, the bin. **Tab** goes from the
contents to the history and on to the graph. In a pane too narrow for
both, the contents show and the history is that key away. It keeps the
latest 400 lines: what happened before them is in the contents still.

**Another notebook a key away.** Above the contents, the notebooks are
named in a line, numbered I, II, III, the one open bright: a click opens
another, and **[** and **]** go to the one before and after, round from
either end. **-** still goes up to all of them.

**One filter for all of it.** **/** narrows the contents and the recent
list together to what has the words typed, in its name or, for pages,
files and chats, its text — the search the search line already does —
and keeps the sections holding a match unfolded. Above, **all · pages ·
files · chats**, or **1** to **4**, narrows them to one kind.

**What the cursor is on says what can be done with it.** A line at the
foot names the thing under the cursor and its keys: for a page **c**
lists its chats, for a chat **a** opens it in its agent's app (ADR 60),
for a file Enter opens it in the program for it.

**The picker's keys, and the library's, are one set.** What the picker
does to a row, the library does to what the cursor is on, by the same
key: **n** another of its kind and **N** one beneath it, **r** rename,
**d** delete, **x y p** cut, copy and paste, **J K** move it down and up
among its own, **o** the order of its list, **z** fold or unfold, **t** in
a new tab, Space or a right-click for the rest, **b** the bin. The
library's **v** and **s**, beside and beneath, open a page from the
picker too. A key that means one thing in one means nothing else in the
other: the agent's app is **a**, since **o** orders.

**The picker keeps to going somewhere.** Its graph and its timeline,
which are for looking round, move to the library: the timeline becomes
its recent list, and the graph its other view (**Tab** in a wide pane,
as it was in the picker). Ctrl+Shift+G and Ctrl+Shift+O open the
library on them. The picker keeps its columns and its keys.

## Consequences

- One overview of notes, files and chats, worked as a vim user works a
  directory, and gone as soon as something is opened from it; and the
  picker, lighter, for the quick step from page to page.
- Three ways to a page — Ctrl+P by name, Space p by place, Space l to
  look round — each for its own need; the menu says which is which.
- The picker loses its graph and timeline views; the timeline becomes the
  recent list, and its tests are rewritten for the library.
- Moving a page or a section by cut and paste stays; dragging in the
  library is left for later, as it was in the picker.
- An agent's changes still waiting to be looked at are kept in each page
  (ADR 59), with no index of them: the library cannot yet mark such a
  page "to look at", as the concept drew. It needs that index first;
  until then it is left out.
- Numbering sections i, ii, iii in the contents and tabs i, ii, iii on
  the status line uses the same numerals for two things; in the library
  they are set as a book's chapters, at the left of each line, which is
  hoped to keep them apart.
