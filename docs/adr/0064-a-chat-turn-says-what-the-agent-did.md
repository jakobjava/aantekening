# 64. A chat turn says what the agent did

**Status:** accepted; builds on ADR 58, 59 and 62

## Context

The chat showed the conversation item by item: the question, every
thought, every tool called — a line each — and the answer. In a turn of
any length the answer was lost among the agent's steps, and nothing said
what it had come to: which pages it read, which it changed. The chat
should read as Claude.ai's does — a question, an answer — while keeping
what this app has that Claude.ai has not: the agent works in the notes.
Claude Code and opencode both reach the notes through `aantekening-mcp`,
so the same view serves both.

## Decision

**The conversation is shown turn by turn.** A turn is a question and all
that came of it, up to the agent's turn ending, which the transcript now
keeps (`ChatDone`): how long it took, why it ended, and the pages and
files it read, made and changed in it — what `aantekening-mcp` logged for
the chat, less what it had logged before the question.

**One line says what the agent did.** While it works, how long and what
it is doing now, from the tool it last called; once done, what that came
to, in words: "Worked for 41 s: read 2 pages, searched your notes twice,
changed Exercise sheet 8". The notes' own tools are known by how their
names end, whichever agent prefixes them. A click unfolds the steps — the
thoughts and tool lines as they were shown before. Leave asked for, and
problems, are never folded away.

**What it changed is a click away.** Beneath the answer, **changed** and
**made** name the pages; a changed page opens beside the chat with the
agent's changes marked (ADR 59), so it is kept or undone there.

**The last answer can be copied, asked again, or its question changed.**

**A question is about pages, shown above the field.** The page open goes
with it unless left out; others are added by **@** or a button, chosen as
Go to chooses. The agent is told each.

## Consequences

The transcript keeps when each question was asked and how each turn
ended; chats kept before have neither, and show "Worked" without a time.
Copying as LaTeX, putting an answer on the page, and keys to step from
turn to turn (the concept's y, Y, p, j/k) are left for later.
