# Roadmap

What the groundwork deliberately leaves for later, and why it is safe to leave.

## Not yet built

### The window for reading, on a phone

Built, on a phone, and in the releases (ADR 65). Left: how smoothly a heavy
page scrolls there.

### Commands without the window
grondwet asks that an agent can do whatever the app can, by the same names
and with no window open. `aantekening-mcp` finds, reads, writes and changes
pages, but has none of the commands on notebooks, sheets or files.

### Functions still too long
Some functions are past grondwet's 150 lines: the TikZ axis and styles,
mhchem, a page drawn for a PDF, the window's commands, the solids of a plot,
and Hunspell's, which are kept as they were written. To be split as they are
next worked on.

### Touch editing on phones
Not reached now that a phone only reads (ADR 65); kept for when it writes.
Text boxes are edited with the platform keyboard and IME on Android as on the
desktop, but the touch conventions are not all there yet: no selection handles
or long-press menu, and a finger dragged across a text box selects text rather
than scrolling the page. Two fingers pan and zoom anywhere.

### Pasting from other apps on Android
Not reached either, for the same reason.
Screenshots and files copied in other programs are pasted on Linux and
Windows, read by the runner (ADR 48); on Android only text is, until its
runner reads the clipboard's content URIs too. On a touch screen the
right-click menu is not yet opened by a long press.

### Formulas edited as typeset maths
A formula being edited shows its source, with the typeset result previewed
beneath it; everywhere else it is typeset. Editing directly in the typeset
form, as OneNote's "professional" mode does, is a structured editor of its own
and would build on the same runs.

### Handwriting recognition
`InkElement.writeSearchText` is intentionally empty. Nothing is recognised
ahead of time, so handwriting is not searchable and nothing pretends
otherwise; in a PDF of the notes it is a picture, which a model that can see
reads.

### Semantic search
Not built. The table the first schema set aside for it went, unfilled, with
the AI (ADR 53). It would come back with an embedding model run on the
computer, a job keeping the embeddings in step with edits, and semantic hits
blended with full-text ones.

### The notes read by agents, further
`aantekening-mcp` (ADR 54) reads the notes, printouts and handwriting
with them, and makes pages. It does not yet
* draw typed text onto its pictures, so text typed onto a drawing — the
  labels of a scale — is read in order but not seen where it stands;
* recognise handwriting as text: an agent reads it off the pictures;
* make a page as sheets, or change handwriting — it can hide a whole
  drawing, never a stroke of it;
* show what it hid as struck-through text where it was: the overlay
  marks the place, and the list of changes says what it was (ADR 59);
* place a plot where the text refers to it: plots go beside the text.

### The chat, further
The chat (ADR 58) talks with Claude Code and opencode, its chats kept
with the notes and opened in the agent's own app (ADR 60). It does not
yet
* talk with other agents: one that speaks the Agent Client Protocol —
  Gemini CLI, Codex through its adapter — is one more `AgentKind`;
* take pictures or files dropped on it, or a selection on the page;
* show what the agent is given as marks above the line asked in, to be
  taken away, or have other pages and sections added;
* let the agent, model and effort be chosen as one control, searched as
  it is typed, with favourites, presets and a notebook's own default;
* read back opencode's own record of a chat continued in it with
  certainty: its export is read as far as it is understood, and was not
  yet checked against a long conversation there.

### Files of sections, further
Files are kept beside the pages (ADR 60). Not yet:
* a file made from pages changed since is not marked so, nor asked for
  again from its chat;
* a file attached to a page cannot be moved among its section's files;
* an export of a notebook leaves its chats out, and a file brings only
  what it holds now, not what it held before.

### Smaller gaps
* Pictures inside a text box grow no wider than the box, as a table's
  columns do; a box of fixed width does not widen for them.
* Tables have no merged cells, and rows take the height of their text, not
  one dragged to. Cells pasted into a cell go into it as lines, rather than
  filling the cells beside it.
