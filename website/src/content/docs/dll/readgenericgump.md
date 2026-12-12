---
title: "ReadGenericGump"
description: "Reads what one server gump of the list `ScanGumps` made holds, like `gump generic read`: `index` is its position in that list, counting from 0."
kind: dll-method
category: method
syntax: "Call ReadGenericGump index"
needsClient: true
related: ["Gump", "#GenericGumpRes", "dll:GetGenericGumpElem", "dll:ScanGumps"]
aliases: ["UO.ReadGenericGump"]
---

Reads what one server gump of the list `ScanGumps` made holds, like `gump generic read`: `index` is its position in that list, counting from 0. Read the elements with `GetGenericGumpElem`.

## Parameters

| Parameter | Type | Meaning |
|---|---|---|
| `index` | number | Position in the list, counting from 0. |

## Returns

In this order, from stack position 1:

| Value | Type | Meaning |
|---|---|---|
| `count` | number | How many elements; 0 unless the result is `ok`. |
| `page` | number | The page the gump shows; nil unless the result is `ok`. |
| `result` | string | `ok`, `noclient`, `none` (no such window), `notgeneric` (not a server gump), `unsupported` (this client build is not mapped) or `gone` (closed or replaced since `ScanGumps`). |
