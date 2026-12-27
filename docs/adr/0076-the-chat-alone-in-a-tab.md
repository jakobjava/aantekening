# 76. The chat may have a tab to itself

**Status:** accepted 27 December 2026. Goes on from
[ADR 62](0062-the-chat-as-a-pane-in-the-split.md) and
[ADR 74](0074-graph-and-settings-beside-the-page.md)

## Context

The chat was a tab, but was treated as a part of the page's. Its key brought it
beside the page from wherever it was, or closed it. Alone in the window it could
only be had by splitting and then undoing the split, the next press of its key
undid that again, and Esc did nothing there: the field kept the keys, and there
was no way to the menu but Ctrl+Space. Yet many a conversation is about no one
page.

## Decision

* **The chat stands beside a page or has a tab to itself, and stays what it
  is.** Space C, also in Space w and at the chat's head, turns the one into the
  other. The tabs keep which it was.
* **Its key opens it beside the page, always**, also if it had a tab to itself,
  and in an empty tab. At first it went to the tab the chat had, and took an
  empty one; so once alone it was always alone, which was not what was wanted.
* **In a tab to itself its key goes back to the page** and closes nothing; q,
  the cross and Ctrl+W close it, as any tab.
* **Space opens the menu there while nothing is typed**, also beside the page.
  No question begins with a space, and the menu is where all else is.
* **Esc leaves the field there**, there being no page to go to, and the chat has
  keys as the graph has: Space, /, : and ?, j and k along what was said, i to
  write. After a click on what was said no key but Space is a command, since
  what is typed then was most likely meant for the field.
* **It is in the same frame as the graph and the settings**, so its head goes the
  whole width of its window; the conversation is no wider than reads well.
* **Space p has the pages, in the chat too.** The chats kept have their own
  button, c, and Ctrl+Shift+E.

## Consequences

* No page is open beside it there, so the agent is told of none; @ adds one.
* A page opened from it opens beside it, as before: a page is mostly opened from
  a chat to be read along with it.
* There is one conversation at a time still, in one tab. Several at once would
  each need an agent at work. (Since [ADR 77](0077-several-chats-at-work-at-once.md)
  each has one.)
* The graph and the settings are about the page beside them and are not offered a
  tab to themselves, though undoing the split in one leaves it alone.
