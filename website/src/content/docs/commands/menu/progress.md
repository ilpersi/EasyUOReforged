---
title: "menu Progress"
description: "Creates a progress bar that shows how far something has got, from 0 to 100 unless you change its range."
kind: subcommand
category: menu
syntax: "menu Progress {name} {x} {y} {width} {height}"
menuLogic: ['1.6']
origin: reforged
related: ["menu Set", "menu Get", "menu SetProp", "menu GetProp"]
aliases: ["progress bar", "progressbar", "gauge", "percent bar"]
---

`menu Progress` creates a progress bar: a box that fills from the left as a value goes from its minimum to
its maximum. It is created from 0 to 100, empty. It is a Reforged addition to the
[1.6 `menu`](/commands/menu/versions/), and real EasyUO ignores the line.

## Parameters

| Parameter | Meaning |
|---|---|
| `name` | The bar's name. |
| `x`, `y` | Position inside the current [default parent](/commands/menu/setdef/). |
| `width`, `height` | Size in pixels. |

## Description

- **How far it is filled:**
  - [`menu Set`](/commands/menu/set/) `{name} {number}` sets the position, and
    [`menu Get`](/commands/menu/get/) `{name}` returns it;
  - `menu SetProp {name} position {number}` and `menu GetProp {name} position` do the same;
  - a number below the minimum counts as the minimum, and one above the maximum as the maximum;
  - `menu Set` of something that is not a whole number changes nothing.
- **Its range:**
  - `min` and `max`, with [`menu SetProp`](/commands/menu/setprop/), set the two ends, 0 and 100 as
    created;
  - a `min` above the current `max`, or a `max` below the current `min`, changes nothing, so set the end
    that makes room first;
  - when the range shrinks past the position, the position moves with it.
- **Its colours:**
  - `color` is the background (the [default colour](/commands/menu/getdef/) as created);
  - `barcolor` is the filled part (the system's highlight colour as created, `-16777203`).

  Both are numbers in Windows' order, `$BBGGRR`.
- **`smooth`** `#true` fills it as one solid bar. As created, Windows draws the filled part as a row of
  blocks.
- **Clicking it does nothing:** [`#MenuButton`](/variables/menubutton/) does not change.
- **Its other properties:** `enabled`, `visible`, `tooltip`, `left`, `top`, `width`, `height` and
  `parent`. It has no text and no font. See [`menu GetProp`](/commands/menu/getprop/).
- **A line that creates nothing:** too few words, a position or size that is not a number, or a negative
  size.

## Example

```euo
menu Window Size 300 90
menu Text label 10 10 Loading...
menu Progress loading 10 35 280 20
menu SetProp loading smooth #true
menu SetProp loading barcolor 32768
menu Show
for %i 0 100
{
  menu Set loading %i
  wait 1
}
menu Set label Done.
wait 2s
halt
```

The bar fills in green in about five seconds.

## Reforged notes

- `menu Progress` is new in EasyUO Reforged.
- **In a script that uses it:** it is among the sub-commands only the 1.6 `menu` has, so the script runs
  under that one by itself. Under [`menu Reforge Mode 1.5`](/commands/menu/reforge/mode/) the line does
  nothing.
- **In real EasyUO:** 1.5 and 1.6 skip the line, and its `menu Set` lines change nothing.
