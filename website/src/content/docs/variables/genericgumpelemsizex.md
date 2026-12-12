---
title: "#GenericGumpElemSizeX"
description: "The width of the selected gump element, in pixels."
kind: variable
category: genericgump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemSizeY", "#GenericGumpElemKind"]
aliases: ["gump element width", "element size"]
---

`#GenericGumpElemSizeX` is the width of the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected, in pixels, as the layout
gave it. A `text` has none in the layout: its width is the one the client measured for the text. A button's,
checkbox's or radio's is its art's.

A `group` has no size: `N/A`. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
