---
title: "menu GetProp"
description: "Reads a property of a menu control or window, such as its position, text or colour, into #MenuRes."
kind: subcommand
category: menu
syntax: "menu GetProp {name} {property}"
menuLogic: ['1.6']
sets: ["#MenuRes"]
related: ["menu SetProp", "menu GetDef", "menu Get"]
aliases: ["property", "read property"]
credits: ['scriptuo']
---

`menu GetProp` puts one property of a control, or of a window made by [`menu Form`](/commands/menu/form/)
(the main window is `form0`), into [`#MenuRes`](/variables/menures/).
[`menu SetProp`](/commands/menu/setprop/) changes them.

## Parameters

| Parameter | Meaning |
|---|---|
| `name` | The control or window. |
| `property` | One of the properties below; not case-sensitive. |

Text comes back as it is, numbers in decimal, and yes/no as `-1` / `0`. When the control or the property
does not exist, `#MenuRes` is left as it was.

## Properties

| Property | What it is | Kind | Controls |
|---|---|---|---|
| `alignment` | Text alignment: 0 left, 1 right, 2 centre | number | text, check, radio |
| `barcolor` | The filled part's colour (the system's highlight as created). Reforged only | number | progress |
| `checked` | Checked or not; for an item, its check mark | yes/no | check, radio, item |
| `color` | Background colour | number | all but image, popup, item |
| `enabled` | Can be used | yes/no | all but status, popup |
| `fontcolor` | Text colour | number | all but form, panel, image, tabs, page, progress, status |
| `fontname` | Font | text | all but form, panel, image, page, progress |
| `fontsize` | Font size in points | number | all but form, panel, image, page, progress |
| `fontstyle` | Sum of 1 bold, 2 italic, 4 underline, 8 strike-out | number | all but form, panel, image, page, progress |
| `height`, `width` | Size; for a form, of its inside (above its status bar) | number | all but page, status |
| `left`, `top` | Position, inside the parent (on the screen for a form) | number | all but page, status |
| `min`, `max` | The two ends of its range (0 and 100 as created); a min above max, or a max below min, is ignored. Reforged only | number | progress |
| `parent` | Name of the window, panel, group box, page or tab control it is in; for an item its owner, for a popup its window (read only for both) | text | all but form |
| `popup` | The popup a right-click on it opens, or nothing. Reforged only | text | all but popup, item |
| `position` | How far it is filled, kept between `min` and `max`. Reforged only | number | progress |
| `page` | The page shown: 1 for the first, 0 with no page. Reforged only | number | tabs |
| `smooth` | One solid bar instead of blocks (off as created). Reforged only | yes/no | progress |
| `scrollbars` | Its scroll bars: 0 none, 1 horizontal, 2 vertical, 3 both (as created). Reforged only | number | memo |
| `text` | The label, caption or title; an edit's or a memo's contents (a memo's line breaks as `$`) | text | form, text, button, edit, memo, check, radio, group, page, status, item |
| `tabposition` | Where the tabs are: 0 top (as created), 1 bottom, 2 left, 3 right. Reforged only | number | tabs |
| `tooltip` | The hint shown when the mouse rests on it | text | all but popup, item |
| `visible` | Shown or hidden; for a page, its tab | yes/no | all but popup |
| `wordwrap` | Long lines break at the right edge instead of scrolling sideways (off as created). Reforged only | yes/no | memo |

`scrollbars` and `wordwrap` belong to [`menu Memo`](/commands/menu/memo/), a Reforged addition that EasyUO 1.6
does not have. A memo that wraps shows no horizontal bar, whatever `scrollbars` says.

A group box ([`menu Group`](/commands/menu/group/), also a Reforged addition) has a panel's properties plus
its caption: `text`, and the caption's font in `fontcolor`, `fontname`, `fontsize` and `fontstyle`.

A tab control ([`menu Tabs`](/commands/menu/tabs/), Reforged) has `page` and `tabposition` of its own; its
font is the tabs' captions', and it has no `fontcolor`. A page ([`menu Page`](/commands/menu/page/),
Reforged) fills its tab control, so it has no position or size; its `text` is its tab's caption.

A progress bar ([`menu Progress`](/commands/menu/progress/), Reforged) has `min`, `max`, `position`,
`barcolor` and `smooth` of its own, and no text or font.

A status bar ([`menu Status`](/commands/menu/status/), Reforged) has no position or size: it sits at the
bottom of its window, whose `height` stays the space above it. Its `text` is what it says; it has no
`fontcolor` and no `enabled`, since Windows draws its text in the system's colour either way.

A menu item ([`menu Item`](/commands/menu/item/), Reforged) has `text`, `enabled`, `visible`, `checked` and
a read-only `parent`, and nothing else: Windows draws menus in its own look. A popup
([`menu Popup`](/commands/menu/popup/), Reforged) has only `parent`. Every control and window has `popup`.

Colours are numbers in Windows' order, `$BBGGRR`. System colours come back as negative numbers:
the standard button colour, `btnface`, is `-16777201`.

## Example

```euo
menu Edit name 10 10 120 Bob
menu Show
menu GetProp name width
set %w #MenuRes
menu GetProp name text
display ok The field is %w pixels wide and says #MenuRes
halt
```

## Notes

These are quirks of EasyUO 1.6, kept as they are:

- A check box's `alignment` reads 0 when its text is on the right and 1 when it is on the left; a radio
  button's the other way round.
- `parent` of a control whose window or panel has no name (one created with a name already taken) gives
  the last text any `menu GetProp` or [`menu GetDef`](/commands/menu/getdef/) returned, not an empty value.
