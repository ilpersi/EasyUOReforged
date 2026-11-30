---
title: "menu Popup"
description: "Makes a popup menu that opens with a right-click on the controls or windows it is attached to."
kind: subcommand
category: menu
syntax: "menu Popup {name}"
menuLogic: ['1.6']
origin: reforged
related: ["menu Item", "menu SetProp", "#MenuButton"]
aliases: ["popup menu", "context menu", "right-click menu", "right click"]
---

`menu Popup` makes a popup menu: the menu that opens where you right-click. It is a Reforged addition to the
[1.6 `menu`](/commands/menu/versions/), and real EasyUO ignores the line.

## Parameters

| Parameter | Meaning |
|---|---|
| `name` | The popup's name. |

## Description

- **Its items** come from [`menu Item`](/commands/menu/item/) with the popup's name as their owner. A
  click on one puts its name in [`#MenuButton`](/variables/menubutton/).
- **Attaching it:** [`menu SetProp`](/commands/menu/setprop/) `{control} popup {name}` makes a right-click
  on that control open it.
  - A window takes one too: `menu SetProp form0 popup {name}` opens it on a right-click anywhere in the
    window, also over a control that has no popup of its own.
  - `menu SetProp {control} popup`, with nothing after it, detaches it.
  - `menu GetProp {control} popup` reads the name of the popup attached, or nothing.
  - One popup can be attached to many controls.
- **It belongs to a window:** the one that holds the current [default parent](/commands/menu/setdef/).
  `menu GetProp {name} parent` reads it. Deleting that window deletes the popup.
- **[`menu Delete`](/commands/menu/delete/)** `{name}` removes it with its items, and detaches it from
  every control.
- A popup with no items doesn't open. It has no properties of its own besides `parent`.
- A script can't open a popup itself: only a right-click does.

## Example

```euo
menu Window Size 200 70
menu Button loot 10 10 120 25 Loot
menu Popup lootmenu
menu Item all lootmenu Take &all
menu Item gold lootmenu Take &gold
menu SetProp loot popup lootmenu
menu Show
set #MenuButton N/A
waitfor #MenuButton <> N/A 30s
display ok You picked #MenuButton
halt
```

A click on *Loot* puts `loot` in `#MenuButton`. A right-click opens the popup instead, and its items
give `all` or `gold`.

## Reforged notes

- `menu Popup` is new in EasyUO Reforged.
- **In a script that uses it:** it is among the sub-commands only the 1.6 `menu` has, so the script runs
  under that one by itself. Under [`menu Reforge Mode 1.5`](/commands/menu/reforge/mode/) the line does
  nothing.
- **In real EasyUO:** 1.5 and 1.6 skip the line.
