# aantekening

*Aantekening* is Dutch for a note. A note-taking app for Linux, Windows and Android, in the spirit of OneNote:
an endless page to type, write and draw on anywhere — or sheets of ruled,
squared or blank paper, one after another, as in GoodNotes — with real
mathematics and PDFs to annotate.

Every note is a plain file in a folder you choose, so OneDrive, Dropbox or
Syncthing can keep it on all your computers. A local search index keeps
thousands of pages instant.

## Features

- **Pages that run on without end.** Type anywhere, and text boxes form
  around what you type. Draw with a pressure-sensitive pen or highlighter;
  hold the pen still and a stroke becomes the shape it was drawn as, or drag
  out shapes, axes and solids from the Draw tab — their lines whole, dashed
  or dotted, and outlines filled with a colour. Move, resize and rotate
  anything, or pick out handwriting with the lasso.
- **Or pages, as in a paper notebook.** Show any page as sheets of A4 —
  blank, lined, squared, dotted, music staves or Cornell — in the
  middle of the window, and add sheets as the notes grow; a PDF goes a page
  to a sheet. Switch between pages and the endless canvas at any time: the
  notes are cut into sheets and put back together, never moved.
- **Rich text.** Headings, lists, to-dos, tables, code, fonts, colours —
  one of them the inverse of whatever is beneath — and Markdown shortcuts,
  with spell checking in several languages at once.
- **Mathematics in the line.** Type a formula in LaTeX or a simple syntax
  (`sum_(i=1)^n i^2`, `mat(1, 2; 3, 4)`) and it is typeset in its place as
  you write, its source in a strip beneath, or a window of its own once
  it is long.
- **A plotter.** Plot functions typed as formulas are — curves,
  equations, regions, points, sliders, derivatives and integrals — and
  surfaces and solids in 3D, drawn as you type. Put a plot on the page,
  where it stays sharp at any zoom and opens in the plotter again with a
  double click.
- **TikZ pictures.** Draw with TikZ and its libraries — shapes, arrows,
  decorations, patterns, angles, matrices and pgfplots graphs — as
  pictures in the text, resized like photos, their source a right-click
  away.
- **PDFs and pictures.** Insert, drop or paste them to annotate — a
  screenshot is a Ctrl+V away. PDFs stay sharp at any
  zoom, their text is searchable and selected as in a PDF reader, and
  their links open with Ctrl+click.
- **Organised like a notebook.** Notebooks, nested sections, pages and
  subpages, with tabs and split views, a bin with undo, and tags; a
  library that shows the notes, files and chats together as a table of
  contents beside what happened recently, and a graph of it all.
- **Worked from the keyboard.** Modes as in vim — normal, insert, draw
  and select — and a menu a key away that shows what every key does.
  Nothing but the page and a line of the board until something is asked
  for.
- **Fast to navigate.** Ranked full-text search with the matches marked on
  the page. Ctrl+P jumps anywhere; Ctrl+Shift+P runs any command.
- **Safe with your notes.** Files are written whole or not at all. A clash
  between two computers keeps both versions. Daily backups can be restored.
- **PDFs of the notes.** Save a page, section or notebook as a PDF, with
  its sections and pages as bookmarks: sheets a page each, and an endless
  page cut onto paper between lines and drawings, never through them,
  each sheet turned or made smaller as what is on it needs. Its text is
  in it as text, for people and AIs to read — formulas as LaTeX, what was
  typed onto a worksheet in its blanks — and the files the notes hold
  are attached.
- **Open to agents.** `aantekening-mcp`, which comes with the app, lets an
  agent such as Claude Code find, search and read the notes, and make
  pages in them — a summary of a section, say, with plots of its
  functions — that are pages like any other. It can change pages too,
  each change marked as the agent's and always to be undone.
- **A chat with your agents.** Ctrl+J opens a chat in the split beside the
  page with Claude Code or opencode, as installed on the computer — no
  keys kept by the app — which reads the notes, knows which page is open, and writes
  pages into them.
