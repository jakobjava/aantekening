# 58. A chat with the agents on this computer

**Status:** accepted; follows ADRs 53 and 54

## Context

The AI was taken out of the app (ADR 53): it had its own pane, its own
keys to models kept in the system's keychain, and a package of its own,
and the person it was made for did not use it. What they used instead
was an agent — Claude Code — reading the notes through `aantekening-mcp`
(ADR 54), in a terminal beside the app.

They asked next for a chat inside the app, with the agents they already
have: Claude Code, and opencode, which reaches any model through a
provider such as Requesty. Not with a model's API: no key is to be kept
by the app. Other agents may follow — Codex, Gemini CLI — but are not
used now.

## Decision

**The chat talks with an agent installed on this computer, run as a
program of its own**, as an editor does. The app keeps no key and makes
no request to a model: the agent is signed in as it is in a terminal,
and uses its own settings, models and tools.

**A package without Flutter, `aantekening_agent`**, holds the
conversation with an agent, whichever it is:

* `AgentSession` — started, asked one thing at a time, stopped, closed —
  tells what the agent does as `AgentEvent`s: pieces of its answer and of
  its thinking, the tools it calls, what it asks leave for, what can be
  chosen about it (its model, how hard it thinks), and that its turn is
  over or went wrong.
* `AcpSession` speaks the **Agent Client Protocol**, which editors talk
  to agents in: JSON-RPC over the agent's standard input and output.
  opencode speaks it (`opencode acp`); so do Gemini CLI, and Codex and
  Claude Code through adapters. The app offers the agent nothing of its
  own — no files read or written for it, no terminals — so the agent does
  that work itself, as it does in a terminal.
* `ClaudeCodeSession` speaks **Claude Code's own stream of JSON**, as its
  SDK runs it (`--print`, `--input-format` and `--output-format
  stream-json`): its answer as it is written, and its requests for leave
  sent to the app to answer (`--permission-prompt-tool stdio`). Claude
  Code has no mode of the Agent Client Protocol of its own, and the
  adapter that gives it one would need Node beside it.
* `AgentKind` lists the agents: what each is called, the program it is
  and the protocol it speaks. **Another agent that speaks the Agent
  Client Protocol is one more entry**, its program and the arguments
  that start it so; nothing else changes.
* `Transcript` folds the events into what is shown, in order: what was
  asked, the answer, thinking, each tool call as it goes on, leave asked
  and how it was answered, and what went wrong.

**Each agent is given the notes**: `aantekening-mcp`, found beside the
app as a release has it, or on the path, started with the notes folder
the app has open. Claude Code may use its tools without asking; reading
the notes and making pages in them is what it is there for. The agent
works in a folder of the app's own (`chat/` beside its preferences),
which holds what it is told of where it is — that it is in a chat in the
app, that it reads the notes through those tools, that it writes
Markdown with formulas in LaTeX, and that what it writes into the notes
is a page — in `AGENTS.md`, read by opencode and most agents, and
`CLAUDE.md`, read by Claude Code. Each question is sent with a line the
person does not see, saying which page is open.

**The chat floats beside the page**, as the search line does: it is not
a dialog, so the page can be read and worked on while the agent answers.
Ctrl+J opens and closes it (the key the old AI's pane had, left free by
ADR 53). The agent is started as the chat first opens, so its models can
be chosen before anything is asked; the model chosen is kept, for each
agent, and set again in the next chat. Chats are kept, the last 50, in
the app's preferences, and listed under **Chats**; one chosen again is
taken up where it was left — Claude Code started with `--resume`,
opencode with the protocol's `session/resume` or `session/load` — and
if the agent cannot, the chat says it begins anew. Claude Code's effort
is set only as it starts (`--effort`): choosing it starts it again, the
conversation taken up. Leaving a chat the agent is at work in is asked
first.

**The answer is Markdown**, read with the `markdown` package and set by
the app: headings, lists, quotations, code, tables, links, and formulas
— `$…$`, `\(…\)`, `$$…$$`, `\[…\]` — typeset by `MathView`. A `$`
followed or preceded by a space begins or ends no formula, so a price is
not one.

## Consequences

* The app works with the agents as they are installed and signed in;
  one that is not installed or not signed in is said to be, with where
  to get it or how to sign in.
* An agent started from a menu has less of a path than in a terminal:
  its program is looked for where installers put it too (`~/.local/bin`,
  `~/.opencode/bin`, npm's folder on Windows).
* What the agent does on this computer beyond the notes — commands,
  files — it does as it does in a terminal, asking leave as its own
  settings say; the chat shows each request, and the person answers it.
* Claude Code's stream of JSON is the protocol of its SDK, not one
  published for others; a release that changes it would need
  `ClaudeCodeSession` to follow.
* A chat is kept by the app as it was shown, and by the agent in its own
  record; if the agent's record is gone, the chat is shown but not
  remembered by the agent.
