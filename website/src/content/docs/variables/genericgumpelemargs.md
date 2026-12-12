---
title: "#GenericGumpElemArgs"
description: "What follows the selected gump element's kind in the gump's layout: its numbers in the layout's order, the text last."
kind: variable
category: genericgump
access: ro
type: string
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemKind", "#GenericGumpElemText"]
aliases: ["gump layout", "gump element arguments", "gump args"]
---

`#GenericGumpElemArgs` is the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected as the gump's layout has it, after
its [`#GenericGumpElemKind`](/variables/genericgumpelemkind/): its numbers in the layout's order, separated by spaces, then its
text. `button 50 150 4005 4007 1 0 1` is read as `#GenericGumpElemKind` `button` and `#GenericGumpElemArgs`
`50 150 4005 4007 1 0 1`. Each kind's order is in [Kinds and their arguments](/commands/gump/#kinds-and-their-arguments).

- The text is last, on one line: line breaks and tabs are spaces, and spaces at its end are dropped.
- A `checkbox`'s or `radio`'s state is the one the shard sent.
- An `htmlgump`'s colour, when the shard sent one, goes around the text as `<BASEFONT COLOR=#rrggbb>…</BASEFONT>`.

Reads `N/A` for an `htmlgump` on a client build whose HTML texts are not mapped. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.

## Example

```euo
scangumps
gump generic read
for %i 1 #GenericGumpElemCnt
{
  gump generic elem %i
  log #GenericGumpElemKind #GenericGumpElemArgs
}
halt
```
