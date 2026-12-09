---
title: "#GumpElemTooltip"
description: "The tooltip of the selected gump element: a cliloc number."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemKind"]
aliases: ["gump tooltip", "element tooltip"]
---

`#GumpElemTooltip` is the cliloc number of the tooltip the element [`gump elem`](/commands/gump/#gump-elem)
selected shows when the mouse rests on it.

Reads `N/A` when it has none. Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
