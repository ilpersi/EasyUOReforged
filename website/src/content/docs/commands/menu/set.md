---
title: "menu Set"
description: "Changes the text or state of a control."
kind: subcommand
category: menu
menuLogic: ['1.5', '1.6']
menuDiffers: true
credits: ['scriptuo']
syntax: "menu Set {name} {value}"
related: ["menu Get", "menu Combo", "menu List"]
source: wiki
---

`menu Set` changes a control:

| Control | What changes |
|---|---|
| [Edit](/commands/menu/edit/) | Its text. |
| [Memo](/commands/menu/memo/) | Its text; `$` starts a new line. |
| [Text](/commands/menu/text/) | Its text; `$` does **not** start a new line here. |
| [Button](/commands/menu/button/) | Its caption. |
| [Check](/commands/menu/check/) | Checked with any number other than 0 (`#true`), unchecked with `0` (`#false`). |
| [Group](/commands/menu/group/) (1.6 only, Reforged) | Its caption; `$` stays a `$`. |
| [Tabs](/commands/menu/tabs/) (1.6 only, Reforged) | The page shown: `2` shows the second page. A number that is not a page changes nothing. |
| [Page](/commands/menu/page/) (1.6 only, Reforged) | The caption on its tab; `$` stays a `$`. |
| [Progress](/commands/menu/progress/) (1.6 only, Reforged) | Its position, kept between its `min` and `max`. Anything but a whole number changes nothing. |
| [Status](/commands/menu/status/) (1.6 only, Reforged) | Its text; `$` stays a `$`. |
| [Item](/commands/menu/item/) (1.6 only, Reforged) | Its text; `$` stays a `$`. |

Drop-down lists and list boxes are changed with [`menu Combo`](/commands/menu/combo/) and
[`menu List`](/commands/menu/list/) instead. If several controls share the name, all of them change.

## Example

```euo
menu Clear
menu Window Size 180 70
menu Text status 10 10 Waiting...
menu Check loot 10 35 150 20 #true Loot corpses
menu Show
wait 40
menu Set status Looting...
menu Set loot #false
halt
```

## 1.5 and 1.6

- **1.5:** changes every control with that name.
- **1.6:** changes the one control the name belongs to, and also sets [radio buttons](/commands/menu/radio/):
  `1` checks one. `$` stays as written in both.
