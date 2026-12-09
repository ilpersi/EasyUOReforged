---
title: "Gump"
description: "Reads what a server gump holds: its buttons, texts, text entries, checkboxes, pictures and HTML texts, each element with its position, IDs, art and text."
kind: command
category: client
syntax: "gump read\ngump elem {n}"
origin: reforged
needsClient: true
sets: ['#GumpRes', '#GumpElemCnt', '#GumpPage', '#GumpElemKind', '#GumpElemPosX', '#GumpElemPosY', '#GumpElemSizeX', '#GumpElemSizeY', '#GumpElemPage', '#GumpElemGroup', '#GumpElemID', '#GumpElemArt', '#GumpElemArt2', '#GumpElemHue', '#GumpElemState', '#GumpElemText', '#GumpElemPlain', '#GumpElemTooltip', '#GumpElemArgs']
related: ['ScanGumps', '#GumpRes', '#GumpElemArgs', 'exevent GumpReply', '#GumpTypeID', 'dll:ReadGump', 'dll:GetGumpElem']
dll: ReadGump
aliases: ['gump content', 'gump elements', 'gump buttons', 'button id', 'gump text', 'read gump', 'gump info', 'server gump', 'text entry', 'checkbox', 'radio button', 'html']
---

`gump` reads what a **server gump** holds: the window a shard sends for a menu, a crafting tool, a
confirmation or a quest. Each piece inside it (a button, a text, a text entry, a checkbox, a picture, an HTML
text) is an **element**, with its position, size, the ID a click sends back, its art and its text.

```euo
scangumps
gump read                ; the gump #GumpIndex selects
for %i 1 #GumpElemCnt
{
  gump elem %i
  log #GumpElemKind #GumpElemArgs
}
halt
```

`gump` only **reads** client memory. It sends nothing to the shard and writes nothing in the client.

## gump read

`gump read` reads the server gump that [`#GumpIndex`](/variables/gumpindex/) selects in the list of the last
[`scangumps`](/commands/scangumps/). Its answer is in [`#GumpRes`](/variables/gumpres/):

