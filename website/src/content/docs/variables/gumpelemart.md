---
title: "#GumpElemArt"
description: "The art of the selected gump element: a picture's gump or tile number, a button's normal art, a checkbox's art when off."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemArt2", "#GumpElemHue", "#GumpArt"]
aliases: ["gump element art", "gump element graphic"]
---

`#GumpElemArt` is the art of the element [`gump elem`](/commands/gump/#gump-elem) selected, as a decimal number as
the shard sends it (not the EUO format of [`#GumpArt`](/variables/gumpart/)): a `gumppic`'s, `resizepic`'s,
`gumppictiled`'s or `picinpic`'s gump art, a `tilepic`'s tile, a `button`'s art when not pressed, a `checkbox`'s or
`radio`'s art when off.

Reads `N/A` for texts, text entries, HTML texts, `checkertrans` and `group`. Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
