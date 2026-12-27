# 77. Several chats at work at once

**Status:** accepted 27 December 2026. Goes on from
[ADR 58](0058-a-chat-with-the-agents-on-this-computer.md) and
[ADR 76](0076-the-chat-alone-in-a-tab.md), whose one conversation at a time it
takes back

## Context

There was one chat. Going to another one, or to another agent, stopped the agent
at work, after asking whether it should. Yet an agent may be at work for minutes,
which is when one has something else to ask: opencode, while Claude Code makes a
sheet of exercises.

## Decision

* **Each chat has an agent of its own**, found by the chat's id, at work whether
  the chat is in view or not. No chat is stopped by leaving it: only by **Stop**,
  by putting it in the bin, and with the app. Nothing is asked any more.
* **A chat's tab says which chat it shows**, and is kept so. A chat is in one tab
  at most.
* **The next chat takes the place of the one in view**, so that one is not left
  with a tab for every question. A chat at work keeps its tab. In an empty tab a
  chat is always a new one.
* **Another agent is another chat**, begun in the place of this one, with what was
  typed. If nothing has been asked yet it is the same chat with another agent.
* **A mark says how a chat is while one is elsewhere**: a grey ring at work, a
  yellow dot once it asks something or is done and not yet looked at. It is on its
  tab, on the picture of its tab, and in the list of chats; Space says how many.
  It stands still.
* **An agent with nothing to do is let go of** ten minutes after its last answer
  if no tab has its chat. It is a program that takes its share of the computer,
  and takes up the chat again when next asked.
* **Agents take turns at writing in the notes.** Each has its own
  `aantekening-mcp`, which reads what changed in the notes folder and then writes.
  Two doing so at once each wrote a page the other had not read, and left other
  versions of it behind. Now one holds a lock on a file beside the index while it
  reads and writes, and the next waits, for a moment. This holds for agents
  outside the app too.

## Consequences

* Two agents may change the same page, one after the other. Each change is marked
  as its agent's and can be undone, as before (ADR 59).
* While an agent and the person write on one page at the same moment, the app
  still keeps the agent's version as a copy.
* Each agent at work costs memory and, with some, money. There is no limit on how
  many: the marks say how many there are.
* Closing the app stops them all; what they had said by then is kept.
