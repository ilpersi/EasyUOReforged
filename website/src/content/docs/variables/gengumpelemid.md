---
title: "#GenGumpElemID"
description: "What a click on the selected gump element sends back: a button's ID, a checkbox's or radio's switch ID, a text entry's ID."
kind: variable
category: gengump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "exevent GumpReply", "#GenGumpElemKind", "#GenGumpElemArgs"]
aliases: ["button id", "switch id", "text entry id", "gump element id"]
---

`#GenGumpElemID` is the ID the shard gets back for the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected: a
`button`'s or `buttontileart`'s button ID, a `checkbox`'s or `radio`'s switch ID, a `textentry`'s text ID. It is the
number [`exevent GumpReply`](/commands/exevent/gumpreply/) sends.

A button whose type is `0` turns the page and sends nothing; its ID is usually `0`.

Reads `N/A` for the other kinds. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.

## Example

```euo
set %menu JHEIIPI
scangumps T_ , %menu
gump generic read
for %i 1 #GenGumpElemCnt
{
  gump generic elem %i
  if #GenGumpElemKind = button
    log button #GenGumpElemID at #GenGumpElemPosX #GenGumpElemPosY
}
halt
```
