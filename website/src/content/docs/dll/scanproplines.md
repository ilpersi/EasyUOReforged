---
title: "ScanPropLines"
description: "Reads one item's property tooltip now, line by line, like the script's `prop`: from the client's tooltip cache, or asked for and waited for when the client doesn't have it yet."
kind: dll-method
category: method
syntax: "Call ScanPropLines id"
needsClient: true
related: ["Prop", "#PropRes", "dll:GetPropLine", "dll:Property"]
aliases: ["UO.ScanPropLines"]
---

Reads one item's property tooltip now, line by line, like the script's `prop`: from the client's tooltip cache, or asked for and waited for when the client doesn't have it yet. Read the lines with `GetPropLine`.

## Parameters

| Parameter | Type | Meaning |
|---|---|---|
| `id` | number | Object ID, as a number. |

## Returns

In this order, from stack position 1:

| Value | Type | Meaning |
|---|---|---|
| `count` | number | How many lines the tooltip has; 0 when it has none, or without a client. |

:::note
On a client where the tooltip cache can't be read, the lines come from `Property`'s text: cliloc 0, no values. [`prop`](/commands/prop/#common-property-lines) lists the common cliloc numbers.
:::
