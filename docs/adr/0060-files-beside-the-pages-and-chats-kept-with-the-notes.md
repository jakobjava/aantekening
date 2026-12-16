# 60. Files beside the pages, and chats kept with the notes

**Status:** accepted; follows ADRs 54, 58 and 59

## Context

The notes are where a student learns, but not all of what they learn
from: before an exam there are also old exams and exercise sheets, and
what they make with an agent — a summary as a PDF, a Lernskript as a
page of HTML opened in a browser. None of it has a place in the app. A
file can be attached to a page (ADR 20), but a page is then only a
wrapper around it, and what an agent makes lands wherever it was told to
write, mostly the chat's own folder.

The chat (ADR 58) was added beside the notes rather than among them:

* chats are kept in the app's preferences, the last 50: they do not sync,
  are not backed up or exported with the notes, and are lost with the
  preferences;
* nothing records which notes a chat read or what it made, so a chat
  cannot be found from the notes, nor a summary traced to its chat;
* the page the agent is told about is said in a line the person does not
  see;
* a chat can only be had in the app, though the agent it is with has an
  app of its own — Claude Code's, opencode's — with more in it.

Two places for a chat were weighed: in a section, as a page is, or in no
section at all. A chat is often about more than one section — two
chapters compared, a plan for all the exams — and is made wherever the
person happens to be, so a section given to it would be wrong as often
as right. What is come back to while learning is what a chat made; the
chat is how it was made. A file is the opposite: something made to be
kept, and looked for among the notes it belongs with.

With agents, a notes app is no longer only where notes are written. It
is where three things meet — the notes, what is brought to them from
elsewhere, and the agents that read and make things from both — and it
has to be the bridge between them, built as one, not a chat put beside
an editor.

## Decision

**The app is the bridge between the notes, the material brought to
them, and the agents.** Five things make it one, and this ADR and those
after it are held to them:

1. **One place.** Whatever is learned from — the notes, material brought
   in, what an agent made, what was said with it — is in the notes
   folder: synced, backed up and exported together.
2. **Every link known, both ways.** What came from which chat, which
   notes a chat used, what was made from a page: recorded by the app as
   it happens, never filed by the person, and followed from either end.
3. **The agent sees what the person sees.** Material brought in is read
   by the agent as the notes are, and what it was given is shown.
4. **Nothing special for the agent, and nothing it does for good.** What
   an agent makes is a page or a file like the person's (ADR 54); what it
   changes can be undone (ADR 59).
5. **The agent's own app is a door, not a wall.** A chat can go on in
   Claude Code or opencode and come back whole.

**A file is a thing of a section, as a page is; a chat is in no section,
and is tied to the notes by what it did with them.**

### Files

**A file is kept in the notes folder as a file of its own**, beside the
pages, its contents in `assets/` by their SHA-256 as a picture's are:

```jsonc
// files/<id>.json.gz
{ "kind": "file", "format": 1,
  "file": { "id": "01J…", "sectionId": "01J…", "title": "Integrale.html",
            "position": 3, "createdAt": 1797…, "updatedAt": 1797…,
            "contents": { "asset": { "id": "01J…", "sha256": "…",
                                     "mimeType": "text/html", … },
                          "at": 1797…,
                          "by": "Claude Code",   // the agent, if one made it
                          "chat": "01J…" },      // the chat it was made in
            "earlier": [ { "asset": { … }, "at": 1797…,
                           "chosen": true } ] }, // an agent's, taken back
  "text": "…" }   // read from what it holds, for search and agents
```

It is a tree node as a page is (`FileRef`), its name its title; what it
held, `FileContents`. Gzipped, as the text of a long PDF is kept in it.

* **Copied in, never linked.** A file brought in from elsewhere on the
  computer is copied into the notes, so it syncs, goes into backups and
  exports, and is there on every computer. Changing the original changes
  nothing in the notes.
