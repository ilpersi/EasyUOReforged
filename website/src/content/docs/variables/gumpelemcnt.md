---
title: "#GumpElemCnt"
description: "How many elements the last gump read found: buttons, texts, pictures and the rest; 0 unless it answered ok."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpRes", "#GumpElemKind"]
aliases: ["gump element count", "number of elements"]
---

`#GumpElemCnt` is how many elements the last [`gump read`](/commands/gump/#gump-read) found in the server gump,
a group's children included. [`gump elem`](/commands/gump/#gump-elem) picks them, from `1` to `#GumpElemCnt`.

It is `0` before any `gump read`, and after one that did not answer `ok`.

## Example

```euo
scangumps
gump read
for %i 1 #GumpElemCnt
{
  gump elem %i
  log %i #GumpElemKind
}
halt
```
