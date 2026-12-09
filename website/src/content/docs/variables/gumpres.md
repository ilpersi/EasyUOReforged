---
title: "#GumpRes"
description: "The answer of the last gump line: ok, noclient, none, notgeneric, unsupported or gone after gump read; ok or none after gump elem."
kind: variable
category: result
access: ro
type: string
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemCnt", "ScanGumps", "#GumpIndex"]
aliases: ["gump result", "gump read result"]
---

`#GumpRes` holds the answer of the last [`gump`](/commands/gump/) line:

| Line | `#GumpRes` |
|---|---|
| `gump read` | `ok`, `noclient`, `none` (no gump selected), `notgeneric` (not a server gump), `unsupported` (this client build is not mapped) or `gone` (closed or replaced since `scangumps`). |
| `gump elem {n}` | `ok`, or `none` when there is no element `n`. |

A `gump` line with another word, or none, leaves `N/A`. Reads `N/A` before the first `gump` line of a run.

## Example

```euo
scangumps
gump read
if #GumpRes = gone
{
  scangumps
  gump read
}
log #GumpRes #GumpElemCnt
halt
```
