# 67. Papirus icons beside things in lists

**Status:** superseded by ADR 68 a day later: an icon stays beside each thing
in a list, drawn by the app itself. Accepted 25 December 2026. Revised ADR 61's *words, not icons*,
for lists alone; ADR 24's own icons stay gone

## Context

ADR 61 took every icon out: a row said in words what it was. Grondwet, which
the app follows since ADR 66, has icons in one place: Papirus-Dark, in
colour, beside the name of a thing in a list. A list there mixes things of
several kinds — the library has notebooks, sections, pages, files and chats
under each other — and colour and shape tell them apart before a word is
read. It is the set the person's desktop and file manager show the same
files with.

Papirus is under the GPL-3.0, and the app's own code under MIT or
Apache-2.0.

## Decision

**An icon where a list shows things:** the picker's columns, the library's
contents and its recent list, *Go to*, what a search finds, the chats kept,
the bin, and the same lists on a phone. A notebook is `folder-notes`, a
section `folder`, a page `text-x-generic`, a chat `internet-chat`, and a file
goes by its extension, or else by its kind (`look/thing.dart`).

**Nowhere else.** Headings, buttons, the menu, the commands, the status line
and the phone's bar are words, as they were. A command is found by its name
and its key, and an icon for each would be a second alphabet to learn.

**In a column of their own.** An icon is 22 in a row and the name begins 34
from where it does; 42 beside two lines; 24 and 40 for a finger. A thing
without an icon keeps the place.

**On Linux, the system's.** They are read by name from the Papirus-Dark theme
installed, where the desktop's standard says themes lie. Without it the lists
have no icons and no column for them; the Arch package names the theme as
something to add.

**On Android and Windows, the app's.** Neither has such a theme, so the
sixteen that are used are in `app/aantekening/assets/papirus`, unchanged,
with the GPL's text, and go into those two packages alone (`platforms:` in
`pubspec.yaml`).

## Consequences

* The packages for Android and Windows are, as a whole, passed on under the
  GPL-3.0. The code stays under MIT or Apache-2.0, and so do the Linux
  packages, which hold none of the icons. The app says so where it says what
  it is made with: in the settings under **About**, and on the phone at the
  foot of the notebooks.
* Taking the icons out again is taking out `look/thing_icons.dart` and what
  uses it; the packages are then under the app's own licences again.
* `flutter_svg` draws them. It was among what the app is built from already.
* A new kind of file with an icon of its own is a line in `Thing`, and its
  drawing in `assets/papirus`.
