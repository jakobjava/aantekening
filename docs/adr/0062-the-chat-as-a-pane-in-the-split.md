# 62. The chat as a pane in the split

**Status:** accepted; revises ADR 58's floating pane; first step of the
layout ADR 61 left for later. The graph and the settings stand beside the page
as the chat does since [ADR 74](0074-graph-and-settings-beside-the-page.md)

## Context

The chat (ADR 58) floated over the page at the window's side, as the
search line does. But in revising, the chat is half the work, not an
interruption: the page and the conversation are about as important as
each other, and should share the window rather than one lie over the
other. The window can already be split between two tabs (Space w v / s),
which the person works with from the keyboard. Asked where the chat should
go, the user answered: "a pane in the split, of course". No permanent
sidebar — the chat comes when asked for and goes again.

## Decision

**The chat is a tab.** A tab holds a page, or the chat (`NoteTab.chat`);
there is one chat tab at most, named **Chat** — with the chat's title,
once it has one — on the status line. Being a tab, it is shown as any tab
is: beside a page in the split, or alone, and Alt+H / J / K / L, Alt+1–9
and Ctrl+Tab reach it as they reach pages.

**Ctrl+J shows it beside the page.** With no chat tab, Ctrl+J opens one
after the tab showing and splits the window side by side between the two,
the chat on the right with the keys. Shown already, Ctrl+J gives it the
keys; having them, Ctrl+J closes it, and the page beside it takes the
window. Closing it ends nothing: the agent goes on, and the chat is there
as it was when opened again. Esc in the chat gives the keys back to the
page beside it, the chat staying in view.

**The notes are the page beside the chat.** What works on the notes — the
picker, the search, Back and Forward, the page told to the agent as open —
goes by the tab the notes are worked in (`TabsState.notes`): the one
showing, or, the chat showing, the page beside it. A page opened from the
chat opens in that pane, and takes the keys; the chat alone, it opens in a
tab of its own beside the chat.

**On the board, and no wider than reads well.** The pane is the board,
with no rule round it; the conversation is set no wider than 760 points,
in the middle of a wider pane, as the chat alone shows it.

**A window too small for both shows one.** Where either side of a split
would be narrower than 320 points (or, one above the other, lower than
220), only the one with the keys is shown, the other a key away. This
holds for two pages as for a page and the chat.

## Consequences

- The chat no longer floats, and is no longer moved or sized by hand: the
  line between the panes sizes it, as it does two pages. Its place in
  **Settings → Layout → Panes** goes.
- The chat's tab is kept with the tabs between sessions; opened again, the
  chat starts its agent as the window opens.
- The chat tab is not among the closed tabs Ctrl+Shift+T reopens: Ctrl+J
  opens it again.
- Showing the chat beside a page that was split with another takes that
  other's place; the other stays a tab.
