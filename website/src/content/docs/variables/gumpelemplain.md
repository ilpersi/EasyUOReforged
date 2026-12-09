---
title: "#GumpElemPlain"
description: "The text of the selected gump element without its HTML markup: an HTML text's words only."
kind: variable
category: gumps
access: ro
type: string
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemText"]
aliases: ["plain text", "gump text without html"]
---

`#GumpElemPlain` is [`#GumpElemText`](/variables/gumpelemtext/) without the markup of an `htmlgump`: the tags are
taken out, `<BR>` and line breaks become one space, and so do runs of spaces. For the other kinds with a text it is
`#GumpElemText`.

Use it to look for words in a gump:

```euo
for %i 1 #GumpElemCnt
{
  gump elem %i
  if Repair in #GumpElemPlain
    log found at #GumpElemPosX #GumpElemPosY
}
halt
```

Reads `N/A` for the kinds without text. Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
