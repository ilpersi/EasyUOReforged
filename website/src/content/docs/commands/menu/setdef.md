---
title: "menu SetDef"
description: "Changes one of the defaults new menu controls are created with, such as the window or panel they go into."
kind: subcommand
category: menu
syntax: "menu SetDef {key} {value...}"
menuLogic: ['1.6']
related: ["menu GetDef", "menu PushDef", "menu PopDef", "menu SetProp"]
aliases: ["default", "defaults"]
credits: ['scriptuo']
---

`menu SetDef` changes one of the defaults the controls created after it take. The keys are listed on
[`menu GetDef`](/commands/menu/getdef/). Controls that already exist keep what they have; change those with
[`menu SetProp`](/commands/menu/setprop/).

## Description

- `menu SetDef parent {name}` makes new controls go into that window, panel,
  [group box](/commands/menu/group/) or [page](/commands/menu/page/). `form0` is the main window. A tab
  control is not one: name one of its pages.
- `fontname` takes the rest of the line. The others take one value.
- Numbers must be written as numbers: a colour name such as `red`, or `right` for the alignment, counts as
  0. The [`menu Font`](/commands/menu/font/name/) sub-commands accept names and set the same defaults.

## Example

```euo
menu Window Size 220 120
menu Panel tools 10 10 200 60
menu SetProp tools color $FFE0C0
menu Button a 5 5 60 25 One
menu SetDef parent form0
menu Button b 10 80 60 25 Two
menu Show
halt
```

`a` goes into the panel; `b`, after `menu SetDef parent form0`, into the main window.
