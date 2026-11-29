---
title: "menu Group"
description: "Creates a group box: a frame with a caption that holds other controls; the controls created after it go into it."
kind: subcommand
category: menu
syntax: "menu Group {name} {x} {y} {width} {height} {text}"
menuLogic: ['1.6']
origin: reforged
related: ["menu Panel", "menu Radio", "menu SetProp", "menu SetDef", "menu Get", "menu Set"]
aliases: ["group box", "groupbox", "fieldset", "caption frame"]
---

`menu Group` creates a group box: a thin frame with a caption on its top edge, holding other controls. It
works like [`menu Panel`](/commands/menu/panel/), with a frame and a title. It is a Reforged addition to the
[1.6 `menu`](/commands/menu/versions/), and real EasyUO ignores the line.

## Parameters

| Parameter | Meaning |
|---|---|
| `name` | The group box's name. |
| `x`, `y` | Position inside the current [default parent](/commands/menu/setdef/). |
| `width`, `height` | Size in pixels, frame and caption included. |
| `text` | The caption: the rest of the line, which can be empty. `$` stays a `$`. |

The caption uses the current [`menu Font`](/commands/menu/font/name/) settings. The box takes the
[default colour](/commands/menu/getdef/).

## Description

- **Controls created after it go into it**, as with a panel. This lasts until another form, panel, group
  box or [page](/commands/menu/page/), [`menu SetDef parent`](/commands/menu/setdef/),
  [`menu PopDef`](/commands/menu/popdef/) or [`menu Clear`](/commands/menu/clear/).
- **Positions inside it are counted from inside the frame, below the caption.** A control at `0 0` sits
  just inside the left edge and under the caption, not on the frame. How much room the caption takes
  depends on its font, so a bigger caption moves what is inside down with it.
  [`menu GetProp`](/commands/menu/getprop/) `left` and `top` of a control inside still read the numbers it
  was given.
- **What happens to the group box happens to its contents:** hiding it with
  [`menu SetProp`](/commands/menu/setprop/) `{name} visible #false` hides them, moving it moves them, and
  [`menu Delete`](/commands/menu/delete/) removes them.
- [Radio buttons](/commands/menu/radio/) in one group box form their own group.
- **The caption:**
  - [`menu Get`](/commands/menu/get/) `{name}` returns it, and [`menu Set`](/commands/menu/set/)
    `{name} {text}` changes it;
  - `menu GetProp {name} text` and `menu SetProp {name} text {text}` do the same.
- **Its other properties:**
  - `color` is the background inside it;
  - `fontcolor`, `fontname`, `fontsize` and `fontstyle` are the caption's;
  - it also has `enabled`, `visible`, `tooltip`, `left`, `top`, `width`, `height` and `parent`;
  - it has no `alignment`.

  See [`menu GetProp`](/commands/menu/getprop/).
- **A line that creates nothing:** too few words, a position or size that is not a number, or a negative
  size.

## Example

```euo
menu Window Size 290 130
menu Group size 10 5 130 80 Size
menu Radio small 10 5 100 20 #true Small
menu Radio large 10 30 100 20 #false Large
menu SetDef parent form0
menu Group speed 150 5 130 80 Speed
menu Radio slow 10 5 100 20 #true Slow
menu Radio fast 10 30 100 20 #false Fast
menu SetDef parent form0
menu Button ok 105 95 80 25 OK
menu Show
set #MenuButton N/A
while #MenuButton <> ok
  wait 1
menu Get small
set %small #MenuRes
menu Get slow
display ok Small: %small Slow: #MenuRes
halt
```

The two pairs of radio buttons are independent, because each pair has its own group box.

## Reforged notes

- `menu Group` is new in EasyUO Reforged.
- **In a script that uses it:** it is one of the sub-commands only the 1.6 `menu` has, so the script runs
  under that one by itself. Under [`menu Reforge Mode 1.5`](/commands/menu/reforge/mode/) the line does
  nothing.
- **In real EasyUO:** 1.5 and 1.6 skip the line, so the controls after it go into the window or panel that
  was the default parent before it.
