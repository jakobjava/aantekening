# 55. Tags and a timeline

**Status:** accepted; its timeline is the library's recent list since
ADR 63, of files and chats as well as pages

## Context

The notes are found by where they are — notebook, section, page, in the
picker — or by their words, in search. Neither answers two questions a
student asks all the time: *what did I write lately?* and *what belongs
to the exam?* — pages of many sections, about one thing that cuts across
them. A home page of the latest notes was asked for and dropped: what it
would show is the top of a timeline.

The first schema set aside `tags` and `page_tags`, and a page's file has
carried `tags` since the notes folder (ADR 19), but nothing gave a page a
tag or showed one.

## Decision

**A tag is a property of a page, beside its title and its date**, not a
word in its text: given and taken away in a dialog of its own, shown
after the date and time beneath the title with a + to change them — on
that line only, cut short by an ellipsis rather than wrapped, so the
title takes no more room and the page's contents begin where they did —
and kept in the page's file in the notes folder as it always could be. A `#word` typed in the text tags nothing:
tags in the text would be scattered through it, read again on every
keystroke, and renamed only by editing every page that has them.

* **Told apart without regard to case.** A tag typed is trimmed of its
  `#` and its spaces collapsed, and spelled as the tag there is already,
  if one differs from it only in case. Tags of the same name spelled
  differently on two computers are counted as one.
* **A tag changed is no change to the page.** Its file is written again
  — the `page_tags` rows feed the folder's outbox, as they always did —
  but when the page last changed stays as it was, as arranging a page
  leaves it. A tag given goes nowhere a page's contents do not: into its
  copy, its export, its file on other computers.
* **Renamed or taken off everywhere at once.** A tag renamed to another
  there is joins it. Renaming moves the rows of its pages to a tag of
  the new name, never changing the name in place, so every page's file
  is written again with it.
* **A tag with no page goes.** The `tags` table holds only names in use.

`TagRepository` in the store does all of this; the app's
`LibraryActions` and `aantekening-mcp` go through it.

**The timeline is a view of the picker**, beside the notebooks and the
graph, and Tab goes on to it after the graph: every page out of the bin,
the latest first, under the day it is dated (today, yesterday, the days
of the week before) or its month, down a line, each with its time or
day, title, notebook and section, how it begins, and tags. The tags are
along its top, each with how many pages have it, and choosing one shows
only its pages: this is how the pages with a tag are seen, not a view of
its own. Its keys are the picker's — j and k, Enter and t, Space — with
h and l going from tag to tag, as they go from column to column.

* **By the page's date, or by last changed.** The date beneath a page's
  title is when it was made until it is set to the day the page is
  about — a lesson's — so it is the timeline's first order; *o* turns it
  to when each last changed, and the choice is remembered.
* **The tag chosen is kept for the session**, so the timeline opens
  again on the pages it was left on.
* **Worked out in the app, not by a query of its own.** The pages,
  sections and tags are read in three queries, as the graph reads them,
  and grouped and sorted in Dart: for the thousand or so pages a student
  has, it is instant, and it changes with nothing but the store's
  revisions.

**The agent sees them too.** `aantekening-mcp` lists a page's tags with
it and reads them in its heading, lists the tags and the pages of one
(`list_tags`), and tags a page it makes (`create_page`'s `tags`).

## Consequences

* No change to the notes folder's format or the database's schema:
  both had room for tags. A build from before this one keeps a page's
  tags as its file has them, and writes them back unchanged.
* Search does not find a page by its tags, and a PDF of the notes does
  not print them; the timeline and the agent are where they are seen.
* The timeline lists pages only: a notebook or section made is not on it
  until it holds a page.
