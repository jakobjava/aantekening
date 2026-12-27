# The page format

A page is a JSON document. It is the `document` of the page's file in the
notes folder (see [The notes folder](#the-notes-folder)), the `body` blob of
`page_bodies` in the index (gzipped above 4 KiB), and byte-identical to what
`Export page` writes to disk. There is no second, private representation.

```jsonc
{
  "formatVersion": 1,
  "id": "01J8ZC4T0E9WZ1Q5M2N3P4R5S6",   // ULID, matches pages.id
  "revision": 42,                        // increments on every edit
  "canvas": {
    "background": { "kind": "grid", "spacing": 24,
                    "lineColor": 520093696, "paperColor": 4294967295 },
    "paperWidth": 816,                   // optional printable-width guide
    "typeface": "Source Sans 3",         // what its text is set in; left out
                                         //   for "Libertinus Sans"
    "layout": "pages",                   // optional: "canvas" (the default)
    "sheets": {                          // the sheets, once ever shown as pages
      "size": "a4",                      // "a4", or "letter" for older pages
      "orientation": "landscape",        // optional: "portrait" (the default)
      "orientations": ["portrait", "landscape"], // optional: one a sheet,
                                         //   for sheets turned each its own way
      "scale": 1,                        // how many times the paper's size
      "templates": ["lined", "grid"]     // one a sheet: blank, lined, grid,
    }                                    //   dotted, music or cornell
  },
  "elements": [ /* … */ ]
}
```

A page shown as pages is the same page cut into `sheets`: bands from its
top, one after another, each as tall as its sheet, `size` times `scale` in
page units (A4 is 793.7 by 1122.5, Letter 816 by 1056), width and height
swapped for a sheet turned `landscape`, as many as there are `templates`.
Sheets all turned one way are written with `orientation`; sheets turned
each its own way with `orientations`, one a sheet, which a reader without
it shows upright. On screen a narrower sheet lies in the middle under a
wider one, but on the page every sheet starts at its left edge. Nothing in
`elements` changes with `layout`; the sheets are kept when the page is
shown as one paper again, to go back to (ADR 32).

A page's `typeface` is what its title, and all text on it that names none of
its own (`font`, below), is set in. A page that says nothing is set in
Libertinus Sans, as every page was before it could say so (0.1.28 and before):
a page never changes what it is set in by itself, for its lines and the ink
beside them would part (ADR 69). A build that does not know it shows the page
in Libertinus Sans, and leaves it out if it saves the page.

## Elements

Every element carries `id`, `type`, `frame`, `createdAt`, `updatedAt`, and
optionally `z` and `locked`. `frame` is `{x, y, width, height, rotation?}` in
page units, from the page's top-left corner, so `x` and `y` are not negative;
rotation is radians clockwise about the frame's centre. Ink has no
rotation of its own: turning or scaling handwriting rewrites its samples, and
its frame is the box around its strokes. A text box's text starts 6 units in
from its frame's sides and 12 below its top, the band it is moved by, and
the frame reaches 8 below it.

`locked: true` makes an element part of the page's background — a picture or
PDF page set as the background to write over. It is drawn beneath all ink
and everything else, in `z` order among the other backgrounds, and cannot be
picked, moved or erased until it is taken out of the background again.

| `type` | Payload |
| --- | --- |
| `text` | `blocks`: see [Rich text](#rich-text) below |
| `ink` | `strokes`: `{tool, color, width, line?, fill?, points}` |
| `image` | `assetId`, `fit`, `altText?`, `recognizedText?` |
| `pdf` | `assetId`, `pageIndex`, `extractedText?` |
| `tikz` | `source`: the picture's LaTeX |
| `plot` | `plot`: see below |

An image's `fit` is `contain`, `cover` or `stretch`; a picture stretched out
of its proportions by a side of its selection box becomes `stretch`, so it
fills the frame it was given.

Builds before 0.1.0 also wrote `math` elements (`source`, `mode`), a formula
on its own, `table` elements (`columnWidths`, `rows` of cells, each a block)
and `group` elements (`childIds`). A `math` or `table` element is read as a
text box holding the formula or the table, where it was, and written as one
the next time the page is saved; a `group` is left out, its members
staying.

A `plot` is drawn again from its formulas whenever it is shown (ADR 56).
Its `plot` is `{entries, sliders?, window, inSpace?, box?, camera?}`:
`entries` are the formulas, each `{latex, color, hidden?}`; `sliders`
are `{name, min, max}`, a slider's value being in its formula, `a=2`;
`window` is the part of the plane shown, `{xMin, xMax, yMin, yMax}`. A
plot in space has `inSpace: true`, the `box` it is drawn in,
`{xMin, xMax, yMin, yMax, zMin, zMax}`, and the `camera` it is seen
from, `{yaw, pitch}` in radians. Plots are new after 0.1.22: a build of
0.1.22 or before leaves them out, and loses them if it saves the page.

A highlighter stroke's `width` is the height of its chisel nib, and its
translucency is in its `color`'s alpha.

A `color` of `16777215` (`0x00FFFFFF`, transparent white), on a stroke or in
text's marks, is no colour but the inverse of what lies beneath: drawn white
and laid on the page by difference. A build that does not know it draws
nothing there, rather than a colour it never was. Shapes have no type of
their own: they are ink, their corners sampled twice so they stay sharp.

A stroke's `line` is `dashed` or `dotted`, and left out for a whole line;
its `fill` is the colour what it goes round is filled with, the area within
its points closed from the last back to the first, and left out for none.
Both are new in 0.1.19, and written only where they are not the usual, so
ink that has neither is written as it always was. A build before reads a
stroke that has them as a whole line with no fill — and writes it so, if
the page is changed there.

`points` is a flat array of `[x, y, pressure, tilt]` tuples, rounded to two
decimals. Flat rather than nested because a handwritten page holds hundreds of
thousands of samples, and this is both smaller on disk and loadable straight
into a `Float32List`.

Colours are 32-bit ARGB integers.

## Rich text

A text box's `blocks` are its paragraphs, in order. A block is either text:

```jsonc
{
  "kind": "bulleted",     // paragraph (omitted), heading1-3, bulleted,
                          // numbered, todo, code, quote
  "indent": 1,            // nesting depth, omitted when 0
  "checked": true,        // to-dos only, omitted when false
  "bullet": "dash",       // bulleted lists only, omitted for the default disc
  "marker": "➢",          // a bullet as written elsewhere, drawn instead
  "align": "center",      // start (omitted), center or end
  "spacing": { "before": 4, "after": 0, "line": 14 }, // as written elsewhere
  "runs": [
    { "text": "area " },
    { "text": "\\pi r^2", "math": "latex" }, // a formula
    { "text": " exactly", "marks": { "bold": true } }
  ]
}
```

or an embedded object on a line of its own:

```jsonc
{ "embed": { "kind": "pdfPage", "assetId": "01J…", "page": 3,
             "width": 816, "height": 1056, "text": "…page text…" } }
```

**Formulas are runs.** A run with `math` set is a formula whose `text` is its
LaTeX. `math` is always `latex` in pages written now, however the formula was
typed: Simple syntax is only a way of editing, translated each way. Pages from
earlier builds may hold `linear` runs, whose `text` is Simple syntax; they are
translated to LaTeX when the page is opened, and saved that way. Keeping
formulas in the flow of the text is what lets one sit in the middle of a
sentence, and it means a build that does not know about formulas still shows
their source rather than losing them. Formulas are never
merged with neighbouring runs. A formula alone in its block is typeset in
display style.

`marks` holds only the formatting that is set: `bold`, `italic`,
`underline`, `strikethrough`, `code`, `color`, `highlight`, `link`, `size`
(in points; 11 is the body size), `font` (a typeface's family name, kept from
the program the text was written in and drawn in a typeface of the same
measure where it is not installed) and `script` (`superscript` or
`subscript`). A formula's marks carry only `color` and
`size`: it is typeset by its own rules, so bold or underline mean nothing to
it. A highlight on a formula, whole or in part, is in its LaTeX, as
`\colorbox{#FFEF9D}{$…$}`, in the highlight's colour as it looks on the white
paper.

A bulleted block's `bullet` is the mark before its items: `disc`, the default,
which nests as a disc, then a circle, then a square, or `dash`, which stays a
dash at every level. Typing `* ` starts a list of discs and `- ` one of dashes,
as Word does. A `marker` is a bullet as another program wrote it — `○`,
`▪`, `➢` — drawn as its shape where the page draws one, and as the character
otherwise; `bullet` still says which list it is.

`spacing` lays a paragraph out as the program it came from did: `before` and
`after` are the space above and below it and `line` the height of its lines,
all in points; without `line`, lines are as high as the typeface sets them.
A block without `spacing` is laid out as the page lays out what is typed
on it. Imported text keeps it, so handwriting over the text still falls on
its lines.

**Tables** are runs of blocks, each with a `cell` naming the cell it is a
line of, in reading order, as Word keeps tables:

```jsonc
{ "runs": [{ "text": "Name" }], "cell": { "row": 0, "column": 0, "width": 96 } }
{ "runs": [{ "text": "Age" }],  "cell": { "row": 0, "column": 1 } }
```

Rows and columns count from zero. Several blocks in a row with the same cell
are its lines; a cell that comes before the one above it in reading order
begins another table. `width` is the column's width in page units, where its
line was dragged, carried by every cell of the column; without it the column
fits its text. It is the whole cell's: the text is inset 6 units from the
lines on either side. A cell may carry `shading`, its background as an ARGB
colour, and `"borders": false` when its lines were hidden; the editor then
draws them faint, so the table can still be seen. A build that does not know tables shows the cells as
paragraphs, one after another. Readers repair a table missing cells by adding
them empty.

A text box with `"autoWidth": true` widens to fit its longest line, up to a
limit, as a new OneNote container does; resizing it by hand clears the flag.
The limit is `widthLimit`, in page units and frame and all, where it has one
— a container brought over from OneNote keeps the width it wrapped at — and
600 otherwise.

**Embeds** are pictures (`"kind": "image"`), PDF pages (`"pdfPage"`, with
a zero-based `page`) and attached files (`"file"`, with the file's `name`)
from the asset store. A file is shown as its name, type and size, and
opened with whatever opens it on the computer. `width` and `height` are the
preferred size in page units, as the handles at its corners set them; a box
narrower than that shows the object scaled down to fit. `text` is indexed for search — a PDF page's text layer, or a
picture's description.

## Links to notes

A link to a note is a URI, and may be a text run's `link`:

* `aantekening://notebook/<id>` and `aantekening://section/<id>`
* `aantekening://page/<id>`, with a place on the page after `#`:
  `element=<id>`, and in a text box `&block=<n>` for its paragraph, counted
  from zero, and `&from=<i>&to=<j>` for words of it — a sentence, say — as
  offsets into the paragraph's text, its runs' text joined.

Identifiers are the workspace's own, so a link keeps pointing at the same
thing however it is renamed or moved.

## What agents changed

A page an agent changed through `aantekening-mcp` keeps every change as
one that can be undone (ADR 59): an agent only **adds** and **hides**,
and nothing it does is deleted until the person keeps or drops the
change. Such a page is of `formatVersion` 2, its file of `format` 2, so
that a build that does not know the marks leaves it alone rather than
show what is hidden and lose the marks when it saves. A page no agent
changed stays as it was.

```jsonc
{
  "formatVersion": 2,
  …,
  "agentChanges": [                       // oldest first
    { "id": "01J…", "by": "Claude Code", "at": 1796…,
      "why": "Wrote it as a formula", "on": true }
  ],
  "elements": [
    { "id": "b", "type": "text", …, "blocks": [
      { "runs": [
        { "text": "The wavelength is " },
        { "text": "twice the length", "hiddenBy": ["01J…"] },
        { "text": "\\lambda = 2L", "math": "latex", "addedBy": "01J…" },
        { "text": "." } ] } ] },
    { "id": "p", "type": "plot", …, "addedBy": "01J…" },
    { "id": "old", "type": "image", …, "hiddenBy": ["01J…"] }
  ]
}
```

* `addedBy` names the change that added a run, a paragraph (on the block:
  its beginning), or an element; `hiddenBy` the changes that hid it, any
  number of them.
* Something is shown if the change that added it — if any — is on, and
  no change that hid it is. A change named that is not in `agentChanges`
  counts as on.
* A hidden paragraph's beginning is shown even so when there is no shown
  paragraph before it in the box: the box's first.
* A text box nothing of which is shown is not shown; `elements` holds it,
  hidden, still.
* `on` is false for a change undone. **Keep** of one that is on deletes
  what it hid and removes its marks; of one that is off (*Drop*), deletes
  what it added. With the last change gone, the page is of the first
  format again.

What reads a page — search, the PDF, spelling, `read_notes`, copying —
reads it as it is shown. Pictures and files only something hidden shows
are kept as long as the page is.

## Compatibility rules

The format is designed to be read by builds that did not write it:

* **Unknown element types are skipped**, not treated as corruption. A page
  written by a newer build still opens, minus what this build cannot draw.
* **Unknown fields are ignored**, so additive changes need no version bump.
* **Missing or wrongly typed fields fall back to defaults** rather than
  throwing. Only a document that is not a JSON object is rejected outright.
* `formatVersion` rises only for a change a previous build could not safely
  ignore.

These rules exist because the alternative — refusing to open a file — locks
someone out of their own notes.

## What is *not* in the page document

Titles, the date shown beneath a title (`created_at`), position among
siblings and tags are properties of how a page sits among the notes rather
than of its contents: they are the page's file's `page` and `tags`, beside
its document. The search index is the index's own, made again from the
files. Attachments live in the content-addressed asset store;
the page refers to them by `assetId`.

## The notes folder

The notes are a folder of files, one for each thing, so a service that
syncs folders can keep them on several computers (ADR 19):

```
aantekening.json          {"workspace": "<ULID>", …} — which notes these are
notebooks/<id>.json       sections/<id>.json
pages/<id>.json.gz
files/<id>.json.gz        the files of sections, beside their pages (ADR 60)
chats/<id>.json.gz        the chats with agents (ADR 60)
assets/<ab>/<sha-256>     pictures, PDFs and files, by their contents
```

Every file is JSON — a page's, a file's and a chat's gzipped — beginning
with its `kind` and `format`:

```jsonc
{ "kind": "page", "format": 1,
  "page": { "id": "01J…", "sectionId": "01J…", "title": "…", "createdAt": … },
  "tags": ["exam"],
  "assets": [ { "id": "01J…", "sha256": "…", "mimeType": "image/png", … } ],
  "document": { "formatVersion": 1, … } }   // the page document above
```

A notebook's file holds `notebook`, a section's `section`. A page's
`assets` name the files in `assets/` its document refers to by
`assetId`, so another computer can find them by their SHA-256.

A file of a section (ADR 60) is in a section as a page is, its contents
an asset:

```jsonc
{ "kind": "file", "format": 1,
  "file": { "id": "01J…", "sectionId": "01J…", "title": "Integrale.html",
            "position": 3, "createdAt": …, "updatedAt": …,
            "contents": { "asset": { "id": "01J…", "sha256": "…",
                                     "mimeType": "text/html", … },
                          "at": …, "by": "Claude Code", "chat": "01J…" },
            "earlier": [ { "asset": { … }, "at": …, "chosen": true } ] },
  "text": "…" }   // read from what it holds, for search and agents
```

`by` names the agent that made what it holds, and `chat` the chat it
was made in; neither is there for what the person brought in. `chosen`
marks contents an agent made that the person took back. `earlier` holds
what it held before, the latest first: the last five, and the person's
last besides.

A chat (ADR 60) is in no section:

```jsonc
{ "kind": "chat", "format": 1,
  "chat": { "id": "01J…", "agent": "claudeCode", "title": "…",
            "createdAt": …, "updatedAt": …, "conversation": "…",
            "computer": "laptop" },
  "notes": { "given": ["01J…"], "read": [], "made": [], "edited": [] },
  "transcript": [ {"prompt": "…"}, {"answer": "…"}, {"thinking": "…"},
                  {"tool": {"id": "…", "title": "…", "kind": "read",
                            "status": "done", "detail": "…"}},
                  {"question": {…}, "chosen": "Allow"}, {"problem": "…"} ] }
```

`conversation` is the agent's own id for it, by which it takes it up, on
the `computer` it was had on. `notes` names the notebooks, sections,
pages and files it was handed, read, made and changed.

A build from before them (ADR 60) reads neither folder, and leaves them
as they are.

A notebook, section or page in the bin has `deletedAt` set, and is
restored by clearing it. A thing deleted for good leaves a **tombstone** where its file was —
`{"kind": "page", "format": 1, "id": "01J…", "purgedAt": 1758…}` — so every
computer lets it go. A file that is missing deletes nothing. A file of a
`format` above this build's, or one that cannot be read, is left alone.
So are the `conversations/` and `kept/` folders the app's AI once kept
(ADR 53): nothing reads them, and they can be deleted.

Files are written beside where they go (a name starting with `.`), flushed
and moved over it. A sync service's copy of a page's file — any name that is
not an identity — becomes a page of its own and is removed.

## Exports and backups

**An export** (`.aantekening`) is a zip of the files of what was exported,
laid out as in the notes folder, with `aantekening-export.json` naming the
notebooks, sections and pages in it at its root instead of
`aantekening.json`. Importing one gives the notes back, pages keeping their
identity.

**A backup** is a zip of the whole notes folder as it was, restored into a
folder of its own as notes of their own.