* **Its contents can be replaced, and the replacing undone.** A file
  replaced — by the person, or by an agent making it again — keeps what
  it was before in `earlier`; any earlier contents can be made the file
  again. **The last five are kept**, and older ones let go — **except
  the last the person brought in or chose themselves**, which is kept
  however often an agent replaces the file after it. So an agent making
  a summary again and again leaves no long trail, yet what an agent did
  to the person's own file can always be undone, as ADR 59 promises for
  pages.
* **It goes where a page goes.** Into the bin and out again, moved to
  another section, deleted for good leaving a tombstone, exported with
  its notebook and kept in a backup.
* **Opened as an attached file is** (`openAssetCopy`): a copy, under
  its name, with what the computer opens its kind of file with — a page
  of HTML in the browser, never in the app (no web content in the notes).
  A program, or what would run as one, is not opened.
* **Read and searched.** The text of a PDF (read with PDFium), a page of
  HTML (its words, without markup, scripts or styles), Markdown, LaTeX
  and plain text is kept with the file and indexed (`file_search`), so
  search finds it — the search line lists the files found beneath the
  pages, each opened with a click, not stepped through — and `read_notes`
  reads it: the agent can work from an old exam as from a page.

**In the picker, a section's files follow its pages**, after a thin
rule, each with a mark of its kind and the day it last changed. **They
are ordered as pages are** (ADR 29): as arranged by dragging, by when
made or last changed, or by name, either way round — an order of their
own (`OrderedList.files`), so files can go by name while pages stay as
arranged. A file has a `position` among its section's files for the
arranged order, as a page has.
They are brought in by dropping them from the file manager on the pages
column, or with **Add files…** on a section's menu; Enter or a
click opens one. Its menu opens it, saves a copy, replaces it, shows
what it held before to take back, opens the chat that made it, and
cuts, copies, renames and deletes it as a page; dragged onto a section,
it moves there.

**`aantekening-mcp` gets one tool, `add_file`**: a file with a name in a
section, its contents given as text (HTML, Markdown, LaTeX source …) or
as the path of a file the agent wrote, read and copied in. Given the id
of a file there is, it replaces its contents. Like `create_page`, it
knows nothing of summaries: what an agent makes is a file like one the
person brought in, but for its contents' `by` and `chat`. `list_pages`
lists a section's files after its pages, and `search_notes` finds them.

### Chats

**A chat is kept in the notes folder, in no section**:

```jsonc
// chats/<id>.json.gz
{ "kind": "chat", "format": 1,
  "chat": { "id": "01J…", "agent": "claudeCode", "title": "…",
            "createdAt": 1797…, "updatedAt": 1797…,
            "conversation": "…",           // the agent's own id for it
            "computer": "…" },             // where the agent keeps it
  "notes": { "given":  ["01J…"],           // pages and sections handed over
             "read":   ["01J…"],           // read through aantekening-mcp
             "made":   ["01J…"],           // pages and files it made
             "edited": ["01J…"] },         // pages it changed (ADR 59)
  "transcript": [ … ] }
```

* **All of them, not the last 50.** They are kept as pages are — synced,
  in backups, deleted into the bin — and taken out of the preferences
  into the folder the first time a build of this starts.
* **`notes` is worked out, never filled in.** The app knows what the
  agent was given: the page open as each thing was asked. What it read,
  made and changed, `aantekening-mcp` tells: the app starts it with
  `--chat <id> --touched <file>`, and it adds a line of JSON to that file,
  this computer's own, for each (`ChatTrace`); the app reads it into the
  chat as it keeps it. The two never write one file. A file the agent
  adds names the chat in its contents.
* **Found by time and by words, and from the notes.** **Chats** lists
  them all, the latest first, each with the notebooks it touched; typing
  searches their titles and text, and a notebook can be chosen to see
  only its chats; one can be put in the bin from there. A page says how
  many chats it was in, beside its tags; choosing that lists them. A
  file made by a chat opens that chat from its menu, and the chat lists
  the files and pages it made, **Made here**, each opened from there.
