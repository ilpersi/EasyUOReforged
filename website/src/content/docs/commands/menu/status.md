---
title: "menu Status"
description: "Docks a status bar with one line of text at the bottom of a menu window, which grows to make room for it."
kind: subcommand
category: menu
syntax: "menu Status {name} {text}"
menuLogic: ['1.6']
origin: reforged
related: ["menu Set", "menu Get", "menu SetProp", "menu Window Size"]
aliases: ["status bar", "statusbar", "status line", "bottom bar"]
---

`menu Status` docks a status bar at the bottom of a window: a strip with one line of text, as many
programs have. It is a Reforged addition to the [1.6 `menu`](/commands/menu/versions/), and real EasyUO
ignores the line.

## Parameters

| Parameter | Meaning |
|---|---|
| `name` | The bar's name. |
| `text` | What it says: the rest of the line, written as it is. It may be left out. |

## Description

- **Where it goes:** at the bottom of the window that holds the current
  [default parent](/commands/menu/setdef/). It goes on the window even when the default parent is a panel,
  a group box or a tab page inside it, and it does not become the default parent itself.
- **The window grows by its height,** so the controls keep their places:
  - the window's `height` ([`menu GetProp`](/commands/menu/getprop/), [`menu SetProp`](/commands/menu/setprop/),
    [`menu Window Size`](/commands/menu/window/size/)) stays the space above the bar;
  - hiding the bar (`visible #false`) or deleting it makes the window shorter again, and showing it makes the
    window taller.
- **One per window:** a second `menu Status` on a window that has one creates nothing.
- **Its text:**
  - [`menu Set`](/commands/menu/set/) `{name} {text}` changes it, and [`menu Get`](/commands/menu/get/)
    `{name}` returns it;
  - `menu SetProp {name} text` and `menu GetProp {name} text` do the same;
  - a `$` stays a `$`.
- **Its look:**
  - `color` is the background (the [default colour](/commands/menu/getdef/) as created);
  - the font's name, size and style are the [default font's](/commands/menu/font/name/) as created;
  - a bigger font makes the bar taller, and the window with it.
  - The text is always drawn in the system's text colour, so the bar has no `fontcolor`. A disabled bar
    looks the same as an enabled one, so it has no `enabled` either.
- **`parent`** moves it to another window, one that has no status bar yet. A panel or any other control as
  its parent changes nothing.
- **Its other properties:** `visible` and `tooltip`. It has no position or size of its own.
- **Clicking it does nothing:** [`#MenuButton`](/variables/menubutton/) does not change.

## Example

```euo
menu Window Size 260 80
menu Button go 10 10 100 25 Start
menu Status state Press Start
menu Show
set #MenuButton N/A
while #MenuButton = N/A
  wait 1
if #MenuButton = go
{
  for %i 1 5
  {
    menu Set state Working, step %i of 5
    wait 10
  }
  menu Set state Done.
  wait 2s
}
halt
```

The window shows a Start button above a status bar that reads *Press Start*; after a click the bar counts
the five steps.

## Reforged notes

- `menu Status` is new in EasyUO Reforged.
- **In a script that uses it:** it is among the sub-commands only the 1.6 `menu` has, so the script runs
  under that one by itself. Under [`menu Reforge Mode 1.5`](/commands/menu/reforge/mode/) the line does
  nothing.
- **In real EasyUO:** 1.5 and 1.6 skip the line, and its `menu Set` lines change nothing.
