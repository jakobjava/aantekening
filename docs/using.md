# Using aantekening

## Finding your way

The window is the page, and a bar along its top, the whole width of the
window: the **status line**. It begins with a green dot, which is normal mode.
In any other mode its name stands there, and a line in its colour runs along the
edge of the window. Then come the tabs, the one showing on a band with a line in
the colour of its notebook, **Alt** and a digit going to the first, the second
and so on, and a cross to close one with while the pointer is on it. At the end
are the pen in hand, a save under way, and the zoom when that is not 100 %: a
click on it goes back. The desktop lists the window by what is open in it,
*Golven – aantekening*, and marks it when an agent has finished, or asks
something, while you are elsewhere. Nothing else is shown until it is asked for;
the scroll bars too are only there while the page moves, or with the pointer
where they are.

**Space** — Ctrl+Space while typing, or a right-click — opens the **menu**
beside the bar: everything that can be done, each a key or two away. The page
moves along to make room for it. All that is opened from the menu opens in that
same place, and the bar names the way there; a click on a name goes back to
it. The menu opens further layers: **Space f** formats text, **Space d** draws,
**Space m** puts in formulas, **Space s** works on the sheets, **Space i**
inserts, **Space z** is the view and **Space w** splits the window. Backspace
goes back a layer; Esc, or a click on the page, closes it.

Without knowing a key, **h j k l** or the arrows go to what stands beside, above
or below, and Enter opens it. **?** names every key, until the menu closes.

**Draw**, **Text** and **View** are boards: everything that can be set, with how
it is set now, in rows of samples and sliders. A letter goes to its row or does
what it says, as **Space d c 3** draws in red and **Space f 1** makes a heading,
and then the board is gone. To look about instead, **j** and **k** go from row
to row, **,** and **.** set the row less or more, a digit takes that sample, and
the board stays until Enter or Esc. With the pointer, press a sample or drag a
slider: that leaves the board open as well.

Formatting a selected text box, rather than typing in it, formats all of it,
and the marks stay on offer for the next: **Space f b i** is bold and italic. A
right-click in a text box offers what is to be done there — a word spelled
wrongly, a table, a link — and the text's and the formulas' layers after it.

**Settings → Appearance** has three choices about all this. **Bar** puts the bar,
and the menu with it, at the top, the bottom, the left or the right; at a side,
each tab is a small picture of its page. **Page** says whether the page moves
along or stays in place under the menu. **Key tips** names the keys always, and
not only after *?*.

### Modes

As in vim, what a key does depends on the mode:

| Mode | Entered by | Its keys |
| --- | --- | --- |
| **Normal** | Esc | h j k l, or the arrows, go from thing to thing on the page, keeping to a line or a column; f puts a label on everything in view, to jump to by typing it; i or Enter types in the box picked, or a new one; o in a new box below; `$` a formula; x deletes, y copies, p pastes, u undoes, U redoes; s draws the ink picked another way; m moves what is picked (h j k l or the arrows a step, H J K L ten); gg the top, G the foot; J K the next and previous page; H L back and forward; / search; : commands; Esc lets go of what is picked and what is searched for |
| **Insert** | i, or a click in text | Typing, as anywhere; Esc goes back to normal |
| **Draw** | d | p pen, h highlighter, e eraser, s shapes, l lasso; 1–9 the palette's colours; `,` and `.` (or [ and ]) thinner and thicker; c any colour; - the line whole, dashed or dotted; f what shapes are filled with, o how strongly; d the menu of what is in hand |
| **Select** | v | The lasso; h j k l (or the arrows), and f, pick what is that way, or labelled, as well; d deletes, y copies, c cuts, m moves, a picks everything; s draws the ink picked another way |

A number before a key that moves says how many times: **3j** goes three
things down, on the page and in every list.

**?** shows the keys of the mode the page is in. A pause in the middle of
keys — after g, say — shows what can follow; typed on, nothing is shown.

### On the page

The default tool types and selects: click empty paper and start typing, click
a text box to place the caret. A text box shows nothing of itself until it is
clicked; then it is framed as a picture is, with handles on its sides to make
it wider or narrower and the knob to turn it, and is moved by dragging its
top edge, where the pointer shows it can be. Click a
picture, PDF page or ink to select it; drag across empty paper to select
several. Drag a corner to resize in proportion, a side to stretch that way,
and the knob above the box to rotate (hold Shift for 15° steps). A picture,
PDF page or TikZ picture in a text box is picked by a click too, with the
same handles; there a side keeps its proportions as well. Cut out of a box
and pasted on empty paper, it lies on the page by itself again.

**Lasso select** — select mode, v, or l while drawing — picks what a loop is drawn
round: handwriting stroke by stroke, so one word can be taken out of a line,
and pictures, boxes and pages whose middle it takes in. A tap picks what it
lands on; a press anywhere in the selection's box moves it. Nothing is typed
with it, and a text box is moved by its top edge only while the
type-and-select tool is in hand.

### Notebooks, pages, search

There are several ways to a page, each for its own need: **/** finds it by a
few letters of its name or by words in it; **Space p**, the picker, goes to
another in a place you know; **Space t** has those open in tabs and **Space o**
those written on lately, as pictures; and **Space g**, the graph, has all of them
at once. In each the page shown follows the cursor: **Enter** stays there,
**Esc** goes back to where you were.

**Space p** (Ctrl+Shift+E, or Ctrl+Shift+B) opens the **picker** where the menu
is: the notebooks, the sections of the one the cursor is on and the pages of the
section, in three columns, as a file manager has them, or as one tree where
there is no room for three. It opens on the page open, and the page beside it is
the one the cursor is on: Enter stays there, Esc goes back to where you were. j
and k (or the arrows) move up and down a column, h and l go between columns, gg
and G to the first and the last, z folds away the subsections or subpages
beneath a row or unfolds them, and Enter goes into a notebook or a section. A
click on a section shows its subsections, and another folds them away. t opens
the page in a new tab, v in the split beside the page showing and s beneath it.
A section's files follow its pages. In a column, n makes a new notebook, section
or page, N a subsection or a subpage, r renames, dd deletes, u puts back what
was deleted last, x, yy and p cut, copy and paste, and Space (or a right-click)
shows everything else that can be done to the row. J and K move a notebook,
section or page down and up, as dragging it above or below another with the
mouse or a pen does. A page dragged onto a section moves there, with its
subpages, and a tab that has it open finds it there; held a moment over another
notebook, the page shows that notebook's sections to be dropped into, and over a
folded section, its subsections. **O** orders the notebooks, the sections or the
pages: by when they were made, when they last changed or by name, either way
round — or as you arranged them; moving one in a list ordered otherwise keeps
the list as it is shown, as arranged from then on. **c** has the chats with
agents that read, made or changed the page, or something in the section or the
notebook, a key each. b opens the bin and ? names every key. The picker goes
once a page is picked; a new page opens with the caret in its title. A title too
long for one line goes on over more, pushing the date down. In the chat, the
picker's key (Ctrl+Shift+E) lists the chats kept instead.

**/** (Ctrl+F, Ctrl+P) opens **Find**, a line to type in with what it finds
beneath: the pages first, those named so and those with the words in them, each
with a strip cut out of the page where the words are; then notebooks and
sections, files, chats, and commands. The page the cursor is on shows at once,
the words marked in it. The arrows, Tab, or Ctrl+N and Ctrl+P go up and down;
Enter goes there and keeps the words marked, **n** and **N** then going to the
next and the previous page found until Esc on the page forgets them; Ctrl+Enter
opens it in a new tab. Esc goes back to where you were. A file opens in the
program for it, and a chat beside the page. With nothing typed yet there are the
pages you were on last, side by side: the arrows go along them. Typed first,
**>** looks for commands alone; Ctrl+Shift+P opens Find with it there.