| `#GumpRes` | Meaning |
|---|---|
| `ok` | Read: [`#GumpElemCnt`](/variables/gumpelemcnt/) elements, the gump shows page [`#GumpPage`](/variables/gumppage/). |
| `noclient` | No client is attached. |
| `none` | No gump is selected: `scangumps` found none, or `#GumpIndex` is past [`#GumpCnt`](/variables/gumpcnt/). |
| `notgeneric` | The selected window is not a server gump (a backpack, a paperdoll, ...). |
| `unsupported` | This client build is not mapped for it (see [Notes](#notes)). |
| `gone` | The gump closed, or the shard replaced it, since `scangumps` saw it. Run `scangumps` again. |

Unless the answer is `ok`, `#GumpElemCnt` is `0`. A `gump read` selects no element: use `gump elem`.

## gump elem

`gump elem {n}` selects element `n` of the last `gump read`, counting from 1, for the `#GumpElem…` variables.
[`#GumpRes`](/variables/gumpres/) is `ok`, or `none` when there is no element `n`. It reads nothing from the client:
the elements are those `gump read` found.

| Variable | Value |
|---|---|
| [`#GumpElemKind`](/variables/gumpelemkind/) | What it is: `button`, `text`, `htmlgump`, ... (table below). |
| [`#GumpElemPosX`](/variables/gumpelemposx/), [`#GumpElemPosY`](/variables/gumpelemposy/) | Its position inside the gump, in pixels. |
| [`#GumpElemSizeX`](/variables/gumpelemsizex/), [`#GumpElemSizeY`](/variables/gumpelemsizey/) | Its size, in pixels. |
| [`#GumpElemPage`](/variables/gumpelempage/) | The page it is on; `0` = every page. |
| [`#GumpElemGroup`](/variables/gumpelemgroup/) | Its radio group. |
| [`#GumpElemID`](/variables/gumpelemid/) | What a click sends back: the button ID, or the switch or text entry ID. |
| [`#GumpElemArt`](/variables/gumpelemart/), [`#GumpElemArt2`](/variables/gumpelemart2/) | Its art: a picture's, a button's normal and pressed art, a checkbox's off and on art. |
| [`#GumpElemHue`](/variables/gumpelemhue/) | A text's colour, a picture's hue. |
| [`#GumpElemState`](/variables/gumpelemstate/) | A checkbox or radio: `#true` when ticked now. |
| [`#GumpElemText`](/variables/gumpelemtext/) | Its text, as the client keeps it: what the player typed in a text entry, the markup of an HTML text. |
| [`#GumpElemPlain`](/variables/gumpelemplain/) | The same text, without an HTML text's markup. |
| [`#GumpElemTooltip`](/variables/gumpelemtooltip/) | Its tooltip, a cliloc number. |
| [`#GumpElemArgs`](/variables/gumpelemargs/) | What follows its kind in the gump's layout, the text last. |

Numbers are plain decimal numbers, as the shard sends them (not the EUO format of
[`#GumpArt`](/variables/gumpart/)). A value the element does not have reads `N/A`: a text has no ID, a button has
no hue, nothing but a checkbox or radio has a state.

## Kinds and their arguments

[`#GumpElemArgs`](/variables/gumpelemargs/) follows the gump's layout, the text last:

| `#GumpElemKind` | `#GumpElemArgs` |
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
- A `checkbox`'s `state` in the arguments is the one the shard sent; `#GumpElemState` is what it shows now.
- `htmlgump`'s `background` and `scrollbar` are `1` or `0`. A colour the shard sent goes around the text as
  `<BASEFONT COLOR=#rrggbb>…</BASEFONT>`.
- A text's line breaks and tabs are spaces in `#GumpElemArgs`; `#GumpElemText` keeps them.
- A `group`'s children come right after it, in their order.

## Examples

Press the button next to a text, the way you would by hand:

```euo
set %menu JHEIIPI            ; #GumpTypeID of the menu, read once by hand
scangumps T_ , %menu
gump read
if #GumpRes <> ok
  halt
set %row N/A
for %i 1 #GumpElemCnt
{
  gump elem %i
  if %row = N/A && #GumpElemPlain <> N/A && Repair in #GumpElemPlain
    set %row #GumpElemPosY
}
if %row = N/A
  halt
set %button N/A
for %i 1 #GumpElemCnt
{
  gump elem %i
  if #GumpElemKind = button && #GumpElemPosY >= %row - 5 && #GumpElemPosY <= %row + 5
    set %button #GumpElemID
}
if %button <> N/A
  exevent GumpReply %menu %button
halt
```

Read what the player typed and which boxes are ticked:

```euo
scangumps T_ , %menu
gump read
for %i 1 #GumpElemCnt
{
  gump elem %i
  if #GumpElemKind = textentry || #GumpElemKind = textentrylimited
    log text #GumpElemID : #GumpElemText
  if #GumpElemKind = checkbox && #GumpElemState = #true
    log ticked #GumpElemID
}
halt
```

## Notes

- **Find the gump first.** `gump read` reads the gump `scangumps` selected; `scangumps T_…` with its
  [`#GumpTypeID`](/variables/gumptypeid/) finds the one you want. A gump that closes or opens again afterwards reads
  `gone`: run `scangumps` again.
- **It is a snapshot.** The elements are read when `gump read` runs. To see a text entry or a checkbox change, run
  `gump read` again.
- **Which item opened it?** A server gump does not say: the shard sends only its serial and type ID. Use the item
  you double-clicked last, [`#LObjectID`](/variables/lobjectid/), right before the gump opened.
- **What the client keeps.** The shard's texts arrive resolved: a localized text (a cliloc) is read as its words,
  in the client's language, not as its number. A `text`'s size is the size the client measured for it. A tile
  shown as a gump picture (`tilepicasgumppic`) reads as `gumppic`. The pages, buttons, IDs and arts are as the shard
  sent them.
- **Answer it** with [`exevent GumpReply`](/commands/exevent/gumpreply/): the gump's
  [`#GumpTypeID`](/variables/gumptypeid/) and the button's `#GumpElemID`, with the IDs of the ticked switches and the
  texts.

## Reforged notes

`gump` and its variables are new in EasyUO Reforged. Old EasyUO skips the line and reads the variables as `N/A`. A
sub or label called `gump` keeps working.

It reads the client builds from 7.0.108.0 on, `client.exe` and the relocatable `client_beta.exe`. On older builds,
whose elements are laid out differently, `gump read` answers `unsupported`; on a build whose HTML texts are not
mapped, an `htmlgump`'s `#GumpElemArgs` and `#GumpElemHue` read `N/A`.
