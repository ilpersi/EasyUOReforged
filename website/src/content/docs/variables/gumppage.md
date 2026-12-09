---
title: "#GumpPage"
description: "The page the gump of the last gump read shows: elements on another page are hidden, those on page 0 always shown."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemPage", "#GumpRes"]
aliases: ["gump page", "current page"]
---

`#GumpPage` is the page the server gump showed when [`gump read`](/commands/gump/#gump-read) read it. A gump with
pages shows the elements whose [`#GumpElemPage`](/variables/gumpelempage/) is this page, and those on page `0`.
A `button` whose type is `0` turns to another page without asking the shard.

Reads `N/A` before any `gump read`, after one that did not answer `ok`, or where this client build is not mapped
for it.