* **Its id a ULID**, as every file of the notes folder is named by one;
  the chats kept in the preferences before are given one as they move.
* **Taken up on the computer it was had on.** The agent keeps its side
  of a chat on the computer it ran on (`computer`). On another, the chat
  is read as it was, and something asked there starts the agent anew,
  as ADR 58 already says when the agent cannot take it up.

### Taken over by the agent's own app

**A chat can be opened in its agent's own app**: **Open in Claude Code**
or **Open in opencode**, beside the chat's model. The app keeps the
chat, lets go of its own session with the agent — not while the agent
is at work — and starts a terminal in the agents' folder
(`<support>/chat`) running

* `claude --resume <conversation> --mcp-config <the notes' server>
  --allowedTools mcp__aantekening`, the server given as in the app; or
* `opencode --session <conversation>`, with `OPENCODE_CONFIG` naming
  settings written for the chat (`chat/handover/<id>.json`) that give it
  the notes' server.

The server is started as for the chat in the app, `aantekening-mcp
--notes <folder> --chat <id> --touched <file>`, so what the agent reads,
makes and changes in the terminal is still the chat's
(`AgentKind.inOwnApp`).

* **The terminal is the computer's.** On Linux, a terminal named in
  **Settings › Files › Chats**, as it is run — `alacritty -e` — else the
  one `$TERMINAL` names, else `xdg-terminal-exec`, else the first of
  foot, kitty, alacritty, ghostty, wezterm, gnome-terminal, konsole,
  xfce4-terminal and xterm found; on macOS, Terminal, given a script; on
  Windows, the console.
* **The chat shows it is away**: "Continued in Claude Code", with
  **Take back**. Asking in the app meanwhile is not possible, so that two
  programs never write one conversation.
* **What was said there comes back.** Taking it back reads the agent's
  own record — Claude Code's
  `~/.claude/projects/<folder>/<conversation>.jsonl`, `opencode session
  export` for opencode — and adds to the transcript what it holds past
  the questions the app has (`continued`); the app goes on from there.
  The chat in the app stays the whole of it. A record that cannot be
  read is said to be, and the agent still remembers what was said.

## Consequences

* The notes folder gets two folders, `files/` and `chats/`. A build
  before this one reads only the folders it knows, so it leaves them
  alone, but it does not show files or chats, and a page it exports
  leaves them out.
* What a transcript holds becomes part of the folder's format, with a
  `format` of its own to be raised as the chat shows more.
* Two computers going on with one chat at once leave a sync service's
  copy, which becomes a chat of its own, as a page's copy does.
* Reading Claude Code's record of a conversation relies on a file that
  is not published for others, as its stream of JSON already is
  (ADR 58): a release that changes it needs the reader to follow.
* Chats in the notes are in their backups, and synced: what was said to
  an agent goes wherever the notes go. An export of a notebook holds its
  files — what each holds now — but not its chats, which belong to no
  notebook.
* The schema of the index goes to version 8: `files`, `file_assets`,
  `file_search`, `chats`, `chat_notes` and `chat_search`. An asset a file
  holds or held is not collected as unused.

## Left for later

* **What the agent is given, shown**: the page open as a mark above the
  line asked in, taken away with a click, and other pages or sections
  added from the picker.
* **A file older than its notes**: a file made from pages changed since
  is marked so, and asking again opens its chat.
* **A pane of a notebook's files**, as a table — name, kind, chat, pages,
  date — and files and chats on the timeline (ADR 55).
* **Choosing the agent, model and effort** as one control, searched as
  it is typed, with favourites, presets and a notebook's own default.
* **A section's count of chats**, as a page has one.
* **A PDF of the files placed on a new page**, to be written on.
* **A file attached to a page moved among its section's files.** A file
  dropped on a page is still attached there (ADR 20); one dropped on the
  pages column is one of the section's files.
* **opencode's record read with certainty**: its export is read as far
  as it is understood, and was not checked against a long conversation.
