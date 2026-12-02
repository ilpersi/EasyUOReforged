---
title: "#PropRes"
description: "The answer of the last prop line: a property line's text or value, a count, a position, a cliloc number, or how many items a filter kept."
kind: variable
category: result
access: ro
type: string
origin: reforged
needsClient: true
related: ["Prop", "#FindProp", "#Property", "ScanProps"]
aliases: ["prop result", "property result", "property value"]
---

`#PropRes` holds the answer of the last [`prop`](/commands/prop/) line:

| Line | `#PropRes` |
|---|---|
| `prop count` | How many lines the item's tooltip has; `0` when it has none. |
| `prop get` | The line's text, or the value asked for. |
| `prop find` | The position of the line found, or `0`. |
| `prop cliloc` | The line's cliloc number. |
| `prop filter` | How many of the found items it kept. |

It is `N/A` before the first `prop` line of a run, and after a line with a missing or wrong word, or that asks
for a line or a value the item doesn't have. A value can be empty (a line such as *Exceptional* has one empty
value), so to know whether an item has a line, test `#PropRes <> N/A`.

A text keeps its spaces in `#PropRes`, as [`#Property`](/variables/property/) does, and a later line that uses
`#PropRes` gets it as one word.

`#PropRes` has its own variable so that a `prop` line doesn't overwrite [`#Property`](/variables/property/),
[`#FindProp`](/variables/findprop/) or [`#Result`](/variables/result/).

## Example

```euo
finditem * C_ , #BackpackID
if #FindCnt > 0
{
  for #FindIndex 1 #FindCnt
  {
    prop get #FindID 1060639 1        ; durability now
    set %now #PropRes
    prop get #FindID 1060639 2        ; durability most
    if %now <> N/A
      log #FindID durability %now of #PropRes
  }
}
halt
```

## Reforged notes

New in EasyUO Reforged, with [`prop`](/commands/prop/). Without a client the `prop` line is skipped and
`#PropRes` keeps its value.
