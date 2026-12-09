---
title: "#GumpElemGroup"
description: "The radio group of the selected gump element: of the radios with the same group, one is on."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemState", "#GumpElemKind"]
aliases: ["gump element group", "radio group"]
---

`#GumpElemGroup` is the group the element [`gump elem`](/commands/gump/#gump-elem) selected belongs to. Radios of
the same group work together: ticking one unticks the others. Elements outside any group read `0`. A `group`
element reads its own number, and its children follow it.

Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
