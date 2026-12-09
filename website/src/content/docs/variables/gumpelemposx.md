---
title: "#GumpElemPosX"
description: "The left edge of the selected gump element inside its gump, in pixels."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemPosY", "#GumpPosX"]
aliases: ["gump element x", "element position"]
---

`#GumpElemPosX` is the left edge of the element [`gump elem`](/commands/gump/#gump-elem) selected, in pixels from the
gump's left edge, as the layout gave it. Add [`#GumpPosX`](/variables/gumpposx/)
for its place on the screen.

A `group` has no position: `N/A`. Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
