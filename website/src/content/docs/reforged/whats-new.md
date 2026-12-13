---
title: What's new in Reforged
description: Everything EasyUO Reforged adds to EasyUO 1.5 or does differently, with links to the details.
sidebar:
  order: 1
---

EasyUO Reforged is a port of EasyUO 1.5 from Delphi 7 to Lazarus / Free Pascal, as a native 64-bit Windows
application. The language is the same and **existing `.euo` scripts are meant to run unchanged**: every
command, every `#variable` and the quirks scripts rely on (tick timing, `GOTO` / `GOSUB` resolution,
`EXIT` restarting the script, …) are kept on purpose.

What it adds is listed below. Reference pages mark these with **New in Reforged** or **Changed in
Reforged**, and the [command](/commands/) and [variable](/variables/) lists can filter on both.

## New commands and variables

- **[`Prop`](/commands/prop/)**: an item's property lines one by one, found by cliloc number (the same in every
  client language), position or text. `prop get %tool 1060584 1` gives a tool's uses left and
  `prop get #FindID 1060639 2` an item's maximum durability, without cutting text out of `#Property`;
  `prop count`, `prop find` and `prop cliloc` show what an item has. After a `finditem`,
  `prop filter @1060433 >= 10 && @1060412 >= 1` keeps only the items whose properties pass an `if`-style
  condition, which can be built in a variable at run time; `#FindCnt` and `#FindIndex` then walk only those.
  Tooltips not fetched yet are asked for and waited for, as `scanprops` does. The answers are in
  [`#PropRes`](/variables/propres/). uo.dll has the lines as [`ScanPropLines`](/dll/scanproplines/) and
  [`GetPropLine`](/dll/getpropline/).
- **[`ScanProps`](/commands/scanprops/)**: the property tooltips of every item a `finditem` found, read in one
  go from the client's own tooltip cache. Then [`#FindProp`](/variables/findprop/) follows `#FindIndex` like
  `#FindID`, in `#Property`'s format. Items whose tooltip the client hasn't fetched yet are asked for all at once
  and waited for while the answers come. Before, a script ran one `event property` per item, which waits for the
  client each time. uo.dll has it as [`ScanProps`](/dll/scanprops/), and [`GetItem`](/dll/getitem/) returns the
  text as a 12th value.
