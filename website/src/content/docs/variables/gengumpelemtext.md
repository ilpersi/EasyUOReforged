---
title: "#GenGumpElemText"
description: "The text of the selected gump element as the client keeps it: a text, what the player typed in a text entry, an HTML text with its markup."
kind: variable
category: gengump
access: ro
type: string
origin: reforged
needsClient: true
related: ["Gump", "#GenGumpElemPlain", "#GenGumpElemArgs"]
aliases: ["gump text", "text entry", "gump element text"]
---

`#GenGumpElemText` is the text of the element [`gump generic elem`](/commands/gump/#gump-generic-elem) selected, as the client keeps
it:

- a `text`'s or `croppedtext`'s words;
- what a `textentry` holds now: what the shard put there, or what the player typed since;
- an `htmlgump`'s text with its markup (`<BR>`, `<CENTER>`, ...); [`#GenGumpElemPlain`](/variables/gengumpelemplain/)
  has it without.

A localized text (a cliloc) is there as its words, in the client's language. Line breaks are kept.

Reads `N/A` for the kinds without text. Reads `N/A` when no element is selected: [`gump generic elem`](/commands/gump/#gump-generic-elem) has not picked one since the last [`gump generic read`](/commands/gump/#gump-generic-read), or found none.
