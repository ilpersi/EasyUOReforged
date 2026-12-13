---
title: "#GenGumpElemPlain"
description: "The text of the selected gump element without its HTML markup: an HTML text's words only."
kind: variable
category: gengump
access: ro
type: string
origin: reforged
needsClient: true
related: ["Gump", "#GenGumpElemText"]
aliases: ["plain text", "gump text without html"]
---

`#GenGumpElemPlain` is [`#GenGumpElemText`](/variables/gengumpelemtext/) without the markup of an `htmlgump`: the tags are
taken out, `<BR>` and line breaks become one space, and so do runs of spaces. For the other kinds with a text it is
`#GenGumpElemText`.

Use it to look for words in a gump:

```euo
for %i 1 #GenGumpElemCnt
{
  gump generic elem %i
  if Repair in #GenGumpElemPlain
    log found at #GenGumpElemPosX #GenGumpElemPosY
}
halt
```

Reads `N/A` for the kinds without text. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
