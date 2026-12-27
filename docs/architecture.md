# Architecture

## Shape of the system

`aantekening` is a pub workspace: one Flutter application over seven Dart
packages, and beside it one command-line program, `aantekening-mcp`, over
three of them. Dependencies point in one direction only.

```
                 app/aantekening             Flutter app: shell, modes, editor
                         │                          _mcp   aantekening-mcp
     ┌─────┬─────┬───────┼──────────┬──────────┐    │      (command line)
     │     ▼     │       │          │          │    │
     │   _plot ──┼──────►│          │          │    │
     ▼     │     │       ▼          ▼          ▼    │
 _canvas ◄─┘     │     _math     _spell   _interchange   feature
     │           ▼       │                     │          packages
     │        _store ◄───┼─────────────────────┼────┘
     └───────────┴───┬───┴─────────────────────┘
                     ▼
                  _core                     pure Dart: model + page format
```

* **`aantekening_core`** — pure Dart, no Flutter. The page document, the element
  hierarchy, ink, rich text, the organisational tree, geometry and identifiers,
  links to notes, pages taken apart for machines to read (`PageDigest`),
  pages laid out on paper to be printed (`PrintLayout`, ADR 46), and the
  files the notes folder and its exports are made of (`EntityFile`).
  It runs anywhere: in the UI, in the store, in a background isolate, in tests,
  and in any future command-line importer.
* **`aantekening_store`** — the notes folder (a file for each notebook,
  section and page, ADR 19, and for each file of a section and chat, ADR
  60) and the SQLite index beside it that keeps them in step both ways;
  full-text search, the content-addressed asset store, the bin, backups
  and exports, and the tags pages are given.
* **`aantekening_interchange`** — pure Dart: reading notes kept by other
  programs into drafts the store keeps whole (ADR 20), needing nothing of
  the store itself. OneNote's `.onepkg` cabinets (LZX), its revision store
  and object model, OfficeMath as LaTeX; Xournal++ documents; this app's
  own exports. And writing PDFs (`PdfWriter`).
* **`aantekening_canvas`** — the infinite canvas, running right and down from
  a page's top-left corner: viewport, spatial index, ink capture and the
  painted layers; and the same page folded into sheets on a desk, as pages
  (ADR 32). Knows nothing about maths or PDFs.
* **`aantekening_math`** — linear-input parsing and LaTeX rendering.
* **`aantekening_plot`** — functions plotted (ADR 56): formulas read
  from their LaTeX and compiled into programs worked out over many values
  at once, derivatives worked out by rule, vectors and matrices compiled
  into formulas of their numbers (ADR 57), curves sampled to the pixel,
  equations traced, surfaces and solids built in space, and the views
  that show them in the plane and in space — and a plot painted onto any
  canvas, for the page, a printout or a picture. Depends on `_core`,
  `_math` and `_canvas`.
* **`aantekening_mcp`** — pure Dart: `aantekening-mcp`, the notes served
  to agents over the Model Context Protocol (ADR 54), and the tools it
  serves: listing, searching and reading the notes — printouts read with
  PDFium (`pdfrx_engine`) and drawn with the ink over them — making a
  page, changing one as an agent's change that can be undone
  (`edit_page`, ADR 59), and adding a file to a section (`add_file`, ADR
  60); started for a chat of the app's, it tells the app what the agent
  did there (`ChatTrace`). Several at once take turns at writing
  (`WritingTurns`, ADR 77).
* **`aantekening_agent`** — pure Dart: a conversation with an agent on
  this computer, run as a program of its own (ADR 58) — over the Agent
  Client Protocol (opencode), or Claude Code's stream of JSON — told as
  events and folded into a transcript; and an agent's own record of a
  conversation read back, for a chat that went on in its own app (ADR
  60). Depends on nothing else here.
* **`aantekening_spell`** — pure Dart: Hunspell's checking and suggesting,
  ported, and a checker that runs it in an isolate of its own (ADR 12). It
  depends on nothing else here.
* **`app/aantekening`** — the window, navigation, and the wiring between them:
  `look/` the visual language (ADRs 68 to 76: `palette.dart` has every colour,
  size, style of type and length of a movement, `tones.dart` the job each colour
  does, `here.dart` the colour of where one is, which is the notebook's,
  `thing_icons.dart` the icons beside things in lists, and the rest what every
  part is made of: headings, rows and how they move, fields, tabs, buttons,
  drop-downs, panels and dialogs), `commands/` every command with a shortcut,
  the keys that run them and those of typing in a field, `modes/` the modes, their layers of keys and the catching of keys ahead
  of the focus, so none typed fast is lost (ADR 40), `layer/` the one layer that
  Space opens beside the bar, what shows in it, pages as pictures side by side,
  boards of samples and sliders, and where the page goes meanwhile (ADRs 70, 72
  and 73), `search/` Find, for pages, sections, files, chats and commands,
  `shell/` the status line, the picker, the tabs, the split window and the frame
  of what stands beside the page (ADR 74), `graph/` the graph and `settings/` the
  settings, which stand there, `chat/` the chats, each with an agent of its own
  and at work whether in view or not (ADR 77), `library/` what the notebooks hold and what
  happened to it, `timeline/` the pages written lately, their calendar, the
  history and the tags (ADR 55), and `plotter/` the plotter (ADR 56).

