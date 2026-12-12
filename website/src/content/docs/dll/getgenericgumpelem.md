---
title: "GetGenericGumpElem"
description: "Reads one element of the gump the last `ReadGenericGump` read, counting from 0."
kind: dll-method
category: method
syntax: "Call GetGenericGumpElem index"
needsClient: true
related: ["Gump", "#GenericGumpElemKind", "dll:ReadGenericGump"]
aliases: ["UO.GetGenericGumpElem"]
---

Reads one element of the gump the last `ReadGenericGump` read, counting from 0. A value a script reads as `N/A` is nil in its slot, so there are always sixteen values. Returns a single nil when there is no such element.

## Parameters

| Parameter | Type | Meaning |
|---|---|---|
| `index` | number | Position in the list, counting from 0. |

## Returns

In this order, from stack position 1:

| Value | Type | Meaning |
|---|---|---|
| `kind` | string | The layout word, as `#GenericGumpElemKind`: `button`, `text`, `htmlgump`, ... |
| `x` | number | Left edge inside the gump, in pixels. |
| `y` | number | Top edge inside the gump, in pixels. |
| `width` | number | In pixels. |
| `height` | number | In pixels. |
| `page` | number | The page it is on; 0 = every page. |
| `group` | number | Its radio group. |
| `id` | number | What a click sends back: buttons, checkboxes, radios, text entries. |
| `art` | number | Its gump or tile art; a button's or checkbox's first art. |
| `art2` | number | A button's pressed art, a checkbox's or radio's ticked art. |
| `hue` | number | A text's colour, a picture's hue; an HTML text's colour, 0 when the shard sent none. |
| `state` | boolean | A checkbox or radio: true when ticked now. |
| `text` | string | Its text as the client keeps it, markup included. |
| `plain` | string | The same, an HTML text's markup removed. |
| `tooltip` | number | Its tooltip cliloc. |
| `args` | string | What follows the kind word in the gump's layout, the text last, as `#GenericGumpElemArgs`. |

:::note
Texts are UTF-8, as `GetBuff`'s. See [`gump`](/commands/gump/) for what each kind keeps.
:::
