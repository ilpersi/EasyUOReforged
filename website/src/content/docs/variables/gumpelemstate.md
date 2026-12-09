---
title: "#GumpElemState"
description: "Whether the selected checkbox or radio is ticked now: #true or #false."
kind: variable
category: gumps
access: ro
type: boolean
origin: reforged
needsClient: true
related: ["Gump", "#GumpElemID", "#GumpElemGroup", "exevent GumpReply"]
aliases: ["checkbox state", "radio state", "ticked", "checked"]
---

`#GumpElemState` is `#true` when the `checkbox` or `radio` [`gump elem`](/commands/gump/#gump-elem) selected is
ticked, `#false` when not. It is what the gump showed at the [`gump read`](/commands/gump/#gump-read): ticked by the
shard, or by the player since. The state the shard sent is in [`#GumpElemArgs`](/variables/gumpelemargs/).

To answer the gump with these switches on, give their [`#GumpElemID`](/variables/gumpelemid/)s to
[`exevent GumpReply`](/commands/exevent/gumpreply/).

Reads `N/A` for the other kinds. Reads `N/A` when no element is selected: [`gump elem`](/commands/gump/#gump-elem) has not picked one since the last [`gump read`](/commands/gump/#gump-read), or found none.
