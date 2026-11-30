---
title: "menu Item"
description: "Adds an item to a window's menu bar, to a popup menu, or under another item as a sub-menu; a click puts its name in #MenuButton."
kind: subcommand
category: menu
syntax: "menu Item {name} {owner} {text}"
menuLogic: ['1.6']
origin: reforged
related: ["menu Popup", "#MenuButton", "menu SetProp", "menu Get"]
aliases: ["menu bar", "main menu", "menu item", "menubar", "sub-menu", "submenu"]
---

`menu Item` adds an item to a menu, at the end. It is a Reforged addition to the
[1.6 `menu`](/commands/menu/versions/), and real EasyUO ignores the line.

## Parameters

| Parameter | Meaning |
|---|---|
| `name` | The item's name. A click puts it in [`#MenuButton`](/variables/menubutton/). |
| `owner` | Where it goes: a window's name for its menu bar, a [popup](/commands/menu/popup/)'s name, or another item's name to make a sub-menu. |
| `text` | What it says: the rest of the line, written as it is. `&` before a letter makes it the item's key: Alt and that letter open it. Windows underlines that letter once Alt is pressed, or always if its "underline access keys" setting is on. `-` alone makes a separator line. |

## Description

- **A menu bar:**
  - The first item whose owner is a window makes that window's menu bar.
  - The window keeps the inside size it had, and grows by the bar, so the controls keep their places and
    the window's `height` ([`menu GetProp`](/commands/menu/getprop/)) is still the inside.
  - Deleting its last item, or hiding every item, takes the bar away again, and the window gets shorter
    by it. Showing an item brings the bar back.
- **A sub-menu:** an item whose owner is another item opens from it. An item that has sub-items only
  opens them: a click on it writes nothing to `#MenuButton`.
- **A click** on any other item puts its name in [`#MenuButton`](/variables/menubutton/), as a button
  click does. A disabled item can't be clicked.
- **Its text:** [`menu Set`](/commands/menu/set/) `{name} {text}` changes it, and
  [`menu Get`](/commands/menu/get/) `{name}` returns it. `menu SetProp {name} text` and
  `menu GetProp {name} text` do the same.
- **Its other properties,** with [`menu SetProp`](/commands/menu/setprop/) and `menu GetProp`:
  - `enabled` greys it out;
  - `visible` hides it;
  - `checked` shows a check mark beside it. A click doesn't change the check mark: the script sets it.
  - `parent` reads its owner: the window, the popup, or the item it is under. Setting it changes nothing.

  It has no colour, font, position or size: Windows draws menus in the system's own look.
- **[`menu Delete`](/commands/menu/delete/)** `{name}` removes it with its sub-items. Deleting its window
  or its popup removes it too.
- **A line that creates nothing:** too few words, or an owner that is not a window, a popup or an item.

## Example

```euo
menu Window Size 260 80
menu Text info 10 10 Pick something from the menu.
menu Item game form0 &Game
menu Item new game &New
menu Item line game -
menu Item quit game &Quit
menu Item help form0 &Help
menu Item about help &About
menu SetProp new checked #true
menu Show
set #MenuButton N/A
waitfor #MenuButton <> N/A 30s
if #MenuButton = about
  menu Set info EasyUO Reforged menus.
if #MenuButton = quit
  halt
wait 2s
halt
```

The window gets a menu bar with *Game* and *Help*. *Game* opens a menu with *New* (checked), a separator
and *Quit*.

## Reforged notes

- `menu Item` is new in EasyUO Reforged.
- **In a script that uses it:** it is among the sub-commands only the 1.6 `menu` has, so the script runs
  under that one by itself. Under [`menu Reforge Mode 1.5`](/commands/menu/reforge/mode/) the line does
  nothing.
- **In real EasyUO:** 1.5 and 1.6 skip the line, and its `menu Set` lines change nothing.
