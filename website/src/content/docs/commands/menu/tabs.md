---
title: "menu Tabs"
description: "Creates a tab control: several pages in one place of the window, one shown at a time; menu Page adds the pages."
kind: subcommand
category: menu
syntax: "menu Tabs {name} {x} {y} {width} {height}"
menuLogic: ['1.6']
origin: reforged
related: ["menu Page", "menu Panel", "menu Group", "menu Get", "menu Set", "menu SetProp"]
aliases: ["tab control", "page control", "tabs", "pages", "notebook"]
---

`menu Tabs` creates a tab control: a row of tabs above an area that shows one page at a time. Clicking a
tab shows its page. The tab control starts empty; [`menu Page`](/commands/menu/page/) adds its pages, and
the controls created after a page go onto it. It is a Reforged addition to the
[1.6 `menu`](/commands/menu/versions/), and real EasyUO ignores the line.

## Parameters

| Parameter | Meaning |
|---|---|
| `name` | The tab control's name. |
| `x`, `y` | Position inside the current [default parent](/commands/menu/setdef/). |
| `width`, `height` | Size in pixels, tabs included. |

The tabs' captions use the current [`menu Font`](/commands/menu/font/name/) settings. The tab row takes the
[default colour](/commands/menu/getdef/).

## Description

- **The tab control itself holds only pages.**
  - It does not become the default parent, so the controls created right after `menu Tabs` still go
    where they went before.
  - `menu SetProp {control} parent {name}` and `menu SetDef parent {name}` naming the tab control change
    nothing: name one of its pages instead.
- **The page shown:**
  - [`menu Get`](/commands/menu/get/) `{name}` returns its number: 1 for the first page, 0 when the
    tab control has no page;
  - [`menu Set`](/commands/menu/set/) `{name} {number}` shows another one, and so does
    `menu SetProp {name} page {number}`;
  - a number that is not a page changes nothing;
  - the first page added is shown until something else is.
- **A click on a tab changes nothing in [`#MenuButton`](/variables/menubutton/).** Read the page with
  `menu Get` when the script needs it.
- **`tabposition`** puts the tabs on one side: 0 at the top (as created), 1 at the bottom, 2 on the
  left, 3 on the right. On the left and right Windows writes the captions sideways, which needs a
  TrueType font, such as Arial, the default. A page's inside always starts beside the tabs.
- **What happens to the tab control happens to its pages:** hiding it, moving it, and
  [`menu Delete`](/commands/menu/delete/), which removes the pages with everything on them.
- **Its other properties:**
  - `color` is the tab row's background;
  - `fontname`, `fontsize` and `fontstyle` are the captions';
  - it also has `enabled`, `visible`, `tooltip`, `left`, `top`, `width`, `height` and `parent`.

  It has no `fontcolor`: Windows writes the captions in the system's text colour. See
  [`menu GetProp`](/commands/menu/getprop/).
- **A line that creates nothing:** too few words, a position or size that is not a number, or a negative
  size.

## Example

```euo
menu Window Size 300 200
menu Tabs options 10 10 280 145
menu Page general options General
menu Check sound 10 10 150 20 #true Play sounds
menu Page speed options Speed
menu Radio slow 10 10 100 20 #true Slow
menu Radio fast 10 35 100 20 #false Fast
menu SetDef parent form0
menu Button ok 110 165 80 25 OK
menu Show
set #MenuButton N/A
while #MenuButton <> ok
  wait 1
menu Get options
set %page #MenuRes
menu Get fast
display ok Page shown: %page - fast: #MenuRes
halt
```

Each page holds its own controls, and the radio buttons on the *Speed* page form their own group.
`menu SetDef parent form0` sends the OK button back to the main window.

## Reforged notes

- `menu Tabs` and [`menu Page`](/commands/menu/page/) are new in EasyUO Reforged.
- **In a script that uses them:** they are among the sub-commands only the 1.6 `menu` has, so the
  script runs under that one by itself. Under [`menu Reforge Mode 1.5`](/commands/menu/reforge/mode/)
  the lines do nothing.
- **In real EasyUO:** 1.5 and 1.6 skip the lines, so the controls of every page land on top of each
  other, in the window or panel that was the default parent before them.
