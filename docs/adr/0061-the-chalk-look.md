# 61. The chalk look

**Status:** superseded by ADR 68, but for the page: it stays white, and its
text Libertinus Sans. It superseded ADR 40's glass, accent and motion, and
ADR 24's icons; the layout of ADR 40 is left to a later ADR. Its colours and
measures, and where the status line lies, revised by ADR 66: what they are is
now written down for every app at once. Things in lists have an icon again
by ADR 67

## Context

The app does not look like the desktop it runs on. The person using it
works in sway, set up as "chalk": a dark board, a few colours each with
one job, Libertinus for every word, square corners, nothing that moves or
glows. Next to it the app is a different world: frosted glass with a
sheen and a lit rim (ADR 40), rounded corners, panes that settle in with
a little give, a grain over the window, an accent and colour pairs to
choose from, light and dark, IBM Plex Sans, and an icon beside most words
(ADR 24).

A concept of the app in the chalk look was drawn and liked: the bar, the
menu, the picker, a split window, and since then the chat, a library of
the notes and a finished answer, all on the same board around white
paper. The page stays white (decided with the concept): the look is the
frame, not the notes.

Most of the look is already kept in one place. `Tones` mixes every colour
of the frame from a base and a text colour; `Corners` holds three radii;
`Glass` has a switch for solid; `Motion` can be made still. Other parts
are spread out: the modes' colours are written into `EditorMode`, an
agent's marks and the jump labels have colours of their own, eleven files
draw icons, and the type of each widget was sized for Plex.

