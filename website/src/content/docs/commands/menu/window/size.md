---
title: "menu Window Size"
description: "Sets the size of the menu window."
kind: subcommand
category: menu
menuLogic: ['1.5', '1.6']
syntax: "menu Window Size {width} {height}"
related: ["menu Show", "menu Window Title"]
source: wiki
---

`menu Window Size` sets the size of the menu window's inside, in pixels: the area controls are placed in,
without the title bar and borders. Under the 1.6 logic, a window with a
[status bar](/commands/menu/status/) (Reforged only) is taller by the bar, below that area.

## Example

```euo
menu Clear
menu Window Size 300 200
menu Text t 10 10 This window is 300 x 200 inside.
menu Show
halt
```
