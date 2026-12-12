---
title: "#GenericGumpElemPage"
description: "The page of its gump the selected element is on; 0 = shown on every page."
kind: variable
category: genericgump
access: ro
type: number
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpPage"]
aliases: ["gump element page"]
---

`#GenericGumpElemPage` is the page the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected is on. `0` means every
page: backgrounds and the buttons that turn the pages usually are. The gump shows one page at a time,
[`#GenericGumpPage`](/variables/genericgumppage/).

Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
