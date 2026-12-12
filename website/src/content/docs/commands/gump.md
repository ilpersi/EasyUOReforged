---
title: "Gump"
description: "Reads what a server gump holds: its buttons, texts, text entries, checkboxes, pictures and HTML texts, each element with its position, IDs, art and text."
kind: command
category: client
syntax: "gump generic read\ngump generic elem {n}"
origin: reforged
needsClient: true
sets: ['#GenericGumpRes', '#GenericGumpElemCnt', '#GenericGumpPage', '#GenericGumpElemKind', '#GenericGumpElemPosX', '#GenericGumpElemPosY', '#GenericGumpElemSizeX', '#GenericGumpElemSizeY', '#GenericGumpElemPage', '#GenericGumpElemGroup', '#GenericGumpElemID', '#GenericGumpElemArt', '#GenericGumpElemArt2', '#GenericGumpElemHue', '#GenericGumpElemState', '#GenericGumpElemText', '#GenericGumpElemPlain', '#GenericGumpElemTooltip', '#GenericGumpElemArgs']
related: ['ScanGumps', '#GenericGumpRes', '#GenericGumpElemArgs', 'exevent GumpReply', '#GumpTypeID', 'dll:ReadGenericGump', 'dll:GetGenericGumpElem']
dll: ReadGenericGump
aliases: ['gump content', 'gump elements', 'gump buttons', 'button id', 'gump text', 'read gump', 'gump info', 'server gump', 'text entry', 'checkbox', 'radio button', 'html']
---

`gump` reads what a **server gump** holds: the window a shard sends for a menu, a crafting tool, a
confirmation or a quest. Each piece inside it (a button, a text, a text entry, a checkbox, a picture, an HTML
text) is an **element**, with its position, size, the ID a click sends back, its art and its text.

Every `gump` line starts with a scope. Today there is one, `generic`: the generic gump, which is what every
server gump is ([`#GumpName`](/variables/gumpname/) `generic_gump`). Other kinds of gump will get a scope of
their own.

```euo
scangumps
gump generic read        ; the gump #GumpIndex selects
for %i 1 #GenericGumpElemCnt
{
  gump generic elem %i
  log #GenericGumpElemKind #GenericGumpElemArgs
}
halt
```

`gump` only **reads** client memory. It sends nothing to the shard and writes nothing in the client.

## gump generic read

`gump generic read` reads the server gump that [`#GumpIndex`](/variables/gumpindex/) selects in the list of the last
[`scangumps`](/commands/scangumps/). Its answer is in [`#GenericGumpRes`](/variables/genericgumpres/):