- **[`List`](/commands/list/)**: real lists in the script language. `list add loot POF KUF` adds values,
  `list get`, `set`, `insert`, `delete` and `count` work on positions from 1, `list indexof` and `list find`
  search, `list sort` orders by number or as text, `list split` cuts a text such as a `#Property` into a list and
  `list join` puts it back, `list merge`, `list intersect` and `list subtract` build a new list from others, and
  `list tomenu` / `list frommenu` fill a `menu` list box, combo box or memo from a list and read it back.
  The answers are in [`#ListRes`](/variables/listres/). Lists survive the restart at the end of a script, and
  the [Watches panel](/guide/debugging/#watches) shows them and edits their values. Before, scripts built
  variable names such as `%item . %i`.
- **[`Timer`](/commands/timer/)**: named timers, as many as a script needs. `timer start save 30s` starts one,
  `timer due`, `timer left` and `timer elapsed` say whether it is due, how long is left and how long it has run, in
  [`#TimerRes`](/variables/timerres/), instead of deadlines built by hand on `#SCnt`, which any `set #SCnt` moves.
  Timers survive the restart at the end of a script.
- **[`send get`, `post`, `put`, `delete` and `download`](/commands/send/)**: talk to web servers over HTTP and
  HTTPS without running what they answer. The answer's body goes to [`#SendReply`](/variables/sendreply/) (or to a
  file, for `download`), its HTTP status to [`#SendCode`](/variables/sendcode/), and whether the server answered to
  [`#SendRes`](/variables/sendres/). Post to a Discord webhook, read a version number or a price list from a web
  page, or fetch a script and `call` it. Stop and Pause work while a request waits.
  [`str urlencode` and `str jsonescape`](/commands/str/#encode-for-send-reforged) make values safe in form data and
  JSON. The original `send httppost`, which runs the reply as a script, is unchanged.
- **[`LogFile`](/commands/logfile/)**: a logging system for scripts. Messages at a level (`debug`, `info`,
  `warning`, `error`) go to the Output panel and to the files the script opens, each target with its own level
  and line format (date, time, level, script, line, or the text alone); a file can start again by size or every
  day. [`logfile write`](/commands/logfile/write/) writes a line exactly as given, so a script writes a
  settings file of `set` lines and loads it back with `call`, instead of `execute cmd /c echo ... >> file`.
  [`#LogRes`](/variables/logres/) says when a file can't be written.
- **[`ScanGumps`](/commands/scangumps/)**: list every gump window open in the client, front to back, not only
  the one on top as the `#Cont…` variables do. [`#GumpIndex`](/variables/gumpindex/) walks the list; for each
  window it gives the name, position, size, graphic ([`#GumpArt`](/variables/gumpart/)), whether it is minimized,
  the container or character it belongs to, and for the gumps the server sends their
  [`#GumpTypeID`](/variables/gumptypeid/), the value to recognise them by, and [`#GumpSerial`](/variables/gumpserial/).
  `scangumps T_` or `A_` with IDs keeps only the matching windows, as `finditem` filters.
- **[`exevent GumpReply`](/commands/exevent/gumpreply/)**: answer a gump the server sent as a click on one of
  its buttons does, with checkboxes and text fields, and close its window. It finds the gump open now, so its
  new serial is always the one sent; [`#GumpReply`](/variables/gumpreply/) keeps the answer to send again and
  [`#GumpReplyRes`](/variables/gumpreplyres/) says whether it went out. It also records the answers you click by
  hand, counted by [`#GumpReplyCnt`](/variables/gumpreplycnt/), from the moment the editor finds the client: click
  once, read `#GumpReply`, and the script knows what to send.
- **[`Gump`](/commands/gump/)**: read what a server gump holds. `gump generic read` reads the gump `scangumps`
  selected, `gump generic elem 3` picks its third element: a button with the ID a click sends back
  ([`#GenericGumpElemID`](/variables/genericgumpelemid/)), a text, what the player typed in a text entry, whether a
  checkbox is ticked, a picture's art, an HTML text with and without its markup, each with its position and size,
  and the whole element as the gump's layout has it ([`#GenericGumpElemArgs`](/variables/genericgumpelemargs/)). A
  script finds the button next to a text and answers with `exevent GumpReply`, without IDs read by hand. It only
  reads client memory. The `#GenericGump…` variables have a group of their own, *Gumps - Generic*, in the
  variable tree, next to the *Gumps* group of `scangumps`, now called *Gumps - Base*.
- **[`MoveItem`](/commands/moveitem/)**: move an item, or part of a stack, into a container in one line. It
  picks it up, drops it, waits, tries again when that is safe, and checks the client's item list (never the
  journal) to say in [`#MoveRes`](/variables/moveres/) whether it arrived, instead of a hand-written drag,
  wait, drop and retry sub.
