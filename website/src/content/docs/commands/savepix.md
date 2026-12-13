---
title: "SavePix"
description: "Reads the colour of a pixel into #PixCol and a numbered slot for cmppix."
kind: command
category: client
syntax: "savepix {x} {y} {slot} [colour]"
needsClient: true
sets: ["#PixCol"]
related: ["CmpPix", "#PixCol"]
aliases: ["pixel", "read pixel"]
dll: GetPix
changed: true
source: wiki
---

`savepix` reads the colour of the pixel at `x`, `y` in the client window. It stores it in
[`#PixCol`](/variables/pixcol/) and in a numbered slot, together with the position, for
[`cmppix`](/commands/cmppix/) to compare later.

## Parameters

| Parameter | Meaning |
|---|---|
| `x`, `y` | Position in the client window. |
| `slot` | Slot number, `0` to `1000`. |
| `colour` | Optional. Store this colour instead of reading the screen; `#PixCol` is not changed. |

The client window can be covered by other windows, but not minimized.

## Example

```euo
; remember the colour under the mouse in slot 1
savepix #CursorX #CursorY 1
display ok Colour #PixCol saved
halt
```

## Reforged notes

- On some PCs Windows can't give the pixels of `client_beta.exe` the way EasyUO 1.5 reads them: with the beta on an
  NVIDIA graphics card, every pixel read as the same grey (or as the window behind the client), so pixel-reading
  scripts such as KalOCR found nothing. The first time a script reads a pixel of a client that draws with OpenGL
  (`client_beta.exe`), Reforged checks whether Windows gives the client's real pixels. Where it doesn't, Reforged
  reads that client from a picture of its window instead. The check makes that first read take about a tenth of a
  second longer, and runs again now and then.
- Such a picture takes 60 to 100 ms and is reused for 30 ms. With a high [`#LPC`](/variables/lpc/), a script
  reads many pixels from each picture, about as fast as where Windows gives the pixels. At the default `#LPC`, or
  with a [`wait`](/commands/wait/) between reads, each read takes a new picture and is that much slower. After a
  `wait`, the next read always takes a new picture, so a script waiting for a colour to change sees the change.
- Where Windows gives the real pixels (the beta on most PCs), nothing changes: the same colours at the same speed.
  `client.exe` is never checked and never read from a picture (a picture of its window would make it flash grey for
  a moment), so it reads exactly as in EasyUO 1.5.
- [`cmppix`](/commands/cmppix/) and `uo.dll`'s [`GetPix`](/dll/getpix/) read pixels the same way.
