# 54. The notes served to agents

**Status:** accepted; follows ADR 53

## Context

With the AI out of the app (ADR 53), an AI reads the notes from outside
it: until now, from a PDF of a notebook, saved and handed over by hand.
What the person wants is an agent — Claude Code, say — that finds and
reads the notes where they are, and writes what it makes of them, a
summary most often, back into them.

What it writes must not be a feature of its own. A summary is a page
like any other, which the person reads, edits, moves, exports or deletes
as they do any page; nothing in the app tells it apart.

## Decision

**A program beside the app, `aantekening-mcp`, serves the notes over the
Model Context Protocol**, on standard input and output: one JSON message
to a line, written by hand (`McpServer`), as little of the protocol as a
server of tools needs. It is a package of the workspace,
`aantekening_mcp`, built on the three that need no Flutter — the core,
the store and interchange — and built as a program by `dart build cli`,
which bundles SQLite beside it. The release ships it in the app's folder
(`mcp/`); the Arch package links it as `/usr/bin/aantekening-mcp`.

**It opens the notes as another computer would.** It finds the notes
folder as the app does — `AANTEKENING_HOME`, else the folder chosen in
the app's settings, else the app's own — or is given it (`--notes`), and
refuses a folder that holds no notes rather than making them there. It
keeps an index of its own among the user's caches, never the app's,
which only one program at a time may hold. Before each call it reads
what changed in the folder, as the app reads what a sync brings, so what
was typed a moment ago is read. A page it makes is written to the folder
before the call answers; the app, watching the folder, reads it as a
page another computer made. Nothing about the folder, its files or the
app changes for it. A second server at once — a second agent — keeps a
temporary index while it runs.

**Five tools, and none of them knows what a summary is:**

* `list_notebooks` — every notebook and its sections, nested, with their
  ids and how many pages each holds;
* `list_pages` — a section's pages, subpages beneath their page;
* `search_notes` — the full-text search the app's own is;
* `read_notes` — a page, or every page of a section (its subsections too)
  or notebook: its text, and pictures of what is seen rather than read
  (below). A long one comes in parts of about 20,000 tokens, pictures
  counted by their pixels, each saying where the next begins — within a
  page, if its pictures fill more than one;
* `create_page` — a page with a title at the end of a section, or as a
  subpage, holding content written in LaTeX: read as a `.tex` file
  brought in is (`LatexText`, `LatexImporter.documentOf`), into one text
  box of headings, lists, tables and typeset formulas.

LaTeX rather than Markdown, because the app reads it already, formulas
and all, and models write it well; a Markdown reader would be a second
way into the same text boxes.

**Printouts are read as the PDF of the page reads them (ADR 52).** Most
notes are printouts — worksheets, scripts, slides — typed and written on,
and what was typed means something only in its blank. The program reads
PDFs with PDFium, as the app does, through `pdfrx_engine`, the part of
the app's PDF library that needs no Flutter, which `dart build cli`
bundles PDFium with. A printout's words and where they stand
(`Printouts.wordsOn`) and what was typed onto it are put together by
`SheetReading`, as for the PDF: the answer in its blank, between ⟦ and ⟧.
A font that gives its characters only a baseline — the unseen text of a
scan read by machine, or of a PDF this app wrote — gives them a height.
The page's text is Markdown, formulas as LaTeX (`PageReader`, from
`PageDigest`).

**What is seen is sent as pictures** (`VisualDrawing`), which agents look
at: a printout with handwriting or drawing over it, drawn by PDFium with
the ink painted over it where it was written; handwriting by itself; a
picture; a printout with no text of its own, a scan. Each is a JPEG at
most 1,568 pixels long — what a model takes without making it smaller,
some 135 dots an inch on A4 — named in the text where it stands
(`[Picture 2: …]`) and given after the page's text. What was typed is
not drawn: it is read, in its place. A printout with nothing written on
it by hand is not drawn either: its text says all of it.

## Consequences

* An agent summarises a notebook by reading it and making a page; the
  page is the person's from then on.
* The program carries PDFium (some 7 MB) beside SQLite.
* A printout in a text box, rather than on the page, is drawn down the
  box as wide as it is, near where the box lays it out; the ink over it
  falls where it was written only as nearly.
* A printout's text is what its PDF says it is: a font that maps its
  characters wrongly reads wrongly (λ as α), in the PDF of the page as
  here; the picture shows them right.
* Ink is drawn as lines whose width follows the pressure, without the
  app's smoothing; a shape's fill is left out.
* A page made shows in the app within the moment the app takes to see a
  change in the folder: at once where the system tells it, within a
  minute where it does not.
* A page is made as one paper, as a `.tex` brought in is, not as sheets:
  made as one sheet, a long text would run off it.
