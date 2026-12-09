---
title: "#GumpElemArgs"
description: "What follows the selected gump element's kind in the gump's layout: its numbers in the layout's order, the text last."
kind: variable
category: gumps
access: ro
type: string
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemKind", "#GumpElemText"]
aliases: ["gump layout", "gump element arguments", "gump args"]
---

`#GumpElemArgs` is the element [`gump elem`](/commands/gump/#gump-elem) selected as the gump's layout has it, after
its [`#GumpElemKind`](/variables/gumpelemkind/): its numbers in the layout's order, separated by spaces, then its
text. `button 50 150 4005 4007 1 0 1` is read as `#GumpElemKind` `button` and `#GumpElemArgs`
`50 150 4005 4007 1 0 1`. Each kind's order is in [Kinds and their arguments](/commands/gump/#kinds-and-their-arguments).

- The text is last, on one line: line breaks and tabs are spaces, and spaces at its end are dropped.
- A `checkbox`'s or `radio`'s state is the one the shard sent.
- An `htmlgump`'s colour, when the shard sent one, goes around the text as `<BASEFONT COLOR=#rrggbb>…</BASEFONT>`.

Reads `N/A` for an `htmlgump` on a client build whose HTML texts are not mapped. Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.

## Example

```euo
scangumps
gump read
for %i 1 #GumpElemCnt
{
  gump elem %i
  log #GumpElemKind #GumpElemArgs
}
halt
```
