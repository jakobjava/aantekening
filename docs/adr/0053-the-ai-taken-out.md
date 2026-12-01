# 53. The AI taken out of the app

**Status:** accepted; supersedes ADRs 17, 25, 43 and 44, and the AI of
ADRs 40 and 41

## Context

The app had an AI of its own (ADR 17): a pane on glass beside the page,
its own mode, answers citing the notes, study sets — summaries,
flashcards with spaced repetition, quizzes, key terms — made from study
profiles (ADR 25), and podcasts of the notes (ADR 43). It was the largest
part of the app: a package of 12,500 lines, 9,900 more in the app, two
settings pages, four tables in the index, two kinds of file in the notes
folder, and three dependencies — `flutter_secure_storage` for the API keys,
which needs libsecret on Linux, `audioplayers` for the podcasts, which
needs GStreamer, and `markdown` for the answers.

The person it was made for does not use it. What they do instead is save
a notebook as a PDF, which carries its text (ADR 52), and give it to an AI
of their choosing. What they want next is an agent that reads the notes
where they are and writes summaries of them: a server of the Model Context
Protocol, outside the app, not a chat inside it.

## Decision

**The AI goes, all of it.** The `aantekening_ai` package; the AI's pane,
its mode, Ctrl+J and the `a` key that opened it; its settings and the
podcasts'; *Ask AI* in the menu of a notebook, section or page; the tab
that showed the AI in place of its page (a tab saved so opens on its
page); its icons. What the PDF export shares with it stays and moves to
`files/`: the text boxes laid out off the screen (`offscreen_text.dart`).
`PageDigest`, which takes a page apart for a machine to read, stays in
the core: the PDF's text is read through it, and so will the server's be.

**The index lets go of what the AI made** (schema version 7):
`ai_threads`, `ai_turns`, `ai_items` and `ai_reviews` are dropped, and
with them their triggers, and what of them waited to be written to the
folder or was remembered as written. So is `embeddings`, set aside for
semantic search in the first schema and never filled. The migrations
before it are left as they were, so an index of any age is brought up to
date through them.

**The notes folder no longer has conversations or kept items.**
`EntityKind` is a notebook, a section or a page; the folders
`conversations/` and `kept/` are neither read nor written, and are not
taken for damaged. They are not deleted either: the folder is synced, so
deleting them here would delete them on every computer, and they are all
that is left of what the AI made. The person deletes them when they
choose.

**Linux needs GTK and nothing else of the system's.** Without the three
dependencies, the Arch package depends on neither libsecret nor
GStreamer, and the builds install neither.

## Consequences

* Conversations, kept study sets and how their cards were learnt are gone
  from the app. Their JSON stays in the folder's `conversations/` and
  `kept/` until deleted, and in the backups made before; backups made
  since leave those folders out.
* API keys an older build put in the system's keychain stay there, read by
  nothing; the keychain's own tools take them out.
* A computer sharing the folder and still running an older build goes on
  writing conversations there, which this one leaves alone.
* Ctrl+J and `a` in normal mode do nothing now, free for something else.
* The canvas benchmark's measures of the AI's pane went with it.
* Reading the notes is for programs outside the app, through the packages
  that need no Flutter (`_core`, `_store`, `_interchange`); the server is
  in the roadmap.
