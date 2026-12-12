---
title: "#GenericGumpPage"
description: "The page the gump of the last gump generic read shows: elements on another page are hidden, those on page 0 always shown."
kind: variable
category: genericgump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemPage", "#GenericGumpRes"]
aliases: ["gump page", "current page"]
---

`#GenericGumpPage` is the page the server gump showed when [`gump generic read`](/commands/gump/#gump-generic-read) read it. A gump with
pages shows the elements whose [`#GenericGumpElemPage`](/variables/genericgumpelempage/) is this page, and those on page `0`.
A `button` whose type is `0` turns to another page without asking the shard.

Reads `N/A` before any `gump generic read`, after one that did not answer `ok`, or where this client build is not mapped
for it.
