# Working in this repository

*aantekening* (Dutch: a note) is a note-taking app for Linux, Windows and
Android, in Flutter.

It follows [grondwet](https://github.com/jakobjava/grondwet), the
constitution of all its maker's apps: how they look and behave (`DESIGN.md`,
`DESKTOP.md`, `ANDROID.md`) and how they are built (`BUILDING.md`). Read what
applies before changing how something looks, which key does what, or how the
code is laid out. Where the app does otherwise, and why, is in
[ADR 66](docs/adr/0066-one-look-and-one-set-of-keys-with-every-other-app.md).
How it looks is ahead of grondwet, whose next version is to be written from this
app: ADRs [68](docs/adr/0068-a-look-with-depth-and-movement.md),
[69](docs/adr/0069-source-sans-and-a-page-says-what-it-is-set-in.md),
[70](docs/adr/0070-one-layer-from-space.md),
[71](docs/adr/0071-clean-greys-strong-colours-and-a-page-that-is-a-sheet.md),
[72](docs/adr/0072-what-one-looks-for-is-shown-as-it-looks.md),
[73](docs/adr/0073-boards-of-samples-and-sliders.md),
[74](docs/adr/0074-graph-and-settings-beside-the-page.md),
[75](docs/adr/0075-one-ladder-of-shadows.md),
[76](docs/adr/0076-the-chat-alone-in-a-tab.md),
[77](docs/adr/0077-several-chats-at-work-at-once.md),
[78](docs/adr/0078-what-is-in-hand-has-a-strip-of-its-own.md) and
[79](docs/adr/0079-the-phone-has-the-one-layer-too.md) hold for that.

## Before you change something

* [docs/architecture.md](docs/architecture.md) says what each package is for
  and which may depend on which; [docs/file-format.md](docs/file-format.md)
  is the format of the notes. An older file always opens in a newer app.
* The reasons behind the main choices are in [docs/adr/](docs/adr/). A
  decision that would be asked about later gets one of its own; one it
  replaces stays, and says so in its status.
* The colours, sizes and type are in `app/aantekening/lib/src/look/palette.dart`
  and nowhere else, and rows, headings, fields and buttons in the files
  beside it. Use those rather than drawing another.

## Checking

```bash
dart tool/check.dart              # everything: format, analysis, licences, tests
dart tool/check.dart store app    # only the packages named
```

* A bug first gets a test that shows it, then the repair.
* `AANTEKENING_SCREENS=1 flutter test test/screens_test.dart`, in
  `app/aantekening`, draws every pane into `build/screens`: look at them after
  a change to the look.
* The tests use notes of their own, in memory or in a temporary folder. Never
  run the app or a test on someone's real notes, and put nothing of theirs in
  the repository, in tests and pictures neither.

## Writing

* Comments and documentation are in plain English, whole sentences, 80
  columns. A comment says why, or what a thing is for. Every file starts with
  what it is for.
* The documentation changes in the same commit as the code: what a person
  notices, in [docs/using.md](docs/using.md).
* One step, one commit. Its first line says what is different for the person
  using the app, without a prefix: *The notes read on a phone*.
* Paper is A4.
