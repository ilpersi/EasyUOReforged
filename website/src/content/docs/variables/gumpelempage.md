---
title: "#GumpElemPage"
description: "The page of its gump the selected element is on; 0 = shown on every page."
kind: variable
category: gumps
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GumpPage"]
aliases: ["gump element page"]
---

`#GumpElemPage` is the page the element [`gump elem`](/commands/gump/#gump-elem) selected is on. `0` means every
page: backgrounds and the buttons that turn the pages usually are. The gump shows one page at a time,
[`#GumpPage`](/variables/gumppage/).

Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
