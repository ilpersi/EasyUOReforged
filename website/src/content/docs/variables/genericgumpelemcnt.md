---
title: "#GenericGumpElemCnt"
description: "How many elements the last gump generic read found: buttons, texts, pictures and the rest; 0 unless it answered ok."
kind: variable
category: genericgump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpRes", "#GenericGumpElemKind"]
aliases: ["gump element count", "number of elements"]
---

`#GenericGumpElemCnt` is how many elements the last [`gump generic read`](/commands/gump/#gump-generic-read) found in the server gump,
a group's children included. [`gump generic elem`](/commands/gump/#gump-generic-elem) picks them, from `1` to `#GenericGumpElemCnt`.

It is `0` before any `gump generic read`, and after one that did not answer `ok`.

## Example

```euo
scangumps
gump generic read
for %i 1 #GenericGumpElemCnt
{
  gump generic elem %i
  log %i #GenericGumpElemKind
}
halt
```
