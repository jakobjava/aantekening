# 59. Agent edits that can always be undone

**Status:** accepted; follows ADRs 54 and 58

## Context

An agent reads the notes and makes pages through `aantekening-mcp` (ADR
54), and is talked with in the app (ADR 58). It cannot change a page that
is already there. The person wants it to be able to, on two conditions:

* what an agent changed is told apart from what the person wrote, **in
  the page itself**, not in a log beside it that can be lost or go out of
  step; and
* an agent's change can **always** be undone — days later, on another
  computer, after the person has written around it, in any order with
  other changes — and done again.

Two ways were weighed. A copy of the page as it was before each change
makes undoing possible, but undoing it throws away whatever the person
wrote since. A record of each value a change overwrote, beside the new
one, keeps the person's writing but makes every kind of change — a
colour, a size, a position — a kind of record of its own to get right.

## Decision

**An agent's change only ever adds, or hides.** It adds text, paragraphs
and elements, or it hides them; it deletes nothing, and overwrites
nothing. Every other edit is made of these two: replacing text hides the
old text and adds the new; making text bold hides it and adds it again,
bold; changing a plot hides the plot and adds another. What it does not
fit — moving a box, resizing it — an agent does not do.

**What it added and what it hid are marked where they are, in the page:**

```jsonc
"runs": [
  { "text": "The wavelength is " },
  { "text": "twice the length", "hiddenBy": ["c7"] },
  { "text": "$\\lambda = 2L/n$", "math": "latex", "addedBy": "c7" },
  { "text": "." }
]
```

* A run, a block or an element may carry `addedBy`, the change that made
  it, and `hiddenBy`, the changes that hid it.
* The page keeps its changes, each with who made it, when and why, and
  whether it is **on**:

```jsonc
"agentChanges": [
  { "id": "c7", "by": "Claude Code", "at": 1796…, 
    "why": "Gave the wavelength as a formula", "on": true }
]
```

**What is shown is worked out from these, and nothing else:** a thing is
shown if it was added by no change or by one that is on, and is hidden
by no change that is on. **Undoing a change switches it off; doing it
again switches it on.** Neither touches the text or the elements, so
undoing is always possible, whatever was written since and in whatever
order changes are undone: there is nothing it could fail to find.

**The person's own edits stay ordinary**, and keep the marks working:

* What they type is theirs: unmarked, even in the middle of an agent's
  text. Undoing the agent's change leaves it where it was.
* What they format or move keeps its marks: an agent's text made bold is
  still the agent's.
* What they delete is gone, as now — and with it whatever hidden text
  lay strictly inside what they deleted: on the page without the
  agent's change, that text would have been inside what they deleted
  too. Hidden text at either end of it is kept.
* What they copy is copied as it is shown, and pasted as theirs.

**Keep makes a change the person's.** Keeping a change — or all of a
page's — removes what it hid for good, takes its marks off what it
added, and drops it from the list. It is the only thing that ends the
undoing of a change, and only the person does it. Removing a change that
is off does the same the other way: what it added goes, what it hid
shows. Until one of these, the record lasts as long as the page.

**A page holding an agent's changes is a page of the next format** (its
file's `format` is 2). A build that does not know the marks would read
hidden text as shown, and lose the marks when it saved; the notes
folder's rule — *a file of a format above this build's is left alone* —
keeps it from doing either. Pages without changes stay as they are, and
open in every build.

**One rule, in the core, carries the person's edits into the marked
text.** The editor edits what is shown, as now; each edit is carried
into the runs as stored, hidden ones and all, by one function of
`aantekening_core`, which is the whole of the rules above. Everything
else that reads text — the screen, search, the PDF, spelling,
`read_notes`, copying — is given only what is shown, by default; only
what deals with changes asks for the rest.

**`aantekening-mcp` gains `edit_page`.** One call is one change, with a
`why` the agent must give and its name, which the protocol tells the
server. Its edits, in order, each: replace text found in a page
(`replace` → `with`, as an agent's own editing tools do; found as the
page shows it, or without the marks of Markdown `read_notes` writes),
add paragraphs after one (`add_after`) or at a box's end (`add_to`), add
a text box (`add_box`), a plot (`add_plot`), a TikZ drawing
(`add_drawing`) or a picture from a file (`add_picture`), each where
`at` says if it says, move or resize an element (`move`), draw a plot or
a TikZ drawing anew (`change_plot`, `change_drawing`), or hide an element
by its id (`hide`), which `read_notes` lists with where each is, and the
changes made to the page. Moving and changing are hiding the element and
adding a copy of it as it is to be, so they are undone as the rest is;
handwriting and printouts are moved, never resized. If one cannot be made, none is. Pages an agent makes with
`create_page` are marked as its change too: undoing it hides the page's
contents, keeping it removes the marks. Handwriting is not changed: an
agent may hide a whole drawing or write beside it, never change a
stroke. The server cannot see what the app has not saved; a page
changed while the person types on it is taken in as a change from
another computer is — their version kept as a copy of the page.

**The app shows the changes, if asked.** *Show agent changes* (a view
setting and a key) tints what agents added, marks where they hid text
with a small wedge, outlines the elements they added and, dashed, where
those they hid were. A list of a page's changes names who changed it,
when and why, and what it hid, with *Undo* / *Redo* and *Keep* (for one
undone, *Drop*); what is done there is undone with Ctrl+Z as any edit.
When an agent changes the open page, the app says so. None of it is
printed, or in a PDF. (Hidden text shown struck-through where it was
would need the text box to lay out text it does not hold; the mark and
the list say as much, for now.)

## Consequences

* Undoing never fails and never costs the person their writing; the
  marks say exactly what an agent wrote, word by word.
* Pages grow by what agents hid, until it is kept; a picture an agent
  hid keeps its file, which the folder's clean-up of unused files must
  count as used.
* Every reader of text must be given what is shown, not what is stored.
  That is the risk of this design: a reader that is not would show
  hidden text. It is met by the core giving only what is shown unless
  asked, and by the tests below.
* An agent cannot move, resize or restyle in place; it hides and adds.
  An agent's restyled sentence is two marked pieces where there was one.
* A page with changes opens only in builds that know them.
* **What holds it to "always"** is tested: besides each rule, a fuzz test
  makes agent changes and the person's edits at random, switches changes
  on and off at random, and checks that what is shown is always the page
  as it would be with only the changes that are on — and that keeping
  and removing changes leave it shown as it was.

## Order of work

1. The core: the marks, the changes, what is shown, the rule for the
   person's edits, keeping and removing; the format; the fuzz test.
2. The store and every reader given what is shown; the clean-up of
   unused files.
3. `edit_page` in `aantekening-mcp`, and `create_page` marking its page.
4. The editor carrying edits through the rule; the overlay and the list
   of changes.