The notes are already kept apart from the frame: a text box with no
typeface of its own is set in the platform's (`RichTextStyles.paperType`),
never the interface's. On Linux that is Roboto, or the first of Ubuntu,
Cantarell, DejaVu Sans, Liberation Sans and Arial, or else whatever
fontconfig gives for `sans-serif`. The person's computer has none of the
six, and their fontconfig gives Libertinus Sans, so their notes are set
in Libertinus by chance. On another computer the same page is set in
another face, its lines break elsewhere, and what was typed into the
blanks of worksheets (775 boxes in the person's school notes) moves off
them. A PDF of the page is set in whatever the computer saving it had.

## Decision

**One look.** The app has one appearance, the chalk look, and nothing in
it to choose but its size. Light mode, the colour pairs and their
presets, the accent, the interface typeface, glass or solid, grain and
the speed of motion go, with their settings; their stored preferences are
read no more and left alone. **Settings → Appearance** keeps the size.

**The palette, a job for each colour.** The frame is drawn in these and
nothing else (`Chalk`; `Tones` now names the role each plays, mixing
nothing). They are the sway
config's, with the jobs basis gives them (`basis-core/src/theme.rs`), so
the app and the desktop are one board:

| Name | Colour | Its job |
|---|---|---|
| board | `#1d1f1e` | what the frame is drawn on: the bar, menus, the picker, the chat |
| raised | chalk at 8 % over the board (`#2a2d2b`) | the cursor's row, the line typed into, a message of the person's |
| rule | `#4a4c48` | hairline rules: under a heading, along the top of the bar, between parts |
| dim | `#8a8a84` | headings, dates, counts, other tabs, what is said about something |
| chalk | `#c8c6be` | text; normal mode |
| bright | `#e6e4dc` | what has the focus, is picked, is today; titles |
| red | `#c9705f` | errors; removed by an agent; stop |
| yellow | `#d4b86a` | select mode; keys pending; to look at; an agent at work |
| green | `#8fae7e` | insert mode; added by an agent |
| blue | `#7f9fb8` | places: notebooks, the menu's layers, the library |
| teal | `#7fa8a2` | links, tags |
| pink | `#b08aa8` | draw mode |

The modes take theirs: insert green, select yellow, draw pink, normal
none but the chalk (they were blue, violet and orange). The status line
names the mode in small capitals of its colour, where a dot of it was, and
numbers the tabs i, ii, iii as basis numbers workspaces: the one showing
bright and semibold, the one beside it chalk, the rest dim. On the page the
ring round what the keys moved to and the labels to jump by take the
mode's colour made dark enough for paper (`EditorMode.paperColour`). What lies on the
paper takes the same colours made dark enough to read on white: ink
`#1d1f1e`, what is said about it `#6f6f69`, blue `#3f6685`, added
`#4f7a3f`, removed `#b4513f`, and yellow as a highlighter, let through.
What is picked on the page is ringed in ink, square, its handles small
white squares in ink. The colours of ink, highlighters and plots stay the
person's.

**Libertinus Serif, set as basis sets it** (`Lettering`). The frame is set in
Libertinus Serif (regular, italic, semibold, semibold italic), bundled
under the SIL Open Font License, as Plex was; bold is the semibold. Its
styles are basis's, at the same sizes, so a heading in the app and one on
the board are the same heading:

| Style | Size, row | Set |
|---|---|---|
| running text | 18, a row of 27 | old-style figures (`onum`) |
| secondary | 15, a row of 21 | what is said about a row, a label in the bar |
| heading | 18 | all in small caps (`smcp`, `c2sc`), letterspaced 0.1 em, dim, over a rule; what it says aside right, secondary, italic, dim |
| chapter | 18, semibold | a notebook in a list, the focused tab |
| the line typed into | 24 | lining figures |

Figures are lining and of one width (`lnum`, `tnum`) wherever numbers are
read and compared: a time, a count, a percentage, the zoom. Keys are named
in the serif, as basis's `?` names them, not in a mono, and with no cap
drawn round them; a key that opens a layer of the menu is blue, as a
place. Libertinus Mono is
bundled only for what is typed as code — a formula's LaTeX, TikZ — where
characters must line up. Libertinus is smaller for its size than Plex, so
every size of the frame is set again, and the rows, panes and columns
sized for Plex with them.

**The notes in Libertinus Sans, bundled.** A text box with no typeface of
its own is set in Libertinus Sans (regular, italic, bold), which the app
now carries, rather than in whatever the computer has
(`Typefaces.pageDefault`, replacing `paperType`'s platform face). On the
person's computer no page moves by a pixel: it is the face fontconfig
gave them, the same files. On any other it is now the same face, so a
page, and a PDF saved from it, looks alike everywhere. The frame is the
serif and the paper the sans, of one family. Plex stays bundled, for
text that names it.

**Square, flat and still.** Corners are square throughout (`Corners`
goes). What floats is solid board with a rule round it (`Panel`,
`PanelDialog`): no
blur, wash, sheen, rim, shadow or grain (`Glass`, `GlassArriving`,
`_LiquidEdge`, `Grain` go). A note set apart is set off by a hairline, its
words in its colour, not a bar down its side (`Callout`). The scrollbars
are thin, square and dim. Things appear and go at once: nothing settles,
fades or glides (`Motion`, `FloatingIn`, `FocusGlide`,
`FadingPageTransitions` go), and the focus is shown where it is: the ring
round what the keys moved to is there at once and gone at once, a moment
later (`FocusRing`). What is picked in a list is raised and bright, with
no drop of an accent beside it (`Drop` goes; a tab of a view is bright or
dim, `ViewTab`). Light or dark, and its key Ctrl+Shift+D, go with light
mode.

**Words, not icons.** Every icon goes, with ADR 24's icon beside each
word: a row, a button, a menu's entry says what it is in words, a
kind in small caps where kinds are listed side by side (*page*, *file*,
*chat*). Marks that were drawn — a tick, a cross, a chevron, a key cap —
are characters of the type: ✓, ×, ›, and a key's name in the mono. What
shows what it gives stays a picture, as it is not an icon: a colour's
swatch, a shape's tile, a pen's width, a structure in the gallery.

**The status line is a bar.** It lies along the top or the foot of the
window as basis's bar lies along the screen: the whole width, flush with
the edge, a hairline rule between it and the page. The page is laid out
beside it, no longer scrolling under it, and what floats over the page —
the chat, the search line — keeps to the page's side of it.

**The rest of the layout stays, for now.** Everything else keeps its place
and how it is called: the floating panes, moved and sized by hand; the
picker's three columns; the guide in the middle of the window. Only how
they look changes. Where they go — the bar along
the foot, panes that tile, a page, a chat or the library in each — is the
next ADR's.

## Consequences

* The app looks like the desktop it runs on, and has one look to keep
  right rather than every pair of colours and accent a person might
  choose.
* What floats costs less to draw: no blur beneath the status line as the
  page scrolls under it, nothing faded or blurred again as it arrives.
* Someone who chose a light frame, an accent or a slower motion loses the
  choice, with no way back to it but an older version: what they chose
  is left in the preferences, unread.
* Each screen of the frame is looked at again at the new sizes; the
  picker, the menu and the settings will show less at once until the
  layout ADR sets them out again.
* Libertinus has no symbols for Enter, Backspace or Tab either: keys
  stay named in words, as ADR 40 found for Plex.
* Pages written on another computer, set there in DejaVu Sans or
  another platform face, are set in Libertinus Sans when opened, and
  their lines may break elsewhere, once. From then on a page breaks its
  lines in the same places on every computer.
* The Libertinus Sans bundled must be the version the person's system
  has (`/usr/share/fonts/libertinus`), or their pages may shift by the
  difference between the two.
