---
title: "#GumpElemKind"
description: "What the selected gump element is: button, text, htmlgump, textentry, checkbox, radio, gumppic, resizepic and the other layout words."
kind: variable
category: gumps
access: ro
type: string
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemArgs", "#GumpElemID"]
aliases: ["gump element kind", "element type"]
---

`#GumpElemKind` is the layout word of the element [`gump elem`](/commands/gump/#gump-elem) selected: `resizepic`,
`gumppic`, `gumppicphued`, `gumppictiled`, `tilepic`, `picinpic`, `picinpicphued`, `checkertrans`, `text`,
`croppedtext`, `htmlgump`, `textentry`, `textentrylimited` (a text entry with a length limit), `button`,
`buttontileart`, `checkbox`, `radio` or `group`. [`#GumpElemArgs`](/variables/gumpelemargs/) follows it as the
layout does: see [Kinds and their arguments](/commands/gump/#kinds-and-their-arguments).

A localized HTML text (`xmfhtmlgump`) reads as `htmlgump`, a tile shown as a gump picture as `gumppic`.

Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