| `#GenericGumpRes` | Meaning |
|---|---|
| `ok` | Read: [`#GenericGumpElemCnt`](/variables/genericgumpelemcnt/) elements, the gump shows page [`#GenericGumpPage`](/variables/genericgumppage/). |
| `noclient` | No client is attached. |
| `none` | No gump is selected: `scangumps` found none, or `#GumpIndex` is past [`#GumpCnt`](/variables/gumpcnt/). |
| `notgeneric` | The selected window is not a server gump (a backpack, a paperdoll, ...). |
| `unsupported` | This client build is not mapped for it (see [Notes](#notes)). |
| `gone` | The gump closed, or the shard replaced it, since `scangumps` saw it. Run `scangumps` again. |

Unless the answer is `ok`, `#GenericGumpElemCnt` is `0`. A `gump generic read` selects no element: use
`gump generic elem`.

## gump generic elem

`gump generic elem {n}` selects element `n` of the last `gump generic read`, counting from 1, for the
`#GenericGumpElem…` variables. [`#GenericGumpRes`](/variables/genericgumpres/) is `ok`, or `none` when there is no
element `n`. It reads nothing from the client: the elements are those `gump generic read` found.

| Variable | Value |
|---|---|
| [`#GenericGumpElemKind`](/variables/genericgumpelemkind/) | What it is: `button`, `text`, `htmlgump`, ... (table below). |
| [`#GenericGumpElemPosX`](/variables/genericgumpelemposx/), [`#GenericGumpElemPosY`](/variables/genericgumpelemposy/) | Its position inside the gump, in pixels. |
| [`#GenericGumpElemSizeX`](/variables/genericgumpelemsizex/), [`#GenericGumpElemSizeY`](/variables/genericgumpelemsizey/) | Its size, in pixels. |
| [`#GenericGumpElemPage`](/variables/genericgumpelempage/) | The page it is on; `0` = every page. |
| [`#GenericGumpElemGroup`](/variables/genericgumpelemgroup/) | Its radio group. |
| [`#GenericGumpElemID`](/variables/genericgumpelemid/) | What a click sends back: the button ID, or the switch or text entry ID. |
| [`#GenericGumpElemArt`](/variables/genericgumpelemart/), [`#GenericGumpElemArt2`](/variables/genericgumpelemart2/) | Its art: a picture's, a button's normal and pressed art, a checkbox's off and on art. |
| [`#GenericGumpElemHue`](/variables/genericgumpelemhue/) | A text's colour, a picture's hue. |
| [`#GenericGumpElemState`](/variables/genericgumpelemstate/) | A checkbox or radio: `#true` when ticked now. |
| [`#GenericGumpElemText`](/variables/genericgumpelemtext/) | Its text, as the client keeps it: what the player typed in a text entry, the markup of an HTML text. |
| [`#GenericGumpElemPlain`](/variables/genericgumpelemplain/) | The same text, without an HTML text's markup. |
| [`#GenericGumpElemTooltip`](/variables/genericgumpelemtooltip/) | Its tooltip, a cliloc number. |
| [`#GenericGumpElemArgs`](/variables/genericgumpelemargs/) | What follows its kind in the gump's layout, the text last. |

Numbers are plain decimal numbers, as the shard sends them (not the EUO format of
[`#GumpArt`](/variables/gumpart/)). A value the element does not have reads `N/A`: a text has no ID, a button has
no hue, nothing but a checkbox or radio has a state.

## Kinds and their arguments

[`#GenericGumpElemArgs`](/variables/genericgumpelemargs/) follows the gump's layout, the text last:

| `#GenericGumpElemKind` | `#GenericGumpElemArgs` |
|---|---|
| `resizepic` | `x y art width height` |
| `gumppic` | `x y art [hue]` |
| `gumppicphued` | `x y art hue` |
| `gumppictiled` | `x y width height art` |
| `tilepic` | `x y art [hue]` |
| `picinpic` | `x y art sx sy width height [hue]` |
| `picinpicphued` | `x y art sx sy width height hue` |
| `checkertrans` | `x y width height` |
| `text` | `x y hue text` |
| `croppedtext` | `x y width height hue text` |
| `htmlgump` | `x y width height background scrollbar text` |
| `textentry` | `x y width height hue id text` |
| `textentrylimited` | `x y width height hue id maxlength text` |
| `button` | `x y art art2 type page id` |
| `buttontileart` | `x y art art2 type page id tileart tilehue tilex tiley` |
| `checkbox`, `radio` | `x y art art2 state id` |
| `group` | `group` |

- A `button`'s `type` is `1` when a click answers the shard (with its `id`), `0` when it only turns to `page`.
- A `checkbox`'s `state` in the arguments is the one the shard sent; `#GenericGumpElemState` is what it shows now.
- `htmlgump`'s `background` and `scrollbar` are `1` or `0`. A colour the shard sent goes around the text as
  `<BASEFONT COLOR=#rrggbb>…</BASEFONT>`.
- A text's line breaks and tabs are spaces in `#GenericGumpElemArgs`; `#GenericGumpElemText` keeps them.
- A `group`'s children come right after it, in their order.

## Examples

Press the button next to a text, the way you would by hand:

```euo
set %menu JHEIIPI            ; #GumpTypeID of the menu, read once by hand
scangumps T_ , %menu
gump generic read
if #GenericGumpRes <> ok
  halt
set %row N/A
for %i 1 #GenericGumpElemCnt
{
  gump generic elem %i
  if %row = N/A && #GenericGumpElemPlain <> N/A && Repair in #GenericGumpElemPlain
    set %row #GenericGumpElemPosY
}
if %row = N/A
  halt
set %button N/A
for %i 1 #GenericGumpElemCnt
{
  gump generic elem %i
  if #GenericGumpElemKind = button && #GenericGumpElemPosY >= %row - 5 && #GenericGumpElemPosY <= %row + 5
    set %button #GenericGumpElemID
}
if %button <> N/A
  exevent GumpReply %menu %button
halt
```

Read what the player typed and which boxes are ticked:

```euo
scangumps T_ , %menu
gump generic read
for %i 1 #GenericGumpElemCnt
{
  gump generic elem %i
  if #GenericGumpElemKind = textentry || #GenericGumpElemKind = textentrylimited
    log text #GenericGumpElemID : #GenericGumpElemText
  if #GenericGumpElemKind = checkbox && #GenericGumpElemState = #true
    log ticked #GenericGumpElemID
}
halt
```

## Notes

- **Find the gump first.** `gump generic read` reads the gump `scangumps` selected; `scangumps T_…` with its
  [`#GumpTypeID`](/variables/gumptypeid/) finds the one you want. A gump that closes or opens again afterwards reads
  `gone`: run `scangumps` again.
- **It is a snapshot.** The elements are read when `gump generic read` runs. To see a text entry or a checkbox
  change, run `gump generic read` again.
- **Which item opened it?** A server gump does not say: the shard sends only its serial and type ID. Use the item
  you double-clicked last, [`#LObjectID`](/variables/lobjectid/), right before the gump opened.
- **What the client keeps.** The shard's texts arrive resolved: a localized text (a cliloc) is read as its words,
  in the client's language, not as its number. A `text`'s size is the size the client measured for it. A tile
  shown as a gump picture (`tilepicasgumppic`) reads as `gumppic`. The pages, buttons, IDs and arts are as the shard
  sent them.
- **Answer it** with [`exevent GumpReply`](/commands/exevent/gumpreply/): the gump's
  [`#GumpTypeID`](/variables/gumptypeid/) and the button's `#GenericGumpElemID`, with the IDs of the ticked switches and the
  texts.

## Reforged notes

`gump` and its variables are new in EasyUO Reforged. Old EasyUO skips the line and reads the variables as `N/A`. A
sub or label called `gump` keeps working.

It reads the client builds from 7.0.108.0 on, `client.exe` and the relocatable `client_beta.exe`. On older builds,
whose elements are laid out differently, `gump generic read` answers `unsupported`; on a build whose HTML texts are not
mapped, an `htmlgump`'s `#GenericGumpElemArgs` and `#GenericGumpElemHue` read `N/A`.
