---
title: "#GenericGumpRes"
description: "The answer of the last gump generic line: ok, noclient, none, notgeneric, unsupported or gone after gump generic read; ok or none after gump generic elem."
kind: variable
category: genericgump
access: ro
type: string
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemCnt", "ScanGumps", "#GumpIndex"]
aliases: ["gump result", "gump generic read result"]
---

`#GenericGumpRes` holds the answer of the last [`gump generic`](/commands/gump/) line:

| Line | `#GenericGumpRes` |
|---|---|
| `gump generic read` | `ok`, `noclient`, `none` (no gump selected), `notgeneric` (not a server gump), `unsupported` (this client build is not mapped) or `gone` (closed or replaced since `scangumps`). |
| `gump generic elem {n}` | `ok`, or `none` when there is no element `n`. |

A `gump` line with another word after `gump` or after `generic`, or none, leaves `N/A`. Reads `N/A` before the first
`gump` line of a run.

## Example

```euo
scangumps
gump generic read
if #GenericGumpRes = gone
{
  scangumps
  gump generic read
}
log #GenericGumpRes #GenericGumpElemCnt
halt
```
