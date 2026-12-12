---
title: "#GenericGumpElemState"
description: "Whether the selected checkbox or radio is ticked now: #true or #false."
kind: variable
category: genericgump
access: ro
type: boolean
origin: reforged
needsClient: true
related: ["Gump", "#GenericGumpElemID", "#GenericGumpElemGroup", "exevent GumpReply"]
aliases: ["checkbox state", "radio state", "ticked", "checked"]
---

`#GenericGumpElemState` is `#true` when the `checkbox` or `radio` [`gump generic elem`](/commands/gump/#gump-generic-elem) selected is
ticked, `#false` when not. It is what the gump showed at the [`gump generic read`](/commands/gump/#gump-generic-read): ticked by the
shard, or by the player since. The state the shard sent is in [`#GenericGumpElemArgs`](/variables/genericgumpelemargs/).

To answer the gump with these switches on, give their [`#GenericGumpElemID`](/variables/genericgumpelemid/)s to
[`exevent GumpReply`](/commands/exevent/gumpreply/).

Reads `N/A` for the other kinds. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
