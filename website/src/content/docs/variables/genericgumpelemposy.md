---
title: "#GenericGumpElemPosY"
description: "The top edge of the selected gump element inside its gump, in pixels."
kind: variable
category: genericgump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemPosX", "#GumpPosY"]
aliases: ["gump element y", "element position"]
---

`#GenericGumpElemPosY` is the top edge of the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected, in pixels from the
gump's top edge, as the layout gave it. Add [`#GumpPosY`](/variables/gumpposy/)
for its place on the screen.

A `group` has no position: `N/A`. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
