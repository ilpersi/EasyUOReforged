---
title: "#GumpElemPosY"
description: "The top edge of the selected gump element inside its gump, in pixels."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemPosX", "#GumpPosY"]
aliases: ["gump element y", "element position"]
---

`#GumpElemPosY` is the top edge of the element [`gump elem`](/commands/gump/#gump-elem) selected, in pixels from the
gump's top edge, as the layout gave it. Add [`#GumpPosY`](/variables/gumpposy/)
for its place on the screen.

A `group` has no position: `N/A`. Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
