---
title: "menu SetProp"
description: "Changes a property of a menu control or window: show or hide it, move it, recolour it, give it a tooltip."
kind: subcommand
category: menu
syntax: "menu SetProp {name} {property} {value...}"
menuLogic: ['1.6']
related: ["menu GetProp", "menu SetDef", "menu Set", "menu Form"]
aliases: ["property", "change property", "tooltip"]
credits: ['scriptuo']
---

`menu SetProp` changes one property of a control, or of a window made by [`menu Form`](/commands/menu/form/)
(the main window is `form0`). The properties are listed on [`menu GetProp`](/commands/menu/getprop/).

## Parameters

| Parameter | Meaning |
|---|---|
| `name` | The control or window. |
| `property` | Which property; not case-sensitive. |
| `value` | The new value; for text properties, the rest of the line. |

## Description

- **Text** properties (`text`, `tooltip`, `fontname`) take the rest of the line.
- **Numbers** must be written as numbers. A colour name such as `red` counts as 0, which is black: use
  `$0000FF` for red.
- **Yes/no** properties: `#true`, or any number other than 0, is yes.
- **`parent`** moves the control into another window, panel, [group box](/commands/menu/group/) or
  [page](/commands/menu/page/) by its name, keeping its `left` and `top`. A page goes only into another
  [tab control](/commands/menu/tabs/), and nothing else goes into a tab control.
  A label or an image cannot hold controls; neither can the control itself.
- **`width` and `height` of a form** set the size of its inside, exactly. With a
  [status bar](/commands/menu/status/), `height` is the space above it, and the window is taller by the bar.
- **A memo** ([`menu Memo`](/commands/menu/memo/), Reforged only) also has `wordwrap` and `scrollbars`:
  `menu SetProp notes wordwrap #true` breaks its long lines at the right edge.
- **A group box** ([`menu Group`](/commands/menu/group/), Reforged only): `text` is its caption, and the font
  properties are the caption's.
- **A tab control** ([`menu Tabs`](/commands/menu/tabs/), Reforged only): `page` shows another page and
  `tabposition` moves the tabs. On **a page**, `visible` hides or shows its tab.
- **A progress bar** ([`menu Progress`](/commands/menu/progress/), Reforged only): `position` (kept between
  `min` and `max`), `min` and `max` (a range that cannot be is ignored), `barcolor` and `smooth`.
- **A status bar** ([`menu Status`](/commands/menu/status/), Reforged only): `text` is what it says, and
  `parent` moves it only to another window that has no status bar.
- **`popup`** (Reforged only), on any control or window: the name of a [popup](/commands/menu/popup/) to
  open on a right-click; nothing after it detaches the popup.
- **A menu item** ([`menu Item`](/commands/menu/item/), Reforged only): `text`, `enabled`, `visible` and
  `checked`. Its `parent` changes nothing.

## Example

```euo
menu Form opts 300 200 200 100 Options
menu Button ok 60 60 80 25 OK
menu SetProp ok tooltip Saves the options and closes the window
menu SetProp ok fontstyle 1
menu SetProp opts color $C0FFC0
menu SetProp opts visible #true
set #MenuButton N/A
while #MenuButton = N/A
  wait 1
menu SetProp opts visible #false
halt
```