- **Import.** OneNote notebooks (`.onepkg`, `.one`) and Xournal++ documents
  (`.xopp`), with their layout, formatting, handwriting and equations; LaTeX
  documents (`.tex`), or LaTeX pasted in, as text and typeset formulas, with
  TikZ pictures, physics, mhchem and siunitx.
- **Read on a phone.** On Android the app shows the notes, their files and
  the chats kept with them, and never writes to them.
- **Calm to look at.** A dark board round white paper, Libertinus, a few
  colours each with one job, square corners and no animations. The look and
  the keys are those of [grondwet](https://github.com/jakobjava/grondwet),
  the same in every app of its maker.

For how to use it, including shortcuts, formula syntax and connecting an
agent, see [docs/using.md](docs/using.md).

## Getting it

From [the releases](https://github.com/jakobjava/aantekening/releases):

- **Windows:** unzip `aantekening-…-windows-x64.zip` anywhere and start
  `aantekening.exe`.
- **Arch Linux:** `sudo pacman -U aantekening-…-x86_64.pkg.tar.zst`, then
  start it from the menu or with `aantekening`.
- **Other Linux:** unpack `aantekening-…-linux-x64.tar.gz` and start
  `aantekening/aantekening`; it needs GTK 3.
- **Android** (11 or newer, to read the notes on a phone): open
  `aantekening-…-android-arm64.apk` on the phone and allow it to be
  installed. How the notes get there is in
  [docs/using.md](docs/using.md#reading-on-a-phone).

A release is made by pushing a tag of the app's version — `v0.1.0` for
`version: 0.1.0` in `app/aantekening/pubspec.yaml` — which builds these
(`.github/workflows/release.yml`, `packaging/`), with their checksums in
`SHA256SUMS`. Every push to `master` also
builds a Windows copy: open the latest run under the repository's
**Actions** tab and download **aantekening-windows**.

To build it yourself, install the [Flutter SDK](https://docs.flutter.dev/get-started)
(3.47 or newer). The first build downloads SQLite and PDFium, so it needs an
internet connection.

```bash
git clone https://github.com/jakobjava/aantekening.git
cd aantekening
flutter pub get
cd app/aantekening           # the app has to be run from here
flutter run -d linux         # or -d windows, or an Android device
```

Add `--release` for full speed. `flutter build windows --release` makes a
copy to keep in `build\windows\x64\runner\Release`.

On Windows you also need [Visual Studio](https://visualstudio.microsoft.com/downloads/)
2022 or newer with the **Desktop development with C++** workload, and
**Developer Mode** turned on (Settings → System → For developers).
`flutter doctor` says if anything is missing.

## Development

```
packages/aantekening_core          the model and page format (pure Dart)
packages/aantekening_store         the notes folder, SQLite index, search, backups
packages/aantekening_interchange   importing from OneNote, Xournal++ and LaTeX; writing PDFs
packages/aantekening_canvas        the canvas engine
packages/aantekening_math          Simple syntax ⇄ LaTeX, typesetting
packages/aantekening_plot          functions, equations and surfaces, drawn from their formulas
packages/aantekening_spell         spell checking, Hunspell ported to Dart
packages/aantekening_mcp           aantekening-mcp: the notes served to agents
packages/aantekening_agent         the chat's agents: Claude Code and opencode, talked with
app/aantekening                    the app
third_party/desktop_drop           what takes things dropped on the window, patched (see its README)
third_party/flutter_math_fork      the TeX typesetter, patched (see its README)
docs/                              architecture, file format, decisions, roadmap
packaging/                         the icon, the Linux desktop entry, Arch's PKGBUILD
```

The app for Android is signed with a key of its own. The release workflow has
it in the repository's secrets, and checks the app against its certificate;
a computer that has it names it in `app/aantekening/android/key.properties`.
Without it the build is signed with the computer's debug key, and does not go
over an app from the releases.

Every platform's icon is made from `packaging/icon/aantekening.png` by
`python3 tool/app_icons.py`.

How to work in the repository, for people and agents, is in
[AGENTS.md](AGENTS.md). Start with [docs/architecture.md](docs/architecture.md) and
[docs/file-format.md](docs/file-format.md). The reasons behind the main
choices are in [docs/adr/](docs/adr/), and what is not built yet is in
[docs/roadmap.md](docs/roadmap.md).

To check everything — format, analysis, the licences of what the app is
built from, and every test:

```bash
dart tool/check.dart
```

To measure how smoothly, and at what cost, a heavy page scrolls and zooms
— the time each frame takes and the processor time spent, thread by thread
— build the benchmark in profile mode and run it on the desktop to measure.
It makes up its page, or uses the heaviest page of a OneNote package named
by `AANTEKENING_BENCH_NOTES`, shown as pages with
`AANTEKENING_BENCH_LAYOUT=pages`; nothing is read from or written to the
notes:

```bash
cd app/aantekening
flutter build linux --profile -t benchmark/canvas_benchmark.dart
build/linux/x64/profile/bundle/aantekening
```

To measure the rest of what a person feels — starting the app, opening a
heavy page, writing with the pen, typing, selecting, searching, going
about the notebooks and changing them — on made-up notes of two thousand
pages, kept in a temporary folder, build and run the app benchmark the
same way. It opens the app's window several times and works it by the
keys, the mouse and the pen, so leave the computer alone meanwhile, plugged
in. It ends with a table, and keeps every number in a file it names;
`AANTEKENING_BENCH_SIZE=large` measures on ten thousand pages, and
`AANTEKENING_BENCH_ONLY=typing` only what its name holds:

```bash
cd app/aantekening
flutter build linux --profile -t benchmark/app_benchmark.dart
AANTEKENING_BENCH_JSON=before.json build/linux/x64/profile/bundle/aantekening
dart benchmark/compare.dart before.json after.json
```

The last line sets two runs side by side, and marks what got slower or
faster by more than the runs differ by themselves.

## What it fetches

The app has no account, and sends no reports of itself. It uses the network
for these, and nothing else:

| What | From | When |
|---|---|---|
| spelling dictionaries | `raw.githubusercontent.com/wooorm/dictionaries` | a language is chosen for the first time |
| a picture dragged out of a browser | the address it was dragged from | it is let go on a page |

A chat is with an agent installed on the computer, Claude Code or opencode,
which the app starts and which uses the network itself, under its own terms.
A link opens in the browser. A sync app of your own choosing carries the
notes between computers; this app only reads and writes the folder.

Building the app fetches SQLite and PDFium, already built.

## Licences

aantekening is under either the [MIT License](LICENSE-MIT) or the
[Apache License 2.0](LICENSE-APACHE), whichever you choose; but for the
files `aantekening_spell` ports from Hunspell, which keep Hunspell's licence
(below). Anything you contribute is under both, as the app is.

The icons beside things in lists are from the
[Papirus icon theme](https://github.com/PapirusDevelopmentTeam/papirus-icon-theme),
under the [GPL-3.0](app/aantekening/assets/papirus/LICENSE). On Linux the app
takes them from the system. The packages for Android and Windows bring them
along, and are therefore, each as a whole, passed on under the GPL-3.0; the
code in this repository is not.

Built on Flutter and Dart (BSD-3), SQLite (public domain), `sqlite3.dart`,
Riverpod, `pdfrx` and `pdfrx_engine`, `flutter_svg`, `archive`, `image` and
`xml` (MIT), `flutter_math_fork`
(MIT/Apache-2.0), PDFium (BSD-3/Apache-2.0), and `file_selector`, `http`,
`path`, `crypto`, `path_provider` and `url_launcher` (BSD-3), and
`desktop_drop` (Apache-2.0). The fonts it
brings — Libertinus, IBM Plex, Carlito, and Inconsolata set to Consolas's
measure — are
under the SIL Open Font Licence.

`aantekening_spell` is largely a port of [Hunspell](https://hunspell.github.io)
1.7.3, and those files are under Hunspell's licence (MPL 1.1, GPL 2 or
LGPL 2.1; see its `LICENSE`). Spelling dictionaries are not part of the app.
They are downloaded from [wooorm/dictionaries](https://github.com/wooorm/dictionaries)
when a language is first chosen, each with its own licence saved beside it.
