# 65. The notes read on a phone

**Status:** accepted 23 December 2026, and on a phone since the 24th: the notes
come to it by Syncthing. Revises ADR 19 on Android's folders, and gives phones
a window of their own beside that of ADR 40. Its double tap is gone, and its
line at the foot is a bar of four words, by ADR 66. How the window is laid out
is by [ADR 79](0079-the-phone-has-the-one-layer-too.md) now, with neither those
words nor the library as a screen of its own

## Context

The app is worked by keys, in a window with room for two pages. A phone
has neither. The person using it has an Android phone now, and wants the
notes on it mostly to read them; they are written at the computer.

Three things stand in the way.

* **The notes are not there.** On Android they are kept in the app's own
  folder, which nothing else can write to. ADR 19 took that to be the
  only way. It is not: an app given Android's "all files access" reads
  and writes shared storage by path.
* **A finger edits.** Dragged on a picture it moves the picture, and in a
  text box it selects text; only on bare paper does it scroll. Everything
  else is behind keys.
* **The pages are wider than a phone.** Of the 231 pages with something
  on them in the person's school notes, half are over 800 units wide, and
  three in ten over 1100; a phone held upright is about 400. 130 have PDF
  pages, 79 have handwriting over something else, and 67 have wide things
  side by side. Only 55 are nothing but text boxes.

## Decision

**One app, with a window for reading.** On Android the app opens a window
of its own (`ReadingShell`) in place of `HomeShell`, over the same store,
library, search and drawing of pages. The look is the chalk look
(ADR 61): white paper, words and no icons, nothing over the page that was
not asked for.

**The phone only reads.** Nothing on a page can be changed, and the app
never writes to the notes folder: not a page, not a file gone missing
written again from the index, not an identity for a folder still empty.
What it keeps — the index, the place on each page — is in its own folder.
So reading can cause no clash and lose no notes, however the folder is
synced.

**The page as it was laid out, not reflowed.** Setting a page again as
one column would pull handwriting off what it was written on, and most
pages have PDFs or things side by side. The page is shown as it is, and
made easy to move about:

* It opens as wide as the screen, but never with more than 800 units
  across it: a wider page runs on to the right.
* One finger scrolls, wherever it lands, and keeps to up and down unless
  it plainly goes sideways. Two fingers zoom.
* A double tap on a text box, picture or PDF page makes that as wide as
  the screen; another goes back.
* A tap opens a link, or an attached file. A long press on a text box or
  a PDF page brings up its words as plain text, to pick from and copy:
  picking them on the page itself would want handles too small for a
  finger at the zoom a page opens at.
* Turned on its side, the phone shows the same place, wider.
* Each page opens again where it was left.

**A line at the foot.** The status line lies at the foot, in reach of a
thumb, and holds words to tap: **library · search · contents**, and the
page's title. It goes as the page is scrolled down and comes back as it is
scrolled up, or the paper is tapped; zooming leaves it as it is. *Contents* lists the page's headings and PDF pages, to jump
to.

**The library is where the app begins** the first time, and after that
the page last read. It is the library of ADR 63 in its narrow form,
history a tap away, its rows tall enough for a finger and its line of
keys gone. Android's back goes to where the person was: from a page
reached by a link to the page with the link, from a page to the library,
and up it.

**Chats are read, and files opened.** A chat kept in the notes (ADR 60)
opens from the library, from the history or from a search, and is read
from its start; it cannot be gone on with, as its agent runs on the
computer. A section's files, and those attached to a page, open in
whatever app the phone opens their kind with: it is handed a copy, so
nothing done to it there reaches the notes.

**The notes come by a sync app.** The notes are in OneDrive, whose own
Android app keeps no folder in step on the phone. Another app does that,
into a folder in shared storage. Syncthing is what is used: open source,
without an account, straight from the computer, which only sends, to the
phone, which only receives (BasicSync, from F-Droid). It does so while both
are on. Syncthing within the app was weighed, and left for later: one app
less to set up, against a much larger one to keep up to date. The app asks once for all files access, and then finds
the folder itself, by the file that marks one as notes. It looks at the folder as it opens, as it comes back to the
front, and each minute, not trusting Android to say what changed. A
picture not yet arrived is shown as an empty frame saying so.

**Installed from the computer,** by `flutter install` or as an APK of the
release, signed with a key of its own so that a new one goes over the
old. Not by Google Play, which asks for a reason for all files access.

## Left out

Writing, drawing, new pages, photos of a board, the plotter, splits, tabs
and talking to an agent, which runs on the computer. Writing would come first as new pages only, which
cannot clash, and would need its own ADR.

## In what order

The window first, as nearly all of it is Dart and is built and tested on
the computer, where `AANTEKENING_READING=1` opens it:

1. The store reading a folder without writing to it, tested by comparing
   the folder before and after.
2. The reading window: gestures, the line at the foot, the library,
   contents, the place kept on each page, chats and files.
3. The Android tools, and the app on the phone: whether it builds, how
   fast a heavy page scrolls, whether PDFs draw, all files access.
4. A key to sign it with, and an APK in the release.

## Consequences

* A second window to keep working, though not a second app: a change to
  how pages are drawn reaches both.
* Small text on a wide page needs a double tap or the phone on its side.
* The notes on the phone are as new as the sync app's last run, and the
  whole folder, 180 MB now, is on it.
* From 2027 Google means to have the makers of apps verified on
  certified phones everywhere. Installing over USB with `adb` is to stay
  possible without it; giving the APK to others may then need it.
