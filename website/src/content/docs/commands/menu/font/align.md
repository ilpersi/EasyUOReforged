---
title: "menu Font Align"
description: "Sets how the text of labels and check boxes created after it is aligned."
kind: subcommand
category: menu
menuLogic: ['1.5', '1.6']
syntax: "menu Font Align {left|center|right}"
related: ["menu Text", "menu Check"]
source: wiki
---

`menu Font Align` sets the alignment for the controls created after it:

- for a [text label](/commands/menu/text/), `right` makes its text end at the label's x instead of
  starting there: the label grows to the left, also when [`menu Set`](/commands/menu/set/) changes the
  text later. With several lines, the lines line up on that side, or in the middle with `center`;
- for a [check box](/commands/menu/check/), `right` puts the caption on the left of the box.

The default is `left`.

## Examples

```euo
menu Clear
menu Window Size 200 60
menu Font Align center
menu Text info 10 10 First line$second line, longer
menu Show
halt
```

Captions that end at x 70, beside values that start at x 80:

```euo
menu Clear
menu Window Size 200 60
menu Font Align right
menu Text t1 70 10 Name:
menu Text t2 70 30 Skill:
menu Font Align left
menu Text v1 80 10 Mining
menu Text v2 80 30 100.0
menu Show
halt
```
