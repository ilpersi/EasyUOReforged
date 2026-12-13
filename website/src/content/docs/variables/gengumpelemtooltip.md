---
title: "#GenGumpElemTooltip"
description: "The tooltip of the selected gump element: a cliloc number."
kind: variable
category: gengump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenGumpElemKind"]
aliases: ["gump tooltip", "element tooltip"]
---

`#GenGumpElemTooltip` is the cliloc number of the tooltip the element [`gump generic elem`](/commands/gump/#gump-generic-elem)
selected shows when the mouse rests on it.

Reads `N/A` when it has none. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
