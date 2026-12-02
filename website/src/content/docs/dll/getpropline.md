---
title: "GetPropLine"
description: "Reads one line of the item the last `ScanPropLines` read, counting from 0 (the name)."
kind: dll-method
category: method
syntax: "Call GetPropLine index"
needsClient: true
related: ["Prop", "#PropRes", "dll:ScanPropLines"]
aliases: ["UO.GetPropLine"]
---

Reads one line of the item the last `ScanPropLines` read, counting from 0 (the name). Returns nil (nothing) when there is no such line.

## Parameters

| Parameter | Type | Meaning |
|---|---|---|
| `index` | number | Position in the list, counting from 0. |

## Returns

In this order, from stack position 1:

| Value | Type | Meaning |
|---|---|---|
| `cliloc` | number | The line's cliloc number; 0 for a line known only from its text. |
| `text` | string | The line as `#Property` shows it. |
| `values` | string | Its values as the shard sent them, separated by tabs; a value that is a cliloc is `#` and its number. |

:::note
Texts are one byte per letter, like `Property`'s strings. The script's `prop get` gives a `#` value as that cliloc's text; here it stays a number, the same in every client language. See [`prop`](/commands/prop/#values).
:::
