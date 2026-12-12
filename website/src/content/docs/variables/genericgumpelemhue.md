---
title: "#GenericGumpElemHue"
description: "The colour of the selected gump element: a text's hue, a picture's hue, an HTML text's colour."
kind: variable
category: genericgump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemKind", "#GenericGumpElemArgs"]
aliases: ["gump element colour", "gump element color", "text hue"]
---

`#GenericGumpElemHue` is the colour of the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected, a decimal number:

- a `text`'s, `croppedtext`'s or `textentry`'s hue;
- a `gumppic`'s, `tilepic`'s or `picinpic`'s hue, `0` for none;
- a `buttontileart`'s tile hue;
- an `htmlgump`'s colour, as the client keeps it (15-bit RGB), when the shard sent one, else `0`.

Reads `N/A` for buttons, checkboxes, radios, `resizepic`, `gumppictiled`, `checkertrans` and `group`, and for an
`htmlgump` on a client build whose HTML texts are not mapped. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
