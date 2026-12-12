---
title: "Finding IDs and types"
description: "How to read from your own game the values a script needs: the IDs and types of items, the names of gumps and the texts of the journal."
sidebar:
  order: 2.6
---

A script needs values that only your game knows: the ID of your bag, the type of the item you look for, the name
of the gump it waits for, the text your shard writes in the journal. They differ between shards, clients and
characters, so a value copied from someone else's script may be wrong for you, and a value somebody guessed
always is. Read them from your own game.

- An **ID** (6 to 8 letters, `YKLMNOP`) is one object: this bag, this horse.
- A **type** (2 or 3 letters, `POF`) is a kind of object: any pile of gold.

In a script, put such values in `set` lines at the top, with a comment, so they are easy to find and change:

```euo
set %lootbag ABCDEFG                ; the ID of your loot bag
set %goldtype POF                   ; the type of gold on your shard
finditem %goldtype C_ , %lootbag
display ok Stacks of gold in the bag: #FindCnt
halt
```

## With the variable inspector

The variable inspector on the right of the editor shows the `#variables` of the client while you play.

| Do this in the game | Then read |
|---|---|
| Double-click an item | [`#LObjectID`](/variables/lobjectid/) and [`#LObjectType`](/variables/lobjecttype/) |
| Target something | [`#LTargetID`](/variables/ltargetid/), or [`#LTargetX`](/variables/ltargetx/) and [`#LTargetY`](/variables/ltargety/) for a place |
| Open a container or a gump | [`#ContID`](/variables/contid/), [`#ContName`](/variables/contname/), [`#ContKind`](/variables/contkind/), [`#ContSize`](/variables/contsize/) |
| Stand somewhere | [`#CharPosX`](/variables/charposx/) and [`#CharPosY`](/variables/charposy/) |

Your own character and backpack need no looking up: they are [`#CharID`](/variables/charid/) and
[`#BackpackID`](/variables/backpackid/).

## With a probe script

A probe is a short script that shows a value and stops. This one asks you to click an object and shows its
ID and type. Ctrl+C copies the text of the box.

```euo
event sysmessage Click the object.
set #TargCurs 1
while #TargCurs = 1
  wait 1
finditem #LTargetID
display ok ID: #FindID $Type: #FindType $Stack: #FindStack
halt
```

This one shows the gump on top, for a script that waits for a gump or clicks in one:

```euo
display ok Name: #ContName $Kind: #ContKind $Size: #ContSize $Position: #ContPosX #ContPosY
halt
```

A gump the server sends (a menu, a confirmation, a quest window) is told apart by its type ID, which is the
same every time the server opens that gump, unlike `#ContKind`, which changes with each client update. Open the
gump, then run this probe. In EasyUO Reforged [`scangumps`](/commands/scangumps/) lists every open window, and
the server's have the name `generic_gump`:

```euo
scangumps
for #GumpIndex 1 #GumpCnt
  if #GumpName = generic_gump
    display ok Type ID: #GumpTypeID $Position: #GumpPosX #GumpPosY $Size: #GumpSizeX #GumpSizeY
halt
```

A script then finds that gump with `scangumps T_` followed by the type ID: `#GumpCnt` is `0` until it is open.

To answer it, a script needs the button number, and the IDs of its checkboxes and text fields. Click the button
once yourself, then read [`#GumpReply`](/variables/gumpreply/): it holds what the click sent, in the words
[`exevent GumpReply`](/commands/exevent/gumpreply/) takes. A click is recorded once the editor has found the
client, or once a script has read `#GumpReply` or `#GumpReplyCnt`; one made before is lost. Run this probe, then
click:

```euo
set %n #GumpReplyCnt
event sysmessage Now click the button in the gump.
set %t #SCnt + 60
repeat
  wait 5
until #GumpReplyCnt <> %n || #SCnt > %t
display ok exevent GumpReply #GumpReply
halt
```

Without clicking, [`gump generic read`](/commands/gump/) shows everything the gump holds: each button's ID, with its label
on the same row. This probe writes the first server gump's elements to the Output panel:

```euo
scangumps
set %found 0
for %i 1 #GumpCnt
{
  set #GumpIndex %i
  if #GumpName = generic_gump && %found = 0
    set %found %i
}
set #GumpIndex %found
gump generic read
log #GenericGumpRes : #GenericGumpElemCnt elements, type ID #GumpTypeID
for %i 1 #GenericGumpElemCnt
{
  gump generic elem %i
  log %i #GenericGumpElemKind #GenericGumpElemArgs
}
halt
```

To have all of it in a file, run
[`EUOGumpDump.euo`](https://github.com/ilpersi/EasyUOReforged/blob/main/tools/EUOGumpDump/EUOGumpDump.euo). It goes
through every open window and writes a Markdown file, `gump-dump-<date>-<time>.md`, in the folder of
`EasyUOReforged.exe`: a list of the windows, then every `#Gump…` variable of each one and, for the server's gumps, a
table of their elements. It only reads the client.

And this probe shows the newest line of the journal as a script sees it, with `_` for spaces, and its colour:

```euo
scanjournal 1
display ok Text: #Journal $Colour: #JColor
halt
```

## A property line's cliloc number

[`prop`](/commands/prop/) finds a line of an item's tooltip best by its cliloc number, which is the same in every
client language. [Common property lines](/commands/prop/#common-property-lines) lists the usual ones. To read
them off any item, run this probe and click the item: the Output panel shows each line's position, cliloc number
and text, then its first two values.

```euo
event sysmessage Click the item.
set #TargCurs 1
while #TargCurs = 1
  wait 1
set %item #LTargetID
prop count %item
set %n #PropRes
if %n > 0
{
  for %i 1 %n
  {
    prop cliloc %item %i
    set %cl #PropRes
    prop get %item %i
    set %text #PropRes
    prop get %item %i 1
    set %v1 #PropRes
    prop get %item %i 2
    log %i %cl %text | values: %v1 | #PropRes
  }
}
halt
```

A value shown as `N/A` is one the line doesn't have. `prop` is new in EasyUO Reforged.
