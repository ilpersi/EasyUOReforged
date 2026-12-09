---
title: "#GumpElemSizeX"
description: "The width of the selected gump element, in pixels."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemSizeY", "#GumpElemKind"]
aliases: ["gump element width", "element size"]
---

`#GumpElemSizeX` is the width of the element [`gump elem`](/commands/gump/#gump-elem) selected, in pixels, as the layout
gave it. A `text` has none in the layout: its width is the one the client measured for the text. A button's,
checkbox's or radio's is its art's.

A `group` has no size: `N/A`. Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
