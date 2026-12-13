---
title: "CmpPix"
description: "Runs a line or block depending on whether a saved pixel still has the same colour."
kind: command
category: client
syntax: "cmppix {slot} [t|f] [lines]"
needsClient: true
related: ["SavePix", "#PixCol"]
aliases: ["compare pixel", "pixel colour"]
changed: true
source: wiki
---

`cmppix` reads the pixel saved in a slot by [`savepix`](/commands/savepix/) again and compares it with the
colour saved there. Depending on the result, it runs the next line or block, or skips it, like an
[`if`](/commands/if/).

## Parameters

| Parameter | Meaning |
|---|---|
| `slot` | The slot `savepix` used, `0` to `1000`. |
| `t` / `f` | Optional. `t` (the default): run the next line or block when the colour is the **same**. `f`: run it when the colour is **different**. |
| `lines` | Optional. Without a block, how many of the following lines are controlled. Default: 1. |

As with `if`, a block's `{` has to be the very next line.

The client window can be covered by other windows, but not minimized.

## Example

```euo
; wait until the colour at 580,13 changes, then press Alt+F4
savepix 580 13 1
check:
cmppix 1 f
{
  key F4 alt
  halt
}
wait 5
goto check
```

## Reforged notes

- `cmppix` reads the pixel the way [`savepix`](/commands/savepix/#reforged-notes) does: on a PC where Windows can't
  give the pixels of `client_beta.exe` (seen with NVIDIA graphics cards), it reads them from a picture of the client
  window, so the comparison works there too. A picture is reused for 30 ms at most, and a [`wait`](/commands/wait/)
  always lasts longer, so a loop like the example sees every change. There each check takes a new picture, 60 to
  100 ms, so a loop with `wait 1` checks about 7 times a second instead of about 16. Everywhere else nothing changes.
