---
title: "#GenericGumpElemArt2"
description: "The second art of the selected gump element: a button's art when pressed, a checkbox's or radio's art when on."
kind: variable
category: genericgump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemArt"]
aliases: ["gump element pressed art"]
---

`#GenericGumpElemArt2` is the second art of the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected, a decimal
number: a `button`'s or `buttontileart`'s art while pressed, a `checkbox`'s or `radio`'s art when ticked.

Reads `N/A` for the other kinds. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