- **[`Log`](/commands/log/)**: write a line to the editor's new Output panel without stopping the script, to
  follow what it does while it runs. It needs no client, and under [`EUOCli run`](/guide/euocli/#run-a-script)
  the lines are printed.
- **[`FindJournal`](/commands/findjournal/)**: search the journal lines since a saved [`#JIndex`](/variables/jindex/) for
  a colour and any of several texts, and wait for them up to a timeout, instead of a hand-written `scanjournal` loop.
  `*` matches any colour or any text. [`#JFound`](/variables/jfound/) gives the line's number.
- **[`WaitFor`](/commands/waitfor/)**: wait until a condition is true or a timeout passes, instead of a hand-written
  polling loop or a guessed wait. The condition works as for `if`, with `&&`, `||` and nested parentheses.
  [`#WaitRes`](/variables/waitres/) says which happened.
- **[`Path`](/commands/path/)**: plan a walking route anywhere on the facet, around walls and water, over
  bridges and up stairs, from the client's own map files, and walk it.
  - [`path go`](/commands/path/go/) and [`path walk`](/commands/path/walk/) walk a route and wait;
    [`path step`](/commands/path/step/) and [`path stop`](/commands/path/stop/) let a script heal or fight
    meanwhile.
  - The walker walks step by step, or drives the client's own pathfinder a stretch at a time. It sees the
    items, doors, creatures and house walls your client holds, opens doors,
    and goes round what it finds in the way.
  - It asks the client itself about the next 12 tiles of the route, so it goes round a house it can't read
    before stepping into it. [`path check`](/commands/path/check/) asks the same from a script.
  - With [`path block`](/commands/path/block/), [`path avoid`](/commands/path/avoid/) and
    [`path link`](/commands/path/link/) a script adds what the map doesn't know.
  - Whether a step is a walk or a run is the client's choice; [Running](/commands/path/#running) shows how a
    script can make it run. On a mount, steps go out fast enough for a full-speed run.
  - Results come back in [`#PathState`](/variables/pathstate/), [`#PathCnt`](/variables/pathcnt/),
    [`#PathX`](/variables/pathx/), [`#PathY`](/variables/pathy/), [`#PathZ`](/variables/pathz/) and
    [`#PathDir`](/variables/pathdir/).
- **[`SQL`](/commands/sql/)**: keep data in an SQLite database file, with raw SQL or a quick
  [`save`](/commands/sql/save/) / [`load`](/commands/sql/load/) of variables. Results come back in
  [`#SqlRes`](/variables/sqlres/), [`#SqlCnt`](/variables/sqlcnt/),
  [`#SqlChanges`](/variables/sqlchanges/) and [`#SqlLastID`](/variables/sqllastid/).
  [`sql open`](/commands/sql/open/) finds a database by name in the same folders as `call`.
  See [Using SQL](/guides/sql/).
- **[`ScanBuffs`](/commands/scanbuffs/)**: read the buff bar, with names, descriptions and timers, through
  [`#BuffCnt`](/variables/buffcnt/), [`#BuffIndex`](/variables/buffindex/), [`#BuffID`](/variables/buffid/),
  [`#BuffCliloc`](/variables/buffcliloc/), [`#BuffName`](/variables/buffname/),
  [`#BuffDesc`](/variables/buffdesc/), [`#BuffTime`](/variables/bufftime/) and
  [`#BuffBarOpen`](/variables/buffbaropen/).
- **[EasyUO 1.6's `menu`](/commands/menu/versions/)**: besides the `menu` of EasyUO 1.5, Reforged runs the
  rewritten one of EasyUO 1.6, so scripts written for 1.6 show their windows. Each script runs under one or
  the other, picked from the sub-commands it uses.
  - The sub-commands only 1.6 has: [`menu Form`](/commands/menu/form/), [`menu Panel`](/commands/menu/panel/),
    [`menu Radio`](/commands/menu/radio/), [`menu GetProp`](/commands/menu/getprop/),
    [`menu SetProp`](/commands/menu/setprop/), [`menu GetDef`](/commands/menu/getdef/),
    [`menu SetDef`](/commands/menu/setdef/), [`menu PushDef`](/commands/menu/pushdef/) and
    [`menu PopDef`](/commands/menu/popdef/).
  - [`menu Reforge Mode`](/commands/menu/reforge/mode/) sets the system for a script;
    [`menu Reforge IncludeCall`](/commands/menu/reforge/includecall/) makes the automatic choice read the
    files the script calls.
- **[`#MountID`](/variables/mountid/)** and **[`#MountType`](/variables/mounttype/)**: the ID and type of the
  mount item your character rides, `N/A` on foot.
- **[`#FindLayer`](/variables/findlayer/)**: the layer a character wears the object
  [`FindItem`](/commands/finditem/) selected in.
- **[`menu Memo`](/commands/menu/memo/)**: a multi-line, scrollable text field for menu windows. Under the
  1.6 `menu`, its own properties `wordwrap` (break long lines at the right edge) and `scrollbars` (which bars
  it has) are set with [`menu SetProp`](/commands/menu/setprop/).
- **[`menu Group`](/commands/menu/group/)**: a group box for menu windows, a frame with a caption that holds
  other controls the way a panel does. Radio buttons in different group boxes are separate groups, and
  [`menu Get`](/commands/menu/get/) / [`menu Set`](/commands/menu/set/) read and change the caption. It
  belongs to the 1.6 `menu` only, so a script that uses it runs under that one by itself.
- **[`menu Tabs`](/commands/menu/tabs/)** and **[`menu Page`](/commands/menu/page/)**: a tab control for
  menu windows, several pages in one place with one shown at a time. The controls created after a page go
  onto it, and radio buttons on different pages are separate groups. [`menu Get`](/commands/menu/get/) /
  [`menu Set`](/commands/menu/set/) on the tab control read and change the page shown, and its
  `tabposition` puts the tabs at the top, bottom, left or right. Like `menu Group`, they belong to the 1.6
  `menu` only.
- **[`menu Progress`](/commands/menu/progress/)**: a progress bar for menu windows, from 0 to 100 unless
  `min` and `max` say otherwise. [`menu Set`](/commands/menu/set/) / [`menu Get`](/commands/menu/get/)
  change and read how far it is filled (kept inside its range), `color` and `barcolor` colour it, and
  `smooth` draws one solid bar instead of blocks. It belongs to the 1.6 `menu` only.
- **[`menu Status`](/commands/menu/status/)**: a status bar with one line of text at the bottom of a menu
  window, one per window. The window grows by the bar's height, so the controls keep their places and the
  window's `height` still means the space above it. [`menu Set`](/commands/menu/set/) /
  [`menu Get`](/commands/menu/get/) change and read its text, and `color` and the font style it. It belongs
  to the 1.6 `menu` only.
- **[`menu Item`](/commands/menu/item/) and [`menu Popup`](/commands/menu/popup/)**: menus for menu windows.
  - Items go on a window's menu bar (the window keeps its inside size and grows by the bar), in a popup, or
    under another item as a sub-menu, with separators.
  - A click on an item puts its name in [`#MenuButton`](/variables/menubutton/).
  - `text`, `enabled`, `visible` and `checked` change them.
  - `menu SetProp {control} popup {name}` makes a right-click on a control or a window open a popup.

  They belong to the 1.6 `menu` only.
- **[`#ReforgedVer`](/variables/reforgedver/)**: the build version of EasyUO Reforged.
  [`#EUOVer`](/variables/euover/) still returns `1_50_00`, so existing version checks keep working.

## Changed behaviour

- **Letters with accents** in a script match the same letters in the client's texts (`#Property`, `#Journal`,
  `#SysMsg`, `#CharName`, `#Shard`, `#ShopItemName`, `#CliTitle`), and [`str`](/commands/str/) counts a letter
  as one position however it is stored. Before, a script's `è` never equalled the client's `è`, and `str len`
  of `è` was 2. Text sent to the client (`msg`, `setuotitle`, `event SysMessage`, …) and shown by `display`
  keeps its letters too, and `call` reads an old Windows-encoded sub-script as the editor does. With plain
  English text nothing changes. See [Letters with accents](/language/variables/#letters-with-accents).
- **[`Call`](/commands/call/)** looks for a file it doesn't find in [`#CurPath`](/variables/curpath/) in more
  folders: the list of *Tools → Search Folders*, the `EUOPATH` environment variable and, under `EUOCli`, the
  `--euopath` folders. `#CurPath` is still searched first and in full, so a script loads the same file as
  before. See [Where call looks for the file](/commands/call/#where-call-looks-for-the-file).
- **[`Str`](/commands/str/)** has twelve new operations, instead of hand-written loops of `str pos` and `str del`:
  `replace` replaces every occurrence of a text, `part` takes the `n`-th field between separators, `trim` cleans up
  both ends, `join` and `concat` put texts together, and `urlencode` and `jsonescape` prepare data for `send`.
  [`decimal`, `duration`, `date`, `clock` and `datetime`](/commands/str/#time-and-numbers-reforged) write skill
  tenths as `95.3`, seconds as `1:02:05`, and `#Date`/`#Time` as `2026-11-22`/`14:30:05` or in a
  [format of your choice](/commands/str/#date-and-time-formats-reforged), such as `Sunday 22 November 2026` or
  `2:30 pm`, the same on every computer. The other operations are unchanged.
- **[`#SendHeader`](/variables/sendheader/)** also applies to the new forms of `send`. For `send httppost` nothing
  changed.
- **[`Display`](/commands/display/)**'s message box is titled *Reforged Message* instead of *EUO Message*.
- **[`FindItem`](/commands/finditem/)** also fills [`#FindLayer`](/variables/findlayer/). Nothing else it
  does has changed.
- **[`Tile`](/commands/tile/)** reads the `.uop` map files of newer client installs directly; there is no
  need to extract them to the old `.mul` format first.
- **[`Tile`](/commands/tile/)** reads current maps correctly: Trammel from its own files instead of
  Felucca's, Felucca and Trammel up to x 7167 instead of 6143, and Ter Mur from the right place in its
  files. Scripts can see different tiles there than in EasyUO 1.5. Plain `tile init` also works on installs
  that lack some of the map patch files, instead of stopping the script.
- **Stop** ends a script that is inside a [`wait`](/commands/wait/), [`target`](/commands/target/),
  [`waitfor`](/commands/waitfor/) or another waiting command without running anything more. In EasyUO 1.5 the
  line after the wait could still run once.
- **[`SavePix`](/commands/savepix/)** and **[`CmpPix`](/commands/cmppix/)** read `client_beta.exe` on PCs where
  Windows can't give its pixels the way EasyUO 1.5 reads them (seen with NVIDIA graphics cards): there every pixel
  read as the same grey, so OCR scripts such as KalOCR found nothing. Reforged notices it and reads a picture of
  the client window instead. Everywhere else the colours and the speed are unchanged. `uo.dll`'s
  [`GetPix`](/dll/getpix/) reads the same way.
- **[`#EnemyHits`](/variables/enemyhits/)** is a percentage on every shard. EasyUO 1.5 multiplied the
  client's number by 4, which is right only on shards that send health out of 25, and read up to 400 on
  ModernUO shards. On shards that count out of 25 the numbers are the same as before.

## uo.dll

- [`uo.dll`](/dll/) is a 64-bit build, for 64-bit programs. Its API is unchanged, plus
  [`ScanBuffs`](/dll/scanbuffs/), [`GetBuff`](/dll/getbuff/) and [`BuffBarOpen`](/dll/buffbaropen/) for the
  buff bar, and the pathfinder for external programs: [`GetPath`](/dll/getpath/) plans a route,
  [`PathCan`](/dll/pathcan/) and [`PathCheck`](/dll/pathcheck/) check a tile or a step, and
  [`PathSet`](/dll/pathset/), [`PathBlock`](/dll/pathblock/), [`PathUnblock`](/dll/pathunblock/),
  [`PathAvoid`](/dll/pathavoid/), [`PathLink`](/dll/pathlink/) and [`PathClear`](/dll/pathclear/) set its
  options and rules. They plan; they don't walk.
- [`ScanPropLines`](/dll/scanproplines/) and [`GetPropLine`](/dll/getpropline/) give an item's property lines,
  as the script's `prop` reads them: each line's cliloc number, text and values as the shard sent them.
- [`ScanGumps`](/dll/scangumps/) and [`GetGump`](/dll/getgump/) list the open gump windows, as `scangumps`;
  a value a script reads as `N/A` is nil in its slot. [`GumpReply`](/dll/gumpreply/) answers a server gump and
  [`GetGumpReply`](/dll/getgumpreply/) returns the last answer; [`GumpReplyCnt`](/dll/gumpreplycnt/) counts them.
  [`ReadGenericGump`](/dll/readgenericgump/) and [`GetGenericGumpElem`](/dll/getgenericgumpelem/) read a server gump's elements, as `gump generic read`
  and `gump generic elem`.
- [`MountID`](/dll/mountid/) and [`MountType`](/dll/mounttype/) read the mount, as `#MountID` and
  `#MountType` (0 on foot). [`GetItem`](/dll/getitem/) returns an 11th value after its original ten: the
  item's equip layer, as `#FindLayer` (0 when nobody wears it).
- [`BlockInfo`](/dll/blockinfo/) no longer crashes `client.exe` 7.0.117.1: EasyUO 1.5 passed the client's
  function one argument too few. Its page now says what the two bytes per tile mean.

## The editor

- Line numbers and **Ctrl+Space** autocomplete (it knows the sub-commands of `menu`, `sql`, `event` and the
  others, and the property names of [`menu GetProp`](/commands/menu/getprop/)).
- The status bar shows which [`menu` system](/commands/menu/versions/) a script runs, and a message tells you
  when a script needs the other one.
- A Find and Replace window with regular expressions, wrap-around, a match count, every match highlighted,
  search in a selection or in all open scripts, search history, and **F3** / **Shift+F3**.
- Code folding for subs, `{ }` blocks and `repeat`, with Fold All / Unfold All.
- Format Script (**Ctrl+Shift+F**) re-indents a script in one step.
- **Ctrl+click** the name after `gosub` or `goto` to jump to its `sub` or label, **Alt+Left** to go back.
- An outline left of the script lists its subs, labels and `menu` windows: click one to jump there. It
  follows the cursor, has a filter and an A-Z order, and shows in grey the subs no `gosub` reaches.
- Breakpoints, conditional breakpoints, step into / over / out, run to cursor and a live call stack.
- A Watches panel: the variables you chose (**Ctrl+F5** adds the one under the cursor), kept per script file,
  and every variable the script uses, found by itself. At each step the variables that changed turn red, with the
  old value in their hint, as EasyUO 1.42's variable view did.
- An Output panel that shows what scripts write with [`log`](/commands/log/).
- [The script check as you type](/guide/debugging/#checking-the-script): what
  [`EUOCli check`](/guide/euocli/) reports, underlined in the script with its hint, an icon next to the line, a
  Problems panel that jumps to the line, and a count in the status bar. **Ctrl+F9** checks now.
- The window opens as you left it: its size, place and maximized state, the panels shown and their sizes.
- *Tools → Search Folders*: the folders where [`call`](/commands/call/) looks for a script and
  [`sql open`](/commands/sql/open/) for a database after `#CurPath`, such as a folder of library scripts, kept
  in a list like the one Windows has for `PATH`.

See [Editing and debugging](/guide/debugging/).

## The MENU Designer

- **[The MENU Designer](/designer/)** (`EUOMenuDesigner.exe`, in the release zip): lays out EasyUO 1.6
  menu windows on a canvas, with alignment tools and snapping, and writes their script, one sub per window.
  It opens scripts too, including ones it did not write, and reads their `menu` lines back into windows
  you can go on editing.

## Checking scripts and AI agents

- **[`EUOCli check`](/guide/euocli/)** (`EUOCli.exe`, in the release zip): a command-line program that
  reports what EasyUO would skip or misread in a script, without running it: a word that is not a command,
  a `#variable` that doesn't exist, a missing space, a block left open, a `gosub` to nowhere, a missing
  `halt`. EasyUO itself gives no error for any of these.
- **[`EUOCli run`](/guide/euocli/#run-a-script)**: runs a script with nobody watching and prints what it
  logs, what its `display` boxes would have shown, and why and where it ended. It uses no client unless told
  to, always ends, and refuses the commands that reach beyond the script. `EUOCli vars` and `EUOCli clients`
  read variables and list the clients.
- **[`EUOCli mcp`](/guide/euocli/#tools-for-an-agent-euocli-mcp)**: the same as tools for AI agents (the
  Model Context Protocol), plus a run that stays alive, so an agent can pause a script, set breakpoints, step
  through it and read its variables. Running on your character is a tool of its own, with its own approval.
  [`EUOCli init`](/guide/euocli/#set-a-folder-up-for-an-agent) sets a script folder up for an agent in one
  step, and [`EUOCli docs`](/guide/euocli/#look-up-the-documentation) prints a documentation page in the
  terminal. `call` and `sql open` find the same files as in the editor, and `--euopath` (or the tools'
  `euopath`) adds more folders.
- **[The agent pack](/guide/agents/)** (the `agent` folder of the release zip): the language rules, every
  command and `#variable`, and this documentation as plain files, so that Claude Code, Codex, Cursor and other
  AI coding agents write EasyUO scripts from names they looked up instead of ones they made up. The site
  offers the same as [llms.txt](https://docs.easyuo-reforged.com/llms.txt).

## Not in Reforged

- [`event Sleep`](/commands/event/sleep/) is accepted but does nothing.
- [`PlayCD`](/commands/playcd/), [`StopCD`](/commands/stopcd/) and
  [`InitEvents`](/commands/initevents/) do nothing, as in EasyUO 1.5.

See also the [known limitations](/reforged/known-limitations/).
