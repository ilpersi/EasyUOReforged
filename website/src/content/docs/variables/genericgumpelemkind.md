---
title: "#GenericGumpElemKind"
description: "What the selected gump element is: button, text, htmlgump, textentry, checkbox, radio, gumppic, resizepic and the other layout words."
kind: variable
category: genericgump
access: ro
type: string
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemArgs", "#GenericGumpElemID"]
aliases: ["gump element kind", "element type"]
---

`#GenericGumpElemKind` is the layout word of the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected: `resizepic`,
`gumppic`, `gumppicphued`, `gumppictiled`, `tilepic`, `picinpic`, `picinpicphued`, `checkertrans`, `text`,
`croppedtext`, `htmlgump`, `textentry`, `textentrylimited` (a text entry with a length limit), `button`,
`buttontileart`, `checkbox`, `radio` or `group`. [`#GenericGumpElemArgs`](/variables/genericgumpelemargs/) follows it as the
layout does: see [Kinds and their arguments](/commands/gump/#kinds-and-their-arguments).

A localized HTML text (`xmfhtmlgump`) reads as `htmlgump`, a tile shown as a gump picture as `gumppic`.

Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
