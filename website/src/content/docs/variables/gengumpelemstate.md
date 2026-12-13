---
title: "#GenGumpElemState"
description: "Whether the selected checkbox or radio is ticked now: #true or #false."
kind: variable
category: gengump
access: ro
type: boolean
origin: reforged
needsClient: true
related: ["Gump", "#GenGumpElemID", "#GenGumpElemGroup", "exevent GumpReply"]
aliases: ["checkbox state", "radio state", "ticked", "checked"]
---

`#GenGumpElemState` is `#true` when the `checkbox` or `radio` [`gump generic elem`](/commands/gump/#gump-generic-elem) selected is
ticked, `#false` when not. It is what the gump showed at the [`gump generic read`](/commands/gump/#gump-generic-read): ticked by the
shard, or by the player since. The state the shard sent is in [`#GenGumpElemArgs`](/variables/gengumpelemargs/).

To answer the gump with these switches on, give their [`#GenGumpElemID`](/variables/gengumpelemid/)s to
[`exevent GumpReply`](/commands/exevent/gumpreply/).

Reads `N/A` for the other kinds. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