**Space t** shows the **tabs** as pictures side by side. h and l go along them,
and a digit goes straight to one; x closes the tab, u opens the last one closed
again, n makes a new one, and H and L move it.

**Space o** (Ctrl+Shift+O) shows the pages written on lately, **Recent**, under
the days they were last written on. t opens one in a new tab, v beside the page
showing and s beneath it. **Tab** turns to a **calendar**: a day with pages has a
line under it in the colour of their notebook, by the date beneath their titles.
h, j, k and l go from day to day, J and K from month to month, 0 to today, and
the pages of the day stand beside. Enter opens the page of a day, or goes in
among its pages where there are several, and Backspace out again to the days.
Tab once more turns to the **history**: all that happened to the notes, day by
day — pages made, at the date beneath their titles, and edited; files put in and
given new versions; chats; what an agent made or changed in them, in yellow, to
be looked at; and what went into the bin, in red. Enter opens what a line is
about: what an agent changed, not its chat, which is **c**; the bin, for what is
in it.

Along the top of all three are the tags, each with how many pages have it. **]**
and **[**, or a click, go from one to the next, to see only its pages, and **All**
shows everything again. **#** changes the tags of the page the cursor is on. **R**
renames the tag chosen on every page that has it, joining it to another of that
name, and **X** takes it off every page; a right-click on a tag offers either.

**Space b** opens the **bin**: what was deleted, the last first, and where it
was. Enter, or u, puts it back; x deletes it for good and e empties the bin,
both once you have said so. What is in it stays until then.

### Beside the page

What is worked with for longer than a moment stands beside the page, in a window
of its own: the **graph** with **Space g** (Ctrl+Shift+G), the **settings** with
**Space ,** (Ctrl+,) and the [chat with an agent](#your-notes-and-an-ai) with
**Space c** (Ctrl+J). It has the keys as it opens. **Esc** gives them to the page
and leaves it standing, the same key as before takes them back, and pressed there
closes it, as the cross at its head does. Alt+H and Alt+L go between the two, and
a click does. One takes the place of another. In the graph and the settings
**q** closes them too, Space, **/** and **:** do what they do on the page, and
**?** names the keys.

**The graph** has every notebook, section and page as a dot in the colour of its
notebook, joined to what it lies in. h, j, k and l, or the arrows, go to the
nearest that way, and the page beside it follows: Enter stays there and goes to
the page, Esc goes back to the one you came from. On a notebook or a section,
Enter goes into it, all of it in view. **+** and **-** (or `.` and `,`) go nearer
and further, **0** shows all of it. A click on a dot opens its page; scrolling
zooms, dragging the ground moves it, and a dot dragged pulls what hangs from it
along.

**The settings** have a list of pages, and rows on each. j and k go along the
pages and l into one; there they go from row to row, and h goes back to the list.
On a row **,** and **.** take the choice before and after, a digit that one, and
Enter the next, or does what the row is for; **x** takes away what can be taken
away, a word or a dictionary. **J** and **K** go to the next page from wherever
you are. What is set shows at once on the page beside them.

### Tags

A page can be given **tags** — *exam*, *lab*, *homework* — a word or a few
each, beside its date rather than in its text. Click **+ Tag** after the
date and time beneath the title, or **Space #**, or **Tags …** in a page's
right-click menu: type a tag and Enter (or a comma), and Tab takes the tag
offered first of those there are as you type. What the page has stands
beneath the line, each with a cross to take it away, and beneath those the
tags on other pages, a click away. Esc, or Enter on an empty line, is
done; what is still typed then is added too. Backspace on an empty line
takes the last one away. The tags show on the date's line, followed by a
**+** to change them; it stays one line, so what is written on the page
begins where it did, and tags that do not fit end in an ellipsis. A
click on them opens them too. Tags are told apart without regard to
case, so *Exam* where *exam* is a tag already is *exam*. They are kept in
the page's file, and go wherever it goes: to other computers, into
exports, to a copy of the page.

The tags stand along the top of **Recent** (Space o), to see the pages of one.

Keys count however fast they are typed: those that come while the menu, the
picker, Find or a new text box is still on its way are kept for it, not
lost — **i** and the words straight after it, Space held into **d e**,
**/** and what to find.

### Splitting the window

**Space w v** shows the page of another tab beside this one, and **Space w
s** beneath it — a new tab's, chosen in the picker, if there is no other.
Alt and h, j, k or l, or a click in the other page, gives it the keys. Drag
the line between them to share the window otherwise, and double-click it for
half each again; the share is remembered. **Space w q** shows one page
again, the other staying a tab. **Space w c** gives the chat a tab to itself, or
puts it back beside the page.
The same page can be open on both sides, to look at two parts of it at
once: what is written on it in one is written in the other as it is typed,
and undone from either.

### Moving and sizing what floats

What floats over the page — the cheat sheet, the page drawn small, the plotter —
is moved by dragging its top edge or its head, and sized by dragging any edge or
corner. Each opens again where it was left; a double-click on its top edge puts
it back, and **Settings → Appearance** puts back any or all of them. The menu
and all that opens from it do not float: they are beside the bar.

### Typing in a field

In every field — Find, a name, a tag — **Ctrl+W** takes back a
word and **Ctrl+U** everything before the caret, **Ctrl+A** goes to the start
and **Ctrl+E** to the end, and **Ctrl+N** and **Ctrl+P**, or the arrows, go
down and up what is listed beneath it. In a text box on the page Ctrl+W does
the same, and the others keep to what a word processor does: Ctrl+A selects
everything, Ctrl+U underlines, Ctrl+E is code.

### The look

Why the app looks as it does is in ADRs 68 to 76. Its keys are those of every
app of its maker, written down once for all of them in
[grondwet](https://github.com/jakobjava/grondwet) (ADR 66); the look is to
follow there. The app is dark grey, and the page a white sheet that lies over
it. The words of the app are in Source Sans 3, and so are pages made now; those
made before are in Libertinus Sans, as they were.

**Every notebook has a colour, and where you are is in it:** the band behind the
row the keys are on, the line under the tab showing, the edge of the window or
field that has the keys, and the stroke before the date of a page. The other
colours have one job each: blue for insert mode, and for links and tags; green
for normal mode and what an agent added; yellow for select mode and what is to
be looked at; pink for draw mode; red for what went wrong or an agent removed.
What opens something more ends in "…". Beside each thing in a list is a small
drawing that tells a notebook, a section, a page, a chat and each kind of file
apart; a notebook's is a square of its colour, a PDF's is red and a chat's blue.

What you do is answered by a movement, and nothing moves otherwise: the band
behind the row you are on goes along with you, rows make room for what a
section holds, a panel comes up as it opens. None of it has to be waited for,
and with **less movement** asked of the desktop or the phone there is none.
Pages stay white paper; on them the same colours are made dark enough to read.

**Settings → Appearance** sets the size of everything, and where the bar and the
menu are.

A button with a small arrow down shows what is chosen of several things.
Pressed, or with Enter or Space, it opens the rest under it: j and k or the
arrows go through them, Enter takes one, Esc leaves it as it was. Where there
are many, typing finds the one you mean.

## Canvas or pages

A page is one of two kinds of paper, chosen when it is made — **New page**
asks, offering what was chosen last, so Enter makes another of the same:

* **Canvas**: one paper going on to the right and down as far as you
  write, to write anywhere on: it scrolls half a window past what is on it,
  and further as you write there.
* **Pages**: sheets of A4, upright or landscape, in the middle of the window, one
  after another, as in a paper notebook or GoodNotes, each printed blank,
  lined, squared, dotted, with music staves, or for Cornell notes.

**Space z l** (Ctrl+Shift+L) switches a page between the two at
any time. Nothing on it moves: switched to pages, it is cut into sheets as
wide as its widest writing, enough of them to hold it all, a line of
handwriting across two sheets cut at the edge; switched back, it is the
canvas it was. A page shown as pages keeps its sheets while it is a canvas,
for when it is pages again.

Shown as pages, **Space s** has its **sheets** side by side, each drawn small.
h and l go along them, the page going to the one the cursor is on; Enter stays
there, and Esc goes back to where you were. **a** adds a sheet after it
(Ctrl+Shift+Enter, or the button below the last sheet, adds one after the one in
view), asking what it is printed with and which way up it is turned (**P**
upright, **L** landscape) — as that sheet is, for Enter — so upright and
landscape sheets can follow one another. **p** sets what it is printed with, or
every sheet; **J** and **K** move it, with what is on it, among the others;
**d** deletes it with what is on it, and **u** undoes. Writing below the last
sheet adds sheets enough to hold it. Zoomed far out, a sheet's lines grow
fainter rather than go.
The desk around the sheets is held to move them, and the pointer shows a
hand there; a pen writes only on the sheets, and a line drawn off the edge
of one stops there. **Fit page** fits the whole sheet in view.

A PDF printout asks where it goes: **on new sheets**, a sheet to each of
its pages, turned as that page is, after the one in view (on a page
shown as pages); **on this page**, over what is there — on the sheets from the one in view on, or
down a canvas; or **as a new page** of its own, shown as pages, a sheet to
each of its pages and named after the file, as for a book. On sheets of
their own, its pages are set as the sheets' background, to write over
without picking them up; **Set picture as background**, in the menu on a
right-click, takes one out of the background again.

A PDF page's text is selected as in a PDF reader: drag across it with the
type-and-select tool, where the pointer shows a text cursor, or
double-click a word, and copy it with Ctrl+C or the menu's **Copy**. A
click on it still does what it did — places the caret to type an answer on
a worksheet, picks up a page of its own — and a page of its own is moved by
dragging it where it has no text, or by its handles. **Ctrl+click** a link
in it to follow it: a web page opens in the browser, and a link to another
page of the same PDF brings that page into view, if it is on the page. The
pointer shows a hand over a link while Ctrl is held.

## Dropping and pasting things on a page

Anything dragged onto a page from outside — a file manager, a browser,
another program — goes where it is let go, a label beside the pointer
saying so while it is held there. Pasted with **Ctrl+V**, it goes in the
middle of the view, or where the menu was opened for **Paste**: a
screenshot, a picture copied in a browser, or files copied in a file
manager, each as it would be dropped:

* a picture (PNG, JPEG, WebP, BMP) as a picture, and a GIF as a picture
  that plays, even with the desktop's animations turned off; one dragged
  out of a browser is fetched from the web;
* a PDF as a printout, asking where it goes as **Insert PDF printout**
  does, the sheets from the one it is let go on;
* a LaTeX document (`.tex`) in a box, typeset as **Space i l** does, and a
  text file (`.txt`, `.md`) or text dragged by itself in a box as it reads;
* notes from OneNote, Xournal++ or another copy of this app, brought over
  as **Settings → Files → Import** brings them;
* any other file attached, shown as its name and opened with whatever
  opens it.

Several dropped or pasted together lie one under another. Let go on the
text box being typed in, or pasted while typing in one, they go into it at
the caret; pasted at a bare caret, on the paper there. A picture copied
with text beside it — a spreadsheet's cells, which are copied with a
picture of them — pastes as its text. On Android, what other apps copy
pastes as text only, for now.

## Drawing and shapes

**Space d** has all of it on one board: what is in hand, drawn on a strip of
paper as it will write, its colour, its width on a slider, its line, the shapes,
and what they are filled with. Enter draws with it.

**While you draw**, there is a menu of what is in hand alone, a strip beside the
bar: the tools, and the colour, the width and the line of the pen, or what there
is to set of the highlighter or of the shapes. **d** opens it, or a press on
*Pen* on the bar, with the pen itself if you like. It stays while you draw, u and
U undoing and redoing as ever; d, Esc or another press on the bar closes it. With
the lasso in hand it sets the ink the lasso has picked.

Hold the pen still for half a second at the end of a stroke, without
lifting it, and the stroke becomes the shape it was drawn as: a line, an
arrow, lines joined at corners, a triangle or other outline of straight
sides, a rectangle or square, an ellipse or circle. A stroke that is none of
these stays as it was written; a highlighter's is only ever straightened.
Keep the pen down and move it to reshape what it became: a line's far end
follows the pen, a corner of a rectangle or ellipse is pulled while the one
across from it stays, a corner of a triangle moves by itself. Lines settle
on level, upright and 45°, and a side nearly level is made so.

**Shapes** (s in draw mode, or Space d s) holds shapes to drag out on the page: lines
and arrows; outlines; graphs — axes, in one quadrant, four or in 3D, a
number line and a grid, ticked every square of the page's grid; and solids,
their hidden edges dashed. A click puts one down at its usual size. Shift
keeps a box square and a line to steps of 15°. Shapes are drawn in the
pen's colour and width, and are ink once drawn: picked, moved, resized,
turned and erased as handwriting is.

**The line** of the pen is whole, dashed or dotted (- in draw mode steps
through the three): handwriting, lines and arrows — an arrow's head stays
whole — and the outlines of shapes. Dashes and dots are sized to the pen,
and as wide all along as it is, however it is pressed. Graphs and solids,
which have ticks and dashes of their own, are always drawn as they are.

**Shapes are filled** with a colour chosen with f in draw mode — outlines,
and an outline of straight sides a stroke became; not handwriting — and o
makes the fill light, half or solid, or anything between on the board's slider.
Ink lies over text and pictures, so a
fill that is not solid lets what it is drawn round be read; a solid one
covers it. A filled shape is picked or erased by pressing anywhere within
it.

**Ink picked** is drawn another way by the same menu: **Space d** is then about
what is picked, and leaves the pen as it is. **Space d c 3** makes it red. There
is its colour, its width, its line whole, dashed or dotted, and what it is filled
with — any stroke that ends where it began is filled, a loop drawn by hand
as much as a shape's outline. The key s, in normal and select mode, a press on
*Ink picked* on the bar and the menu a right-click opens lead there too.

The pen and the highlighter stay as they were last set — colour, width,
line and fill — from page to page, and the next time the app is opened.

**Settings → Pen** steadies the pen's line (Smoothing: the line trails the
pen a little, as if pulled on a string, and catches up where it lifts), sets
what the pen's two buttons do held as it touches the page — erase, select,
lasso, scroll or nothing; erase and lasso unless changed — and turns shapes on
holding still off. Pressing a button with the pen over that page shows which
one it is. A pen's other end, where it has one, always erases. Over the
page the pen, highlighter and eraser show what they would touch it with: a
dot as thick as the line, the highlighter's nib, the eraser's reach.

## Colours and fonts

**Space f** has the size of the text on a slider, its font, its marks, its two
colours and what its paragraph is. A code block is **C** there; **k** makes one
too, as long as it is the first key after Space f.

**Inverted**, half black and half white after the other colours of the text and
of the pen (**v**), is no colour of its own but the opposite of what is
beneath: black on the paper, white over a dark picture or highlight, so it
can be read on either. **Space f f**, the font, sets text in the
page's own typeface, one the app brings — which looks the same on every
computer — or any installed on this one. The page's own is Source Sans 3, or
Libertinus Sans on a page made before December 2026. **Space z t** sets such a
page in Source Sans 3 whole: its lines may then break elsewhere, and
handwriting between them stays where it is, so look it over; **u** undoes it. Text brought from OneNote in
Calibri or Consolas keeps its lines where they were on a computer without
those fonts: it is drawn in faces made to their measure, Carlito and
Inconsolata.

## Keyboard

Every shortcut is listed in the app under **F1**, where the shortcuts of
commands can be changed; those of typing are fixed, as are the modes' keys,
which **?** lists.

| Keys | Does |
| --- | --- |
| Ctrl+F, Ctrl+P / Ctrl+Shift+P | Find a page, section, file or command / a command alone |
| Alt+Up / Alt+Down | Previous / next page in the section (with Shift: section in the notebook) |
| Alt+Left / Alt+Right | Back / forward through the pages the tab has shown |
| Ctrl+N, F2 | New page, rename the page |
| Ctrl+T / Ctrl+W / Ctrl+Shift+T | New tab / close the tab / reopen the tab closed last |
| Ctrl+Tab, Alt+1–9 | Next tab, show a tab |
| Ctrl+Shift+E, Ctrl+Shift+B | The picker (in the chat, the chats kept) |
| Ctrl+Shift+O | The pages written on lately |
| Ctrl+Shift+G | The graph, beside the page; again from the graph, closed |
| Ctrl+, | The settings, likewise |
| Ctrl+J | The chat with an agent, beside the page; again from the chat, closed — or, in a tab to itself, back to the page |
| Ctrl+Shift+A | Show what agents changed on the page, or not |
| Space, Ctrl+Space | The menu |
| Shift+F10, Menu | The menu a right-click opens: for the text picked, or at the caret, where something is typed |
| Alt+H / J / K / L | The other pane of a split window: a page, or the chat |
| Ctrl+Shift+L, Ctrl+Shift+Enter | Pages or canvas; add a sheet after the one in view |
| Ctrl+B / I / U | Bold, italic, underline |
| Ctrl+− / Ctrl+E / Ctrl+Shift+H | Strikethrough, inline code, highlight |
| Ctrl+. / Ctrl+/ / Ctrl+1 | Bullets, numbering, to-do (Ctrl+Enter ticks it) |
| Ctrl+Alt+1–3, Ctrl+Shift+N | Headings, normal text |
| `- `, `1. `, `[] `, `# `, `> ` | Markdown shortcuts at the start of a line |
| Tab / Shift+Tab | Indent / outdent; after a word, start a table; in a table, next / previous cell |
| Alt+= or Ctrl+M, `$$` | Start a formula (`$$`: in LaTeX) |
| Ctrl+Shift+M | Switch formulas between Simple and LaTeX |
| Ctrl+scroll, Ctrl+= / Ctrl+− / Ctrl+0 | Zoom, or reset to 100% |
| Scroll, space+drag, middle-drag | Move around the page with any tool |
| Ctrl+click on a link | Follow it, to a note or the web |

## Tables

Type a word and press Tab: it becomes the first cell of a table. Tab in the
last cell of the first row adds a column; Enter at the end of a row adds a
row, and Enter in the empty row leaves the table. Drag across cells to select
them; Delete takes away whole rows and columns selected and empties the rest.
Drag a column's line to size it, double-click it to fit the text again, and
right-click a cell to add or remove rows and columns.

## Formulas

Press Alt+= and type. The formula is typeset in its place as you type,
outlined, and its source is typed in a strip just beneath its line, as wide
as the box, over the text below rather than pushing it down. While the
source is not yet a formula — a bracket still open — the formula stays as it
last was and the strip says what is missing. Once the source is longer
than 80 characters, or on more than one line, it moves to a window of its
own, typeset in its place behind it all the same; it comes back beneath the
line once it is 20 shorter and on one line. **Settings → Formulas → Source
window** sets how long it grows first. In Simple syntax a comma between two
digits is a decimal comma, as in German — `2,5` — and one with a space after
it parts a list: `f(1, 2)`. Spaces also decide what a fraction bar takes:
all that is typed together on either side of it, so `4pi^2/2` and
`x*(a*b)/2` are each one fraction, while `4 pi^2/2` is four times a fraction
and `x * (a*b)/2` has only `a*b` above the bar. A sign stands before the
fraction, `-2/3`; type `(-2)/3` to have it above the bar. A `^` or `_`
likewise takes what is typed straight after it, up to a space, an operator
or a bracket: `A_SiB` has all of `SiB` below, `x^2y` is x to the `2y` and
`x^2 y` x squared times y, while `f_n(x)` and `x_i+1` end the script at the
bracket and the plus — `H_3 O^+` wants its space. A number or a letter
raised with a sign straight after it is a charge, as chemistry writes one:
`O^2-`, `SO_4^2- + Fe^3+`, while `x^2-1` is x squared less one.

**Chemistry** goes in `ce(…)`, written as mhchem writes it: the elements
upright, numbers after them as counts, signs as charges —
`ce(2H2 + O2 -> 2H2O)`, `ce(SO4^2- + Ba^2+ -> BaSO4 v)`, states as
`(aq)`, `^` and `v` for a gas given off and a precipitate. Its arrows:
`->` and `<-`, `<->` for resonance, `<=>` for an equilibrium, and `<=>>`
and `<<=>` for one lying to the right or the left, its arrow that way the
longer; `<=>>` and `<<=>` work outside `ce(…)` too.

**Units** after a number and a space are set upright, a thin space
before them: `v = 9,81 m/s^2`, `m = 20 kg`, `T = 25 °C`,
`R = 8,31 J/(mol K)`, `c = 3,0 * 10^8 m/s`. Typed against the number,
`2m` is two times m. A unit of one letter by itself is a unit only where
nothing it would multiply follows it — `l = 2 m`, but `F = 2 m a` — and
`t`, `h`, `d`, `l`, `a`, `F`, `H` and `S` are variables by themselves,
units only with a prefix or among others, `km/h`. After a fraction bar
there are no units: `1/2 m v^2` is half m v². To have units whatever
follows them, write the quantity in `pu(…)`: `pu(3 h)`. `vec`, `hat`, `sqrt` and
the like, without brackets, take one symbol, and a script after it is
theirs: `veca_2^3` is `vec(a)_2^3`. An interval's bracket is turned
outward at an end left open, as in Dutch and French schools: `[a;+infty[`,
`]0;1]`, `]-oo;3[`. Enter or Esc finishes it,
in the window too; Shift+Enter there starts a new line. Arrowing into or
clicking a formula shows its source again. Tab moves to the next place a
structure left to fill in. A formula alone on its line is typeset large;
end it with `#` to centre it. Finishing a centred formula takes the caret
on to the start of the line beneath, and text typed beside one, or a line
broken off it, is not centred.

Formulas are stored as LaTeX and can be typed in LaTeX or in the Simple
syntax, which the cheat sheet (**Space m c**) lists in full:

`x^2`, `x_i`, `a/b`, `sqrt(x)`, `root(3, x)`, `sum_(i=1)^n`, `prod`,
`int_a^b`, `lim_(x->0)`, `vec(v)` and `vec(1, 2, 3)`, `mat(1, 2; 3, 4)` (also
`bmat`, `vmat`, `matrix`), `cases(x, x>0; -x, x<0)`, `abs(x)`, `norm(v)`,
`set(1, 2)`, `binom(n, k)`, `n!`, `f'(x)`, `ket(psi)`, `bra(phi)`,
`braket(phi, H, psi)`, Greek letters by name, `oo`, `->`, `<=`, `!=`, `+-`,
`*`, `"text"`. LaTeX can be typed among it: a `\command` with its braces —
whose contents are read as Simple, `\boxed{a/b}` — environments
(`\begin{align} … \end{align}`), text and fonts (`\text{…}`, `\mathbb{R}`)
and `\left(` … `\right)` as they are, and anything in backticks.

The typesetter reads amsmath, amssymb and mathtools as notes use them:
`align`, `gather`, `equation`, `multline`, `split`, `alignat`, `cases`, the
matrices (`pmatrix*[r]` too), `\tag`, `\dfrac`, `\binom`, `\overset`,
`\xrightarrow`, `\boxed`, `\substack`, `\iint`, `\operatorname*`, and the
rest. A formula is one equation: `\tag{2}` is set after it, and labels and
numbering show nothing. `\newcommand`, `\def` and `\DeclareMathOperator`
define commands for the formula they are in.

**Settings → Formulas** holds your own preamble: commands
(`\newcommand{\Rn}{\mathbb{R}^n}`, `\DeclareMathOperator`, `\def`) and TikZ
styles (`\tikzset`) that every formula is typeset with.

A TikZ picture — `\begin{tikzpicture} … \end{tikzpicture}` or `\tikz …;` —
on a line of its own is a picture in the text, as a photo is: a click picks
it, its corners resize it, and **right-click → Edit TikZ source** opens its
source in a window, the picture drawn again as you type; Ctrl+Enter
finishes. The window is as tall as the source, and scrolls only once it
fills the screen; Ctrl+Z and Ctrl+Y undo and redo what was typed there.
Cut out of the text and pasted on the paper, it lies on the page by
itself, as a picture does, and is edited there the same way. A picture may
define its own commands — `\def`, `\newcommand` with an optional first
argument — before it uses them. A picture typed as a formula alone on its line becomes one when
it is finished; one in a line of text stays a formula, typed as LaTeX.

It is drawn as LaTeX draws it, at the size of the text around it:
`\draw`, `\fill`, `\filldraw`, `\path`, `\shade`, `\node`, `\coordinate`,
`\pic`, `\matrix`, `\clip` (of the lines and fills after it, not the text
of nodes), `\useasboundingbox`, scopes, `\foreach` and styles (`/.style`, `\tikzset`);
lines (`--`, `-|`, `|-`), curves (`.. controls ..`, `to[bend left]`,
`edge`), `rectangle`, `circle`, `ellipse`, `arc`, `grid`, `parabola`, `sin`,
`cos` and `plot` (of coordinates or a function); nodes placed on paths,
beside each other (`right=of a`) and labelled, their text typeset as LaTeX;
colours (`red!30!blue`), line widths, dashes, rounded corners, opacity,
shading, and scaling, shifting and rotating. Of TikZ's libraries:

* **arrows** and **arrows.meta**: `->`, `-stealth`, `-{Latex[open]}`,
  `*-o`, `|-{Bracket}`, `-Square`, `-Kite`.
* **calc**: `($(a)!0.5!(b)$)`, `($(a)!1cm!(b)$)`, `($(a)!0.5!90:(b)$)`,
  `($(a)!(c)!(b)$)` and sums such as `($(a) + 2*(1,0)$)`.
* **positioning**, **fit** (`fit=(a)(b)`) and **through**
  (`circle through=(b)`).
* **shapes.geometric**: `diamond`, `regular polygon`, `star`,
  `isosceles triangle`, `trapezium`, `semicircle`.
* **intersections**: `name path=a`, `name intersections={of=a and b, by=x}`.
* **angles** and **quotes**: `\pic[draw, "$\alpha$"] {angle=a--b--c}`,
  `{right angle=a--b--c}`, `edge["$x$"]`, `node["label" below]`.
* **decorations**: `zigzag`, `snake`, `coil`, `saw`, `bumps`,
  `random steps`, `brace` (and `mirror`), `ticks`, `border`, and
  `markings` with `\arrow{>}` or a `\node` along the path; `postaction`.
* **patterns**: `north east lines`, `north west lines`, `horizontal lines`,
  `vertical lines`, `grid`, `crosshatch`, `dots`, `crosshatch dots`.
* **backgrounds**: `on background layer`, `pgfonlayer`.
* **matrix**: `matrix of nodes`, `matrix of math nodes`, or `\node`s in
  cells, named `m-1-2`.
* **pgfplots**: an `axis` with `\addplot` of a function (`{x^2}`),
  `coordinates`, a `table`, or a curve (`({cos(x)}, {sin(x)})`), with
  `\closedcycle`, marks, a legend, `xlabel`, `ylabel`, `title`, `grid`,
  `xtick`, limits, and `axis lines=box`, `left` or `middle`; other TikZ in
  it is drawn in the plot's coordinates (`axis cs:`, `rel axis cs:`).

A picture is always typed as LaTeX: it has no Simple syntax.

**Space i l** takes LaTeX of any length — a passage, or a whole
document with its preamble — and puts it into the text box being typed in,
or a box of its own: paragraphs, `\section`s as headings, lists, tables,
bold, italic and links as text, `$…$` as formulas in the line, and `\[…\]`,
`$$…$$` and the display environments as formulas on lines of their own,
centred, and TikZ pictures, with the styles the document sets for them.
Commands the LaTeX defines are written out where they are used.
**Settings → Files → Import → LaTeX** (or **Import notes …** in the command
palette) does the same with `.tex` files, each a page of the section open.

A formula brought in this way stays LaTeX: it opens as LaTeX whichever
syntax is chosen, and the switch stays on LaTeX while it is open. It can
also use the packages documents use for physics, chemistry and units, which
formulas typed here cannot (they would have no Simple syntax):

- **physics** — sized brackets (`\qty(…)`, `\abs`, `\norm`, `\eval`,
  `\order`, `\comm`), vectors (`\vb`, `\va`, `\vu`, `\grad`, `\div`,
  `\curl`, `\laplacian`), derivatives (`\dd`, `\dv`, `\pdv`, `\fdv`),
  Dirac's notation (`\bra`, `\ket`, `\braket`, `\ketbra`, `\expval`,
  `\mel`), matrices (`\mqty`, `\pmqty`, `\imat`, `\dmat`, …), operators
  and `\qq{…}`, `\qif` and the other words set between quads;
- **mhchem** — `\ce{2H2 + O2 -> 2H2O}`: formulas, charges, isotopes,
  hydrates, bonds, states, arrows labelled above and below, gas and
  precipitate; and `\pu{8.314 J K-1 mol-1}`;
- **siunitx** — `\num`, `\si` and `\unit`, `\SI` and `\qty`, `\ang`, and
  the ranges and lists, units by name (`\kilo\metre\per\second\squared`,
  `\km`) or as written (`kg.m/s^2`).

## Plotting functions

**Space i g** (or **Plotter** in Find) opens the
**plotter**: formulas down its left side, one to a row, and their plot
beside them, drawn again as you type. Type a formula as you would on a
page, in the Simple syntax or LaTeX as the switch at its top chooses.
Each row shows its formula typeset; click it to change it, and Esc shows
it typeset again. Enter starts a new row, the arrows go up and down the
rows, and Ctrl+Shift+Backspace takes a row away, as does the × beside it.
A click on a row's coloured dot hides or shows what it draws, and a
right-click gives it another colour. **Clear all** takes every formula
away. **Notation** lists what can be typed. What you plot is still there
the next time the plotter opens.

What a formula draws follows from how it is written:

| Typed | Drawn |
| --- | --- |
| `y = x^2 sin x`, `x = y^2`, `r = 1 + cos θ` | A curve of x, of y, polar |
| `(cos t, sin t)` | A curve in t, from 0 to 2π |
| `x^2 + y^2 = 4` | Where the equation holds |
| `y < x^2`, `x^2 + y^2 <= 4` | The region, shaded; its edge dashed where `<` leaves it out |
| `(1, 2), (3, 4)`, `A = (1, 2)` | Points |
| `f(x) = e^(-x^2)` | A function, which the other rows can use |
| `a = 2` | A slider |
| `int_0^3 x^2 dx` | Nothing: its value, `= 9`, beside it |

A name that nothing sets — the `a` in `y = a x^2` — is offered as a
slider beneath the formula: click it, or **All**. A slider goes from −10
to 10, and dragging it moves the plot as you drag. It can work out
derivatives (`d/dx x^3`, `d^2/dx^2 f(x)`, `f'(x)`), integrals, to
infinity too (`int_0^oo e^(-t) dt`), sums and products, formulas in
pieces (`{x < 0: -x, x}`) and restricted to a part (`x^2 {x > 0}`),
`mod`, `gcd`, `lcm`, `nCr`, `nPr`, `n!`, `floor`, `round`, `sign`, Γ,
`erf` and the usual functions.

The plot moves as a page does: scroll or slide two fingers to move it,
and Ctrl and scroll, or pinch, to zoom about the pointer; the buttons in
its corner zoom too, or go back to the whole view. The pointer's
coordinates show in its lower left corner. Press on a curve to take hold
of a point on it and drag it along the curve, its coordinates beside it.
The curve
pressed shows its zeros, the points where it turns, where it crosses the
y-axis and the other curves, as grey dots; point at one for its
coordinates, or press near one to take it. Click empty space to let go.

**3D**, at the top, plots in space, with plots of its own: surfaces over
two axes (`z = x^2 - y^2`, `x = y z`, `f(x, y) = …`), surfaces in u and
v (`(cos u sin v, sin u sin v, cos v)`, each from 0 to 2π), curves in t
(`(cos t, sin t, t/4)`), points, and, from an equation in x, y and z,
its surface (`x^2 + y^2 + z^2 = 4`), or from an inequality the solid
where it holds (`5cos(x) + 3cos(y) + cos(z) > 7`, `z <= 1 - x^2 - y^2`).
They are drawn in a box from −5 to 5 each way: drag it, or slide two
fingers, to turn it, and scroll or pinch to zoom.

### Vectors and matrices

`vec(1, 2)` is a vector, drawn as an arrow from the origin, and
`mat(1, 2; 3, 4)` a matrix, drawn as the map it is: the grid as it takes
it, faint, the unit square it takes to a parallelogram, shaded, and
where it takes each axis's unit vector, as arrows. Name them —
`v = vec(1, 2)`, `A = mat(1, 2; 3, 4)` — and work with them as you would
on paper: `A v` is the vector A takes v to, `A B` a product, `2A - B`,
`A^T` the transpose, `A^(-1)` the inverse, `A^2` a power, `det(A)` or
`vmat(1, 2; 3, 4)` the determinant, `tr(A)` the trace, `norm(v)` or
`abs(v)` a length, `u * v` the dot product and `u times v` the cross
product. A row worked out this way shows what it comes to, typeset
beneath it. `eig(A)` gives the eigenvalues, complex ones too, and draws
the lines the eigenvectors lie along, dashed. Matrices up to 4×4 are
worked out, and any of it may hold sliders: `mat(cos a, -sin a; sin a,
cos a)` turns the grid as a is dragged.

`(1, 2) + t (3, 1)` is a line, drawn as far as the plot goes; with t to
a higher power, a curve. A number made from vectors is used anywhere a
number is: `y = det(A) x`, or `vec(1, 2) * (x, y) = 3` for the line it
is the normal of. In 3D the same holds with three parts: arrows, lines
through space, `n * (x, y, z) = 1` for a plane, and a 3×3 matrix as its
three columns and the cube it takes the unit cube to.

### Plots on the page

**Put on page** puts the plot on the page open, in the middle of the
view, as a plot: drawn from its formulas, so it is sharp at any zoom,
and moved, sized and turned as a picture is. Double-click it, or choose
**Edit plot** (T) in its menu, to open it in the plotter again: what you
change there changes it on the page as you type, and **Done** closes
it, with one undo for all of it. To make another plot from it instead,
click **Add as new plot**: what is in the plotter goes on the page as a
plot of its own, beneath it, and the plot you opened is left as it was.
To start a plot afresh, open the plotter from **Space i g**, which is
never a plot on the page. **As picture** puts a picture of the
plot there instead, as it was shown, which no longer changes. A plot's
formulas are found by search, are in its PDF's text, and are read by an
agent.

## Your notes and an AI

The app has no AI of its own. An AI reads your notes in one of three ways.

**A chat with an agent, in the app.** Ctrl+J, or **Space c**, opens a chat
in the split beside the page — a tab of its own, **Chat** on the status
line — with Claude Code or opencode, whichever you choose beneath what you
type: the one installed on this computer, signed in as it is in a terminal.
The app keeps no keys; opencode reaches other models — through Requesty,
say — as it is set up to. The agent reads your notes through
`aantekening-mcp` (below), which the app gives it, and is told which page
is open: ask *"Explain this page"*, or *"Make a page of exercises on this
section"*, and the page it makes shows in the notes as any other. Its
answers are set as they are written, formulas typeset. When it asks leave
to do something on the computer — run a command, write a file — the chat
asks you. Its model and effort are chosen beside it; the choices are kept.
**Stop** stops an answer, and **New** begins a new chat. Esc goes back to
the page beside it, the chat staying in view, as Alt+H / J / K / L do;
Ctrl+J takes the keys back to the chat, and from the chat closes it — the
page beside it takes the window, and the conversation goes on, as it was
when shown again. A page opened from the chat, by the picker or Ctrl+P,
opens in the pane beside it, and that page is the one the agent is told
is open. In a window too small for both, only the one with the
keys is shown.

**Several chats can be at work at once,** each with its own agent. Leaving a
chat never stops it. **New**, **Space n c**, or **n** in a chat with a tab to
itself, begins another in its place; a chat still at work keeps its tab.
Choosing another agent does the same, and takes along what you had typed: while
Claude Code makes exercises, ask opencode something else. If nothing has been
asked yet, the chat is simply with the other agent. A mark on a chat's tab, and
in **Chats**, says how it is getting on: a grey ring while it is at work, a yellow
dot when it asks you something or is done and you have not looked yet. Two agents
may change the same page: they take turns. Quitting the app stops them all.

**Space opens the menu in the chat too,** as long as nothing is typed; after a
word it is a space. With something typed, Esc and then Space does it.

**The chat can have a tab to itself:** **Space C**, or **Own tab** at its head,
gives it the whole window, and from there puts it back beside the page. **Space
c** and Ctrl+J always open it beside the page; from a tab to itself they go back
to the page you were on, and close nothing: **q**, the cross or Ctrl+W does.
There is no page to go to with Esc there, so it leaves the field: **j** and
**k** go along what was said, **gg** and **G** to its start and its end, **c**
lists the chats kept, **n** begins a new one, **i** or Enter writes again, and
Space, **/** and **:** do what they do on a page. No page goes with a question
by itself then; **@** adds one.

Each answer is a turn. Above it a line says what the agent did: while it
works, how long it has been at it and what it is doing — *reading your
notes*, *running a command*; when it is done, what that came to — *Worked
for 41 s: read 2 pages, searched your notes twice, changed Exercise sheet
8*. A click on the line shows the steps themselves, what it thought and
each tool it called, and folds them away again. Beneath the answer,
**changed** and **made** name the pages it changed and made in that turn:
a changed page opens beside the chat with the agent's changes marked on
it, to keep or undo (below). **Copy** copies the latest answer as
Markdown, formulas in LaTeX; **Ask again** asks the same question anew;
**Change the question** puts it back in the field.

Above the field are the pages the question is about: the page open, which
× leaves out, and any other you add — **@** in the field, or **@ add a
page**, chooses one by a few letters of its name. The agent is told each,
and they are kept with the chat as the page open is.

Chats are kept with your notes, in no section: they sync and are backed
up as the notes are, and go into the bin and out of it. **Chats** lists
them all, the latest first, each with the notebooks it read or wrote in;
type to find one by its words, or choose a notebook to see only its
chats. One chosen again is taken up by its agent where it was left — on
the computer it was had on; elsewhere it is shown, and the agent begins
anew. What a chat did with the notes is kept with it, without your
filing anything: the page that was open, what the agent read, and the
pages and files it made or changed. Beneath the conversation, **Made
here** lists what it made, each opened with a click; beneath a page's
title, **in 2 chats** lists the chats it was in.

**Open in Claude Code** (or **opencode**) goes on with the chat in the
agent itself, in a terminal, with your notes as in the app: its own
commands, its own way of working. The chat says it is continued there;
**Take back** brings what was said there into the chat, and it goes on
in the app. The terminal is the one named under **Settings › Files ›
Chats** — say `alacritty -e`, or a script of your own — or else the one
`$TERMINAL` names, `xdg-terminal-exec`, or the first of the usual ones.

**Files beside the pages.** A section holds files beside its pages: an
old exam, a sheet of exercises, a summary an agent made as a PDF, a
Lernskript as a page of HTML. They follow the pages in the picker, after
a thin line, each with its kind — and who made it, if an agent did — and
are ordered as pages are, in an order of their own (**o** with the cursor
on one). Drop files from the file manager onto the pages column, or
choose **Add files …** on a section's menu; each is copied into the
notes, so it syncs, and is there on every computer.
Enter, or a click, opens one with the program your computer opens its
kind with — a page of HTML in your browser; nothing that would run as a
program is opened. Its menu saves a copy elsewhere, replaces it — what it
held is kept, with **What it held before …** to take it back — opens **The
chat that made it**, and cuts, copies, renames and deletes it as a page.
The last five things a file held are kept, and the last that was yours
however often an agent replaced it since. Search finds files by their
names and words, listed under the pages found; an agent reads them as it
reads pages, so it can work from an old exam. Ask an agent for something
to open rather than write in — *"Make me a Lernskript of this section as
HTML"* — and it adds it as a file of the section.

**An agent outside the app, through `aantekening-mcp`.** The app comes with a small program
that lets an agent — Claude Code, or any program that speaks the Model
Context Protocol — find, search and read your notes and their files,
make new pages and files in them, and change pages, always so that you
can undo it. Add it to Claude Code once:

```bash
claude mcp add --scope user aantekening -- aantekening-mcp
```

On Windows, name the program in the app's folder:
`claude mcp add --scope user aantekening -- "C:\…\aantekening\mcp\bin\aantekening_mcp.exe"`.
Built from source, it is made by `dart build cli` in
`packages/aantekening_mcp`, in `build/cli/…/bundle/bin`.

Then ask, say, *"Summarise my notes on the Sun in a new page in that
section."* The agent finds the section and reads its pages: typed text
and formulas as LaTeX, and plots as their formulas; each printout's text with what you typed onto it
in its blanks, as a PDF of the page has it; and pictures of every
printout you wrote or drew on, of handwriting and of pictures, which it
looks at. Then it makes a page at the end of the section, which shows in
the app a moment later. It is an ordinary page: edit, move or delete it
as any other. It sees the pages' tags too — *"Make a revision sheet of
everything tagged exam"* — and can tag a page it makes. It can put plots
on a page it makes, in the plane or in space, beside the text: plots as
the plotter makes them, which a double click opens there.

It can change a page too — *"Write the laws on this page as formulas"* —
but never so that it cannot be undone. An agent only adds and hides:
what it replaces is hidden, not deleted, and each request is one change,
marked in the page with the agent's name, when and why. When it changes
the page you have open, the app says so; **Show** lists the page's
changes, each with **Undo** (or **Redo**), and **Keep**, which makes it
yours — what it hid goes, what it added stays, unmarked — or, for one
undone, **Drop**, which lets what it added go for good. Ctrl+Z undoes
what is done there as any edit. **Show agent changes** (Ctrl+Shift+A,
or **Space z a**) tints on the page what agents added, marks with a
small red wedge where they hid text, and outlines the elements they
added, and — dashed — where those they hid were; **Space a** opens the
list. None of it is printed. What you type in what an agent wrote stays
when its change is undone. A page should not be edited by an agent
while you are typing on it: if it is, its version is kept as a copy of
the page, as a change from another computer is. Pages an agent makes
are marked the same way, as made by it: undone, the page is empty.

It opens the notes folder the app opens; `--notes FOLDER` names another.
It keeps its own index of the notes in `~/.cache/aantekening-mcp` (on
Windows, `%LOCALAPPDATA%\aantekening-mcp`), and reads what changed before
each thing it is asked, so the app may be open or not.

**A PDF.** Save a page, section or notebook as a PDF (below) and give it
the PDF: its text is in it as text, formulas as their LaTeX, in the order
it is read, and what was typed onto a printout stands in its blanks.
Handwriting is only in the picture of each page, which a model that can
see reads.

## Where notes live

Every note is a file in the notes folder that **Settings → Files** chooses:
put it in OneDrive, Dropbox or Syncthing to have your notes on every computer.
Until one is chosen they are kept in the app's data folder (on Windows,
`%APPDATA%\dev.aantekening\aantekening\workspace`). Starting the app with
`AANTEKENING_HOME=/path/to/dir` uses another folder for that session.

If the folder the notes were opened from holds none when the app starts —
a drive not plugged in, a sync not yet done — the app says so and waits:
**Try again** once they are back, or **Start new notes there** to begin
afresh in that folder. The notes open in one window at a time; a second
window says they are open in the first.

A page that cannot be saved — the disk full, say — is kept in the app's
data folder, under `index/rescued`, and put back when the app next opens,
as the page itself or beside it, marked "(rescued)".

## Reading on a phone

The app for Android is the `.apk` among the
[releases](https://github.com/jakobjava/aantekening/releases). It only reads
the notes: nothing on a page can be changed, and nothing is ever written to the
notes folder. A sync app brings that folder to the phone, one that keeps a
whole folder in step: Syncthing, say, the computer set to send only and the
phone (as BasicSync, from F-Droid) to receive only. The first time, the app
asks to be allowed to read the phone's files, and finds the notes by itself.

* One finger scrolls the page, two zoom it. Each page opens again where you
  left it.
* A tap opens a link or an attached file. A long press on a text box or a PDF
  page shows its words, to pick from and copy.
* The bar along the foot says which page you are reading, in the colour of its
  notebook. Press it, or draw it up, and the **menu** comes up over the page:
  the pages written on last, as they look; the notebooks; and at the foot
  **Search the notes**.
* What there is more of in the menu, the pages and the notebooks, is to the
  side; after the notebooks come the chats that are in none, and **About**, which
  says whose work is in the app and under which licences.
* A press on a notebook opens it where you are in it, chats and files among its
  pages. A press on **Recent** goes to all that happened lately, by the day.
* **Search** — the glass in the bar, or the field in the menu — looks in the
  pages, the files and the chats, and shows of each page the piece the words are
  on. Before you type it has the pages you read last.
* The lines in the bar are the page's **contents**: its headings, and the pages
  of its PDFs as they look, to go to. Beneath them, **Fit to the width** shows
  the page as wide as the screen again, and **Copy words …** has the words of
  what is in view.
* The menu goes when you pick something, with a press on the page above it, by
  drawing it down, and with Android's back, which leads out of it a step at a
  time. On a list that scrolls a finger only scrolls: draw the menu down by the
  name over it, or by the bar. From a page you picked, back leads to where you picked it. **Notes**, in
  the bar, leads back to where the menu begins.
* The bar goes as you read on, and comes back as you scroll up or tap the page.
* On a tablet the menu stands beside the page.
* Chats kept with the notes can be read. Going on with one is for the
  computer.

To see it on a computer, start the app with `AANTEKENING_READING=1`, and
`AANTEKENING_HOME` set to the notes folder.

## Saving as a PDF

**Save as PDF …**, in the menu of a notebook, section or page, saves it as
one PDF, to read, print or hand in. It is also in **Settings → Files**, and
in Find for the page that is open. Its pages come in the order
the panes list them, each with its title and date at the top, and a
notebook's or section's sections and pages are the PDF's bookmarks.

A page shown as sheets is saved a sheet to a page, as it looks. A page
without sheets is cut onto A4 where nothing is cut through:
between paragraphs, lines and drawings. A picture that does not fit what is
left of a sheet goes whole onto the next, and long empty stretches are left
out. A sheet is turned on its side where what is on it is wide, and made
smaller only where it is too wide for that too. Choose **One long page**
instead to have the whole page on a single page, as it looks on the screen.
**Sharpness** sets how fine the pages are drawn: **Sharp** for printing,
**Small** for a smaller file. A plot is drawn from its formulas at that
sharpness.

The pages are drawn as they look, and their text lies over them, unseen,
to select, search and copy, and for an AI to read: typed text where it
stands, formulas as their LaTeX, and a printout's own text line by line,
with what you typed onto it put where you typed it, between ⟦ and ⟧
(`Name: ⟦Max⟧`). Above each page's title is the notebook and section it
is in. Handwriting is only in the picture.

**Attach the files on the pages** keeps the PDFs, pictures and files you
brought in inside the PDF, whole and sharp, to be saved from it again:
a reader lists them as attachments. Turn it off for a smaller file.

## If something goes wrong

What went wrong is noted, with when, in `logs/errors.log` in the app's data
folder (on Linux, `~/.local/share/dev.aantekening.aantekening`; on Windows,
`%APPDATA%\dev.aantekening\aantekening`). Nothing in it leaves the computer;
it is what to attach to a report of a problem.

## If scrolling misbehaves

Run the app with `AANTEKENING_TRACE_INPUT=1` to print every pointer event as
the engine delivers it, every key, and every change of view with the code
that made it.