* Tabs keep each page's view, but not its undo history: going to another
  page, in a tab or not, starts that page's history afresh.
* Colours picked with the colour picker are remembered for the session only.
* Pages changed on two computers before either has written to the notes
  folder are kept as two pages, not merged (ADR 19); a notebook or section
  renamed on both keeps the name written last.
* OneNote files in the format OneNote keeps notebooks in online (the
  FSSHTTP packaging) are recognised but not read; a notebook exported from
  OneNote on a computer, as a `.onepkg`, is. OneNote's handwriting inside a
  line of text is placed where its outline begins rather than in the line,
  and audio recordings come over as attached files (ADR 20).
* Superscript and subscript show as the typeface draws them; a typeface
  without its own raised figures shows them on the line.
* Settings choose the notes folder on the desktop; on Android it is found in
  the phone's storage, and only read (ADR 65).
* Pages and sections move and copy by cut, copy and paste; they cannot yet be
  dragged from one column of the picker to another.
* The graph shows how notes nest, not how they refer to one another: pages
  have no links between them yet. Its layout compares every dot with every
  other, comfortable for a thousand or so pages; a Barnes–Hut quadtree would
  take it further.
* Tags are not found by the search line, nor printed in a PDF of the
  notes; the timeline lists pages, not the notebooks and sections made
  (ADR 55).
* The plotter's sliders go from −10 to 10, and parametric curves and
  surfaces from 0 to 2π, with no way yet to set another range. In space
  nothing is traced, and curves and points are drawn over surfaces even
  where they pass behind them. Crossings are found between curves of x
  only. A plot in a PDF is a picture drawn at its resolution, not paths
  (ADR 56). Vectors are drawn from the origin only and unlabelled;
  determinants and inverses are worked out up to 4×4, and a matrix is
  drawn as a map only when it is as large as the plot has dimensions
  (ADR 57).
* The modes' keys are fixed; only commands' shortcuts can be changed in the
  settings.
* Touch has no way of its own to the menu yet, beyond a long press.
* Trackpad scrolling on Linux is scaled back to finger distance from what GTK
  reports (see `trackpadPanScale`); there is no setting to make it faster or
  slower yet.
* The text box editor does not yet describe itself to screen readers; a stock
  text field would have, and it needs adding by hand (see ADR 8).
* Spelling is checked in text boxes but not yet in page titles. Every chosen
  language is checked at once; the language of a paragraph is not detected,
  and there is no grammar checking. A word added to the dictionary cannot yet
  be taken out again from the app.

## Planned, in rough order

1. **The layout.** ADR 66 and ADR 68 gave the app the look and the keys of
   every other app, but kept where things are: what floats still floats, moved and sized by
   hand. The chat is a pane in the split (ADR 62), and the library a look
   round the notes, files and chats in a tab (ADR 63). Next, as the
   concept drew it: the library's contents standing beside the page, for
   whoever wants them there; the chat set as a conversation, its work shown
   as it goes; and the library marking a page an agent changed and no one has
   looked at since, which needs an index of such changes first.

2. **Move the database onto an isolate.** Every repository method is already
   `Future`-returning for exactly this, so it is an internal change. Worth doing
   before workspaces get large, not before.
3. **Touch editing and the Android build.**
4. **More importers and exporters.** OneNote, Xournal++ and this app's own
   exports are read (ADR 20), and pages are saved as PDFs (ADR 46);
   Evernote's `.enex`, OneNote's online format, and Markdown export sit on
   the same `NotesImporter` and drafts. A PDF's text could be made
   searchable, and its printouts kept as they were.
5. **Merging edits.** The notes folder already keeps every computer's notes
   in step through a sync service, keeping both versions of a page changed
   on two at once (ADR 19). Merging such edits element by element is what is
   left; pages are revision-numbered documents with ULID identifiers, the
   shape that needs.

## Deliberately out of scope

* A hosted account, a server, or telemetry.
* Real-time collaborative editing (see merging edits, above).
* A plugin system, until the internal boundaries have stopped moving.