The reason for the split is not tidiness. `_core` having no Flutter dependency
is what lets the model be tested exhaustively and moved onto an isolate. The
canvas not depending on `_math` or a PDF engine is what lets it stay a
general-purpose surface while the app decides what an element looks like.

A widget whose state does a great deal — the text box, the page editor,
the canvas — is one library of several files, each one concern of it, as an
extension on the state (ADR 34).

## Data flow for one keystroke

1. The editor mutates its `CanvasController`, producing a **new**
   `PageDocument` — documents are immutable, so an edit is a reference swap.
2. The controller rebuilds its spatial index and tells what shows the page
   its contents changed; moving the view it reports apart (ADR 21).
3. Only the affected painted layer repaints; the element widgets are untouched.
4. A debounced timer fires ~700 ms later and calls `PageRepository.saveDocument`.
5. That one transaction writes the body, the page row, the FTS entry and the
   asset links — and, by trigger, puts the page in the notes folder's
   outbox. The index can never describe a page that is not on disk.
6. Once the page has been still a moment, `FolderMirror.flush` writes the
   page's file to the notes folder, whole or not at all, and takes it out of
   the outbox. A crash between 5 and 6 leaves it in the outbox, and it is
   written the next time the app starts.

## The notes for other programs

The app has no AI of its own (ADR 53); what reads the notes is outside it,
and the chat (ADR 58) is a conversation with an agent outside it too.
Three ways out are built:

* **A PDF of the notes** carries their text as text, beside the picture of
  each sheet (ADR 52): in reading order, formulas as LaTeX, what was typed
  onto a printout where it was typed, and the files the notes hold
  attached. Any program, or any model, that reads PDFs reads the notes.
* **`aantekening_core`, `_store` and `_interchange` need no Flutter.** A
  program on the command line opens the notes folder and its index as the
  app does — reading while the app writes, as the index is kept in
  write-ahead mode — and takes pages apart for a machine to read with
  `PageDigest`. Links to notes are `aantekening://` addresses (`NoteLink`),
  which the app opens.
* **`aantekening-mcp`** is such a program (ADR 54). It opens the notes
  folder with an index of its own, as another computer sharing the
  folder would, reads what changed in it before each call, and writes a
  page it makes to the folder, where the app reads it as it reads a sync.
* **The app is the bridge between the notes, what is brought to them,
  and the agents** (ADR 60): a section's files and the chats are kept in
  the notes folder with the pages, each link between them recorded as it
  is made — the chat a file was made in, the notes a chat read and made —
  and a chat can go on in the agent's own app and come back whole.
* **What agents change can always be undone** (ADR 59), by the page's
  own data: an agent's change only adds runs, paragraphs and elements
  and marks others hidden, each mark naming the change. What is shown is
  worked out from the marks and the changes switched off, in
  `aantekening_core` (`AgentLayer`, `MarkedText`); the editor edits what
  is shown, and its edits are carried into the marked text when the page
  is written (`PageDocument.settled`), by one diff that keeps hidden text
  where it was.

## Where speed comes from

Speed here is structural rather than the result of micro-optimisation:

| Concern | Decision |
| --- | --- |
| Opening a notebook | Page metadata and page bodies are separate tables, so listing never touches multi-megabyte blobs. |
| Painting a large page | A uniform-grid `SpatialIndex` makes paint cost track what is visible, not how much the page holds. |
| Scrolling and zooming | The page's layers are laid out in page units and shown through one transform; moving the view changes the transform, building and painting nothing (ADR 21). |
| Drawing handwriting | A pressure-varying stroke is one filled outline, recorded once per element. Ink is kept as tiles of pixels, drawn again only when the ink on them or the zoom changes, so a frame of a scroll draws a picture per tile rather than every stroke; the page moves by whole device pixels, so the tiles look as the strokes do (ADR 30). |
| A page shown as pages | The same layers seen through a fold: elements are placed a sheet's gaps further down, and a narrower sheet's across to the middle under the widest, ink drawn sheet by sheet, and a template's lines worked out once for a size of sheet and drawn in one call per sheet in view; it costs what one paper does (ADR 32). |
| Handing a frame to the screen | On Linux, an opaque pixel is laid under every frame, so GTK copies none of the window into the graphics card to blend the frame over, and the window is said to be opaque, so the desktop draws nothing behind it (ADR 45). |
| Every frame | The canvas is a repaint boundary, so the page built again as the view moves on repaints nothing around it; a screen reader is told where the page's parts are once the view rests. |
| PDF pages | Drawn from pictures shared by every view of them, never blank once drawn: a new zoom sharpens the page from the nearest picture there is; a page is drawn whole at most 2048 pixels wide, and in tiles about the view beyond. |
| Ink latency | The stroke in progress lives in its own layer; a new sample repaints only that. |
| Handwriting volume | Samples are one flat `Float32List`; consecutive strokes join one element. |
| Search | FTS5 with `bm25` ranking, keyed by `pages.rowid` so re-indexing is a primary-key delete plus insert. |
| Reordering | Sibling order is a `REAL` fractional index, so a drag writes one row. |
| Repeat queries | Prepared statements are cached on the connection. |
| Saving handwriting | Each element's JSON is kept with it, so a save writes out only what changed, and handwriting's numbers are written without a general encoder; pages are gzipped at a level four times as fast as the default. |
| Opening and saving a long page | Past 128 KiB, a page is decompressed and parsed, compressed and written to the notes folder on an isolate of its own, so the window never waits on it. |
| An idle laptop | Nothing wakes the app while nothing happens: the notes folder is written when something is queued, not polled, and the caret stops blinking after ten seconds. |
| Save latency | WAL journalling, so reads proceed while a save is in flight. |

