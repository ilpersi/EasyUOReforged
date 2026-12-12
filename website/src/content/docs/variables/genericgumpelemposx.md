---
title: "#GenericGumpElemPosX"
description: "The left edge of the selected gump element inside its gump, in pixels."
kind: variable
category: genericgump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemPosY", "#GumpPosX"]
aliases: ["gump element x", "element position"]
---

`#GenericGumpElemPosX` is the left edge of the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected, in pixels from the
gump's left edge, as the layout gave it. Add [`#GumpPosX`](/variables/gumpposx/)
for its place on the screen.

A `group` has no position: `N/A`. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
