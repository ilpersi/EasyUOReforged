---
title: "#GenGumpElemCnt"
description: "How many elements the last gump generic read found: buttons, texts, pictures and the rest; 0 unless it answered ok."
kind: variable
category: gengump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenGumpRes", "#GenGumpElemKind"]
aliases: ["gump element count", "number of elements"]
---

`#GenGumpElemCnt` is how many elements the last [`gump generic read`](/commands/gump/#gump-generic-read) found in the server gump,
a group's children included. [`gump generic elem`](/commands/gump/#gump-generic-elem) picks them, from `1` to `#GenGumpElemCnt`.

It is `0` before any `gump generic read`, and after one that did not answer `ok`.

## Example

```euo
scangumps
gump generic read
for %i 1 #GenGumpElemCnt
{
  gump generic elem %i
  log %i #GenGumpElemKind
}
halt
```
