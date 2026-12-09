---
title: "#GumpElemHue"
description: "The colour of the selected gump element: a text's hue, a picture's hue, an HTML text's colour."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemKind", "#GumpElemArgs"]
aliases: ["gump element colour", "gump element color", "text hue"]
---

`#GumpElemHue` is the colour of the element [`gump elem`](/commands/gump/#gump-elem) selected, a decimal number:

- a `text`'s, `croppedtext`'s or `textentry`'s hue;
- a `gumppic`'s, `tilepic`'s or `picinpic`'s hue, `0` for none;
- a `buttontileart`'s tile hue;
- an `htmlgump`'s colour, as the client keeps it (15-bit RGB), when the shard sent one, else `0`.

Reads `N/A` for buttons, checkboxes, radios, `resizepic`, `gumppictiled`, `checkertrans` and `group`, and for an
`htmlgump` on a client build whose HTML texts are not mapped. Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
