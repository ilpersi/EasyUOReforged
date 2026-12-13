---
title: "GetPix"
description: "Reads the colour of a pixel of the client window."
kind: dll-method
category: method
syntax: "Call GetPix x y"
needsClient: true
related: ["SavePix", "#PixCol"]
aliases: ["UO.GetPix"]
---

Reads the colour of a pixel of the client window.

## Parameters

| Parameter | Type | Meaning |
|---|---|---|
| `x` | number | X position. |
| `y` | number | Y position. |

## Returns

In this order, from stack position 1:

| Value | Type | Meaning |
|---|---|---|
| `colour` | number | In `$BBGGRR` order. |

:::note
The client window can be covered by other windows, but not minimized. Where Windows can't give the pixels of `client_beta.exe` (seen with NVIDIA graphics cards), it reads a picture of the client window, as [`savepix`](/commands/savepix/#reforged-notes) does.
:::
