---
title: "#GumpElemArt2"
description: "The second art of the selected gump element: a button's art when pressed, a checkbox's or radio's art when on."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemArt"]
aliases: ["gump element pressed art"]
---

`#GumpElemArt2` is the second art of the element [`gump elem`](/commands/gump/#gump-elem) selected, a decimal
number: a `button`'s or `buttontileart`'s art while pressed, a `checkbox`'s or `radio`'s art when ticked.

Reads `N/A` for the other kinds. Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