## Concurrency

Every repository method is `async` even though `sqlite3` is synchronous. The API
is shaped now for the isolate-backed connection it will get later, so that move
will not be a breaking change. See `docs/roadmap.md`. Meanwhile the work on a
long page that needs no database — parsing it, compressing it — already runs on
an isolate of its own (`away`), and saves are queued so that one finishing
early never lands after a later one.

## Platforms

Linux, Windows and Android share all Dart code. The only platform-specific
pieces are the notes folder and the index beside the app, the directory for the preferences
and spelling dictionaries (`path_provider`), and the SQLite and
PDFium libraries, which `package:sqlite3` and `pdfrx` fetch prebuilt for each
platform as the app is built — SQLite with FTS5. Nothing in the codebase
branches on platform, except the window Android opens (below), the trackpad scaling Linux needs (see
`trackpadPanScale`), the aiming of scrolling and trackpad gestures at the
pointer that GTK's reporting needs (see `TrackpadAim`, applied by the app's
binding before an event is routed) and what the Linux window is asked: its
name, and to be marked when an agent is done (`DesktopWindow`,
`window_channel.cc`).

On Android the app opens a window for reading (ADR 65), `ReadingShell` in
`lib/src/reading/`, in place of `HomeShell`; `AANTEKENING_READING=1` opens it
on a computer, `readingProvider` saying which it is. The store is then opened
with `reading: true`, which writes nothing to the notes folder and keeps an
index of its own; the canvas is given a `CanvasReading`, under which fingers
scroll and zoom the page and never touch what is on it; and where the person
is, what they read and what the layer over it shows, is a list,
`readingPlacesProvider`, that Android's back goes back through. `ReadingFrame`
has the bar, the sheet and the layer between them (ADR 79), drawn by what the
desktop's `LayerFrame` draws them by, `look/frame.dart`. What only the phone's system can do — leave to read its files, and
opening one in another app — is in `MainActivity.kt`, called through
`phone.dart`.

## Testing

Each package carries its own suite; there is no mocking of SQLite — the store
tests run against a real in-memory database, including FTS5. The maths package
additionally parses every expression it generates with the actual TeX renderer,
so a translation that merely looks plausible cannot pass; the app does the same
for every structure and symbol on the Math tab and every example on the cheat
sheet. The spell checker was held to libhunspell's own verdicts on a large word
list in each language, and its tests keep small dictionaries whose verdicts are
Hunspell's.

Beyond the examples, the tests try many ways things go:

* **Two computers sharing a notes folder** (`store/test/sync_simulation_test`)
  write, add, rename, delete, delete for good, put back and crash in every
  order, writing to and reading from the folder at random moments; however it
  goes, both end with the same notes, and the last words each wrote on each
  page are in them.
* **Fuzzers** feed every importer (`interchange/test/fuzz_test`) and the page
  format (`core/test/page_format_fuzz_test`) damaged files — bits flipped, cut
  short, values of every type swapped in — which must be refused or read whole,
  and soon: never a hang, never memory without end.
* **A layout sweep** (`app/test/layout_sweep_test`) opens everything that
  floats in windows from a wide screen to a small phone, words at their size
  and larger, as Linux and as Android; nothing may overflow.
* **Pictures** of each pane, and of a page of everything, are drawn in the
  app's typefaces with `AANTEKENING_SCREENS=1 flutter test
  test/screens_test.dart`, into `build/screens`, to be looked at.

`dart tool/check.dart` runs it all as CI does — format, analysis with infos
fatal, the licences of what the app is built from (`tool/licences.dart`),
every package's tests — `--coverage` saying how much of each package
the tests reach, and `--deep` running the fuzzers and the simulation tens of
thousands of times, as CI does nightly. `store/benchmark/store_benchmark.dart`
times the store over thousands of pages, and how long the window waits on it;
`app/benchmark/canvas_benchmark.dart` the frames of a heavy page; and
`app/benchmark/app_benchmark.dart` the whole app on notes of thousands of
pages, worked by the keys, the mouse and the pen as a person works it —
starting, opening pages, writing, typing, selecting, searching — each run
kept in a file that `app/benchmark/compare.dart` sets beside another.
