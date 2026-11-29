---
title: "menu Page"
description: "Adds a page to a tab control; the controls created after it go onto it."
kind: subcommand
category: menu
syntax: "menu Page {name} {tabs} {text}"
menuLogic: ['1.6']
origin: reforged
related: ["menu Tabs", "menu Panel", "menu SetDef", "menu Get", "menu Set", "menu Delete"]
aliases: ["tab page", "tab sheet", "add tab"]
---

`menu Page` adds a page at the end of a [tab control](/commands/menu/tabs/), with a tab that shows its
caption. It is a Reforged addition to the [1.6 `menu`](/commands/menu/versions/), and real EasyUO ignores
the line.

## Parameters

| Parameter | Meaning |
|---|---|
| `name` | The page's name. |
| `tabs` | The name of the tab control it goes into. When that is not a tab control, nothing is created. |
| `text` | The caption on its tab: the rest of the line, which can be empty. `$` stays a `$`. |

## Description

- **Controls created after it go onto it**, as with a [panel](/commands/menu/panel/). This lasts
  until another form, panel, group box or page, [`menu SetDef parent`](/commands/menu/setdef/),
  [`menu PopDef`](/commands/menu/popdef/) or [`menu Clear`](/commands/menu/clear/).
- **A page fills its tab control.**
  - It has no position or size of its own: `left`, `top`, `width` and `height` don't exist for it.
  - Positions on it are counted from its inside, which starts beside the tabs.
- **Only one page of a tab control is shown at a time.**
  - Adding a page does not show it: the first page added stays shown.
  - The tab control's [`menu Get`](/commands/menu/get/) and [`menu Set`](/commands/menu/set/) read and
    change the page shown (see [`menu Tabs`](/commands/menu/tabs/)).
- **`visible`** hides or shows its tab: `menu SetProp {name} visible #false` takes the tab away, and
  when that page was shown, another one is.
- **The caption:**
  - `menu Get {name}` returns it, and `menu Set {name} {text}` changes it;
  - `menu GetProp {name} text` and `menu SetProp {name} text {text}` do the same.
- **Its other properties:**
  - `color` is the background inside it; `enabled` and `tooltip` work as for any control;
  - `parent` reads its tab control. Another tab control's name moves the page there, with everything
    on it. A page goes into nothing else: a form, a panel or another page changes nothing.
- [`menu Delete`](/commands/menu/delete/) `{name}` removes the page with everything on it.
- [Radio buttons](/commands/menu/radio/) on one page form their own group.

## Example

```euo
menu Window Size 260 170
menu Tabs book 10 10 240 120
menu Page first book One
menu Text t1 10 10 This is page one.
menu Page second book Two
menu Text t2 10 10 This is page two.
menu SetDef parent form0
menu Button next 90 140 80 25 Next
menu Show
set #MenuButton N/A
while #MenuButton <> next
  wait 1
menu Set book 2
menu SetProp first visible #false
wait 3s
halt
```

*Next* shows the second page and takes the first tab away.

## Reforged notes

`menu Page` is new in EasyUO Reforged, with [`menu Tabs`](/commands/menu/tabs/). Both are among the
sub-commands only the 1.6 `menu` has, so a script that uses them runs under that one by itself.
