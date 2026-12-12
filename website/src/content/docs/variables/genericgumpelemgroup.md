---
title: "#GenericGumpElemGroup"
description: "The radio group of the selected gump element: of the radios with the same group, one is on."
kind: variable
category: genericgump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemState", "#GenericGumpElemKind"]
aliases: ["gump element group", "radio group"]
---

`#GenericGumpElemGroup` is the group the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected belongs to. Radios of
the same group work together: ticking one unticks the others. Elements outside any group read `0`. A `group`
element reads its own number, and its children follow it.

Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
