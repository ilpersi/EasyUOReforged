---
title: "Common patterns"
description: "How scripts do the everyday things: report, write subs, find and use items, target, move items, wait for the client and the journal, walk, work on text and loop."
sidebar:
  order: 2.5
---

Most scripts are built from the same few moves. Each one here is a whole script you can run and change. The
item types (`ZLF`, `POF`), IDs and journal texts in them are only examples: yours are different, and
[Finding IDs and types](/guides/finding-ids/) shows how to read them.

## How a script sees and acts

- **Objects have an ID and a type.** An ID (6 to 8 letters, `YKLMNOP`) is one object. A type (2 or 3
  letters, `POF`) is a kind of object. Both are text, never numbers.
- **[`finditem`](/commands/finditem/) is how a script sees objects.** It fills the `#Find…` variables. When
  nothing matched, `#FindCnt` is `0` and `#FindID` reads `X`: always test `#FindCnt`.
- **[`event macro`](/commands/event/macro/) runs the client's own macros:** speech, skills, spells, gumps, last
  object, last target. Look the numbers up on its page.
- **Commands that act on the client need one.** Without a client they do nothing, and the variables that
  describe it read `N/A`.

## Report what the script is doing

[`log`](/commands/log/) writes a line to the editor's Output panel and the script goes on. It needs no client
and the lines stay, so it is the way to follow a script while it runs. It is new in EasyUO Reforged.
[`event sysmessage`](/commands/event/sysmessage/) shows a line in the game window instead.
[`display`](/commands/display/) opens a message box and the script waits until you close it: use it for a
final result or a question, not inside a loop. To keep the lines in a file, with a level you can turn up or
down, use [`logfile`](/commands/logfile/), also new in EasyUO Reforged.

```euo
log Counting the gold...
finditem POF C_ , #BackpackID
log finditem found #FindCnt stacks
display ok Stacks of gold in the backpack: #FindCnt
halt
```

## Write a sub

Every `%` variable belongs to the whole script: a sub reads and changes the same `%count` as the main part and
every other sub. A sub that takes what it needs from variables set somewhere else, or leaves its results in
them, can only be understood by reading the whole script. Write each sub so that it can be read on its own:

- **A header** right above the `sub` line: what the sub does, then `Parameters:` with a line for each `%1`,
  `%2`, … (a name and what it holds; `none` when there is none), then `Returns:` what it gives back
  (`nothing` when it gives nothing back).
- **What it needs comes in as parameters** of its `gosub`, the settings at the top of the script included:
  `gosub Percent #Hits #MaxHits`, never a `%` variable set somewhere else. A list or a timer it works on: pass
  its name. `#variables` describe the game, and a sub reads them directly.
- **Its own variables are `!` variables, in a [namespace](/commands/namespace/) of its own.** Its first lines
  are `namespace push`, `namespace local` with the sub's name, and `namespace clear` (nothing is left over
  from the last call). Then it copies each parameter into a `!` variable with a name: the next `gosub` replaces
  `%1`, `%2`, ….
- **Its result goes back with `return`.** `namespace pop` brings back the caller's namespace and hides the
  sub's `!` variables, so put the value in [`#Result`](/variables/result/) first: `set #Result !pct`,
  `namespace pop`, `return #Result`. Every `return` needs its `namespace pop`, an early one too.
- **The caller copies `#Result` on the next line:** the next `gosub` replaces it.

```euo
gosub Percent 45 60                 ; in a script: gosub Percent #Hits #MaxHits
set %hits #Result                   ; => %hits = 75
gosub Percent 5 0
set %none #Result                   ; => %none = 0
halt

; Percent: how much of a whole a part is, in whole percent.
; Parameters:
;   %1 part: the part, such as #Hits
;   %2 whole: the whole, such as #MaxHits
; Returns: in #Result, the part in percent of the whole; 0 when the whole is 0
sub Percent
  namespace push
  namespace local Percent
  namespace clear
  set !part %1
  set !whole %2
  if !whole <= 0
  {
    set #Result 0
    namespace pop                   ; before every return
    return #Result
  }
  set !pct !part * 100 / !whole
  set #Result !pct
  namespace pop
return #Result
```

A short sub that needs no variable of its own and runs no `gosub` can read `%1`, `%2` directly and do without
the namespace, as `SplitPos` below.

### More than one value

`#Result` holds one value. A sub that gives back more sets output variables named after it, such as
`%SplitPos_x`, so the name says which sub filled it. List them under `Returns:`, set them at the end of the sub
(after its last `gosub`, before its `namespace pop`), and copy them right after the `gosub`, as `#Result`.

```euo
gosub SplitPos 1434_1699
set %x %SplitPos_x                  ; => %x = 1434
set %y %SplitPos_y                  ; => %y = 1699
halt

; SplitPos: reads the two numbers of a position written x_y.
; Parameters:
;   %1 pos: the position, such as 1434_1699
; Returns:
;   %SplitPos_x: the first number
;   %SplitPos_y: the second number
sub SplitPos
  str part %1 _ 1
  set %SplitPos_x #StrRes
  str part %1 _ 2
  set %SplitPos_y #StrRes
return
```

### A sub that calls itself

`namespace local` gives a sub one namespace for its name, not one for each call. A sub that calls itself would
find its caller's `!` variables there, and its `namespace clear` would empty them. So it takes its depth as a
parameter (`1` from outside, one more each time it calls itself) and works in a namespace for each depth:
`Digits_1`, `Digits_2`, …. Two more things matter in a sub that calls itself:

- **`for` and `else` keep a note on their own line, which the call inside overwrites.** An outer `for` takes
  the end of the inner call's loop, and an outer `if` runs its `else` block too when the inner call ran its own.
  Loop with `while`, and write two `if`s instead of an `else`.
- **Every call inside replaces `#Result` and the output variables.** Copy them right after the `gosub`, and set
  the sub's own only at its end.

```euo
gosub Digits 9075 1
set %digits %Digits_count           ; => %digits = 4
set %sum %Digits_sum                ; => %sum = 21
halt

; Digits: counts the digits of a whole number and adds them up, calling itself
; for the number without its last digit.
; Parameters:
;   %1 number: a whole number, 0 or more
;   %2 depth: 1 when called from outside; the sub passes one more to itself
; Returns:
;   %Digits_count: how many digits the number has
;   %Digits_sum: the digits added up
sub Digits
  namespace push
  namespace local Digits            ; only to build the name of this call's namespace
  set !ns Digits_ , %2
  namespace local !ns               ; Digits_1, Digits_2, ...: one for each depth
  namespace clear
  set !number %1
  set !depth %2
  set !rest !number / 10            ; the number without its last digit
  set !count 1
  set !sum !number - !rest * 10     ; the last digit
  if !rest > 0
  {
    set !deeper !depth + 1
    gosub Digits !rest !deeper
    set !count %Digits_count + 1
    set !sum %Digits_sum + !sum
  }
  set %Digits_count !count
  set %Digits_sum !sum
  namespace pop
return
```

## Find an item and use it

Using an object is two lines: put its ID in [`#LObjectID`](/variables/lobjectid/) and run the client's *Last
Object* macro.

```euo
finditem ZLF C_ , #BackpackID       ; bandages, in the backpack
if #FindCnt = 0
{
  event sysmessage No bandages left
  halt
}
set #LObjectID #FindID
event macro 17 0                    ; use it
target 3s
if #TargCurs = 1
  event macro 23 0                  ; target yourself
halt
```

## Go through every match

Set [`#FindIndex`](/variables/findindex/) to look at the matches one after the other. Test `#FindCnt` first:
`for` counts down when its end is smaller than its start, so with no match it would run for 1 and for 0.

```euo
finditem POF G_3                    ; gold on the ground, within 3 tiles
if #FindCnt > 0
{
  for #FindIndex 1 #FindCnt
  {
    exevent drag #FindID #FindStack
    wait 10
    exevent dropc #BackpackID
    wait 10
  }
}
halt
```

## Read the properties of many items

[`scanprops`](/commands/scanprops/) reads the tooltips of every match at once; then
[`#FindProp`](/variables/findprop/) follows `#FindIndex` like `#FindID`. It is much faster than an
[`event property`](/commands/event/property/) per item, which waits for the client each time.

```euo
finditem * C_ , #BackpackID
scanprops
if #FindCnt > 0
{
  for #FindIndex 1 #FindCnt
  {
    if Exceptional in #FindProp
      log #FindID is exceptional
  }
}
halt
```

## Read a value from a tooltip

[`prop`](/commands/prop/) gives the values of a tooltip line without cutting them out of `#Property`: here a
tool's uses left and its durability. A line is found by its cliloc number, the same in every client language
([Common property lines](/commands/prop/#common-property-lines) lists the usual ones). Cutting the value out of
`#Property` with `str pos` and a fixed number of characters breaks on another wording, another language or a
three-digit number. `prop` is new in EasyUO Reforged.

```euo
set %tool ABCDEFG                   ; the ID of your tool
prop get %tool 1060584 1            ; uses remaining
if #PropRes < 5
  event sysmessage Only #PropRes uses left
prop get %tool 1060639 1            ; durability now
set %now #PropRes
prop get %tool 1060639 2            ; durability most
if %now <> N/A
  log Durability %now of #PropRes
halt
```

To add up a property over many items, read it from each one. This sums the lower reagent cost of everything
you wear:

```euo
finditem * C_ , #CharID
set %lrc 0
if #FindCnt > 0
{
  for #FindIndex 1 #FindCnt
  {
    prop get #FindID 1060434 1      ; lower reagent cost
    if #PropRes <> N/A
      set %lrc %lrc + #PropRes
  }
}
log Lower reagent cost from your equipment: %lrc
halt
```

## Find items by their properties

`prop filter` keeps only the items of the last `finditem` whose properties pass a condition, written as an `if`
condition in which `@` and a cliloc number is that line's value (`@1060639:2` its second value). Then
`#FindCnt` and `#FindIndex` walk only those, and `#FindProp` shows their tooltips. An item without the line
doesn't pass: its `@` value is `N/A`.

```euo
finditem * C_ , #BackpackID
prop filter @1060433 >= 10 && @1060412 >= 1     ; lower mana cost 10+, faster cast recovery 1+
if #FindCnt > 0
{
  for #FindIndex 1 #FindCnt
    log #FindID #FindProp
}
halt
```

A condition can also come from a variable, built while the script runs; inside a filter a space is written `_`.
See [Filtering found items](/commands/prop/#filtering-found-items).

## Target something

Wait for the target cursor with [`target`](/commands/target/), check that it came, say what to target and run
the *Last Target* macro. Set [`#LTargetKind`](/variables/ltargetkind/) every time.

```euo
set %bandages ABCDEFG               ; the ID of your bandages
set %pet HIJKLMN                    ; the ID of your pet
set #LObjectID %bandages
event macro 17 0                    ; use the bandages
target 3s
if #TargCurs = 1
{
  set #LTargetID %pet
  set #LTargetKind 1                ; 1: an object
  event macro 22 0                  ; target it
}
halt
```

## Move items

[`moveitem`](/commands/moveitem/) moves an item into a container in one line: it picks it up, drops it, waits,
tries again when that is safe, and says in [`#MoveRes`](/variables/moveres/) whether it arrived (`ok`). Without
an amount it moves the whole stack. `moveitem` is new in EasyUO Reforged. A container outside your backpack
must have been opened, or the result is `left` even when the move worked.

```euo
set %bag ABCDEFG                    ; the ID of a bag in your backpack
finditem POF C_ , #BackpackID
if #FindCnt > 0
{
  moveitem #FindID %bag
  if #MoveRes <> ok
    event sysmessage The gold did not arrive: #MoveRes
}
halt
```

In EasyUO 1.5, [`exevent drag`](/commands/exevent/drag/) picks an item up and
[`exevent dropc`](/commands/exevent/dropc/) drops it into a container, with no check. The amount is `1`
unless you give one, so pass `#FindStack` to move a whole stack. Don't mix `event drag` with the
`exevent drop…` commands.

```euo
set %bag ABCDEFG                    ; the ID of the bag to fill; it has to be open
finditem POF C_ , #BackpackID
if #FindCnt > 0
{
  exevent drag #FindID #FindStack
  wait 10
  exevent dropc %bag
  wait 10
}
halt
```

## Wait for the client instead of guessing

After an action, the client needs time. [`waitfor`](/commands/waitfor/) waits until a condition is true or a
timeout passes, and [`#WaitRes`](/variables/waitres/) says which happened. It is new in EasyUO Reforged: the
original EasyUO needs a loop with `wait`.

```euo
event macro 8 7                     ; open the backpack
waitfor #ContName = container_gump 3s
if #WaitRes = #false
  display ok The backpack did not open.
halt
```

## Wait for a journal line

Save [`#JIndex`](/variables/jindex/) before you act, then let [`findjournal`](/commands/findjournal/) look
through everything that came in after it. The journal writes spaces as `_`. `findjournal` is new in EasyUO
Reforged too.

```euo
set %j #JIndex                      ; where the journal is now
event macro 15 28                   ; cast Greater Heal
findjournal %j * 3s fizzles you_must_wait
if #JFound = 0
  event sysmessage No answer in 3 seconds
if fizzles in #Journal
  event sysmessage Fizzled
halt
```

## Answer a gump the server sent

A gump the server sends (a menu, a confirmation) is recognised by its type ID, which is the same every time
it opens: read it once with [`scangumps`](/commands/scangumps/) ([Finding IDs](/guides/finding-ids/) has a
probe). In EasyUO Reforged, [`exevent GumpReply`](/commands/exevent/gumpreply/) presses one of its buttons
without a click, with the checkboxes and text fields it needs, and closes the window. Wait for the gump with
`scangumps T_`, and read [`#GumpReplyRes`](/variables/gumpreplyres/) afterwards: `nogump` means it was not
open, and nothing was sent. The button numbers come from the shard, not from the client.

```euo
set %confirm JHEIIPI                ; the gump's #GumpTypeID on your shard
set %t #SCnt + 5
repeat
  scangumps T_ , %confirm
  wait 2
until #GumpCnt > 0 || #SCnt > %t
exevent GumpReply %confirm 1        ; button 1: OKAY
if #GumpReplyRes <> sent
  event sysmessage The confirmation did not open.
halt
```

## Read what a server gump holds

In EasyUO Reforged, [`gump generic read`](/commands/gump/) reads the elements of the server gump `scangumps` selected, and
[`gump generic elem`](/commands/gump/#gump-generic-elem) picks one: what it is ([`#GenGumpElemKind`](/variables/gengumpelemkind/)), where,
the ID a click on it sends back ([`#GenGumpElemID`](/variables/gengumpelemid/)), its text
([`#GenGumpElemPlain`](/variables/gengumpelemplain/)). A script can find a button by the text next to it, read what the
player typed in a text entry, or see which boxes are ticked, instead of numbers written down by hand. A button and
its label are two elements: the label is the text on the same row. [`#GenGumpRes`](/variables/gengumpres/) `gone` means the
gump closed or opened again since `scangumps`: scan again.

```euo
set %menu JHEIIPI                   ; the gump's #GumpTypeID on your shard
scangumps T_ , %menu
gump generic read
if #GenGumpRes <> ok
  halt
for %i 1 #GenGumpElemCnt
{
  gump generic elem %i
  if #GenGumpElemKind = button
    log button #GenGumpElemID at #GenGumpElemPosX #GenGumpElemPosY
  if #GenGumpElemPlain <> N/A
    log text #GenGumpElemPlain at #GenGumpElemPosX #GenGumpElemPosY
}
halt
```

A server gump does not say which item opened it: that is the item the script used last,
[`#LObjectID`](/variables/lobjectid/), right before the gump opened.

## Bring a gump to the front

[`event ContTop`](/commands/event/conttop/) brings a gump to the front by its place from the top, counting
from `0` and skipping the gumps on the [`IgnoreCont`](/commands/ignorecont/) list.
[`scangumps`](/commands/scangumps/) lists every gump, counting from `1` and skipping none. So the `ContTop`
number of a gump found with `scangumps` is the number of entries in front of it that are not on the
`IgnoreCont` list. Scan without a `T_` or `A_` filter, or the count is wrong.

The script keeps its own copy of the list: the names it starts with, plus any `ignorecont` the script runs.
A window that opens between the scan and the `event ContTop` moves the count by one, so the script scans
again until the gump is in front. A gump on the `IgnoreCont` list (the map, the menu bar) can't be brought
forward this way.

```euo
set %want JHEIIPI   ; the gump's #GumpTypeID on your shard
; the IgnoreCont list a script starts with, each name between _
set %ign _BARK_GUMP_DAMAGENUMBERS_GUMP_DUMB_GUMP_GAMEAREAEDGEGUMP_MAP_GUMP_MENUBAR_
set %ign %ign , MISSILE_GUMP_NEW_ITEM_PROP_GUMP_RETICLE_GUMP_TARGET_GUMP_UNICODE_BARK_GUMP_
for %try 1 3
{
  gosub ContTopIndex %want %ign
  set %at #Result
  if %at < 1
    break
  event conttop %at
  wait 2
}
if %at < 0
  event sysmessage That gump is not open.
halt

; ContTopIndex: the event ContTop number of the frontmost server gump of one type.
; Parameters:
;   %1 typeID: the gump's #GumpTypeID
;   %2 ignored: the names on the IgnoreCont list, each between _
; Returns: in #Result, the event ContTop number (0: already in front),
;   or -1 when no gump of that type is open
sub ContTopIndex
  namespace push
  namespace local ContTopIndex
  namespace clear
  set !typeID %1
  set !ignored %2
  scangumps
  set !n 0
  set !at -1
  for #GumpIndex 1 #GumpCnt
  {
    set !k _ , #GumpName , _
    if !k in !ignored
      continue
    if #GumpTypeID = !typeID
    {
      set !at !n
      break
    }
    set !n !n + 1
  }
  set #Result !at
  namespace pop
return #Result
```

To find the gump another way, compare another variable on the `#GumpTypeID` line and pass what it should hold:
`#GumpArt` for the backpack (`YE`), or `#GumpObjID` for a container or a paperdoll (its ID).

## Walk somewhere

[`path go`](/commands/path/go/) plans a route around walls and water and walks it. Always read
[`#PathState`](/variables/pathstate/) afterwards. In the original EasyUO, [`move`](/commands/move/) walks in a
straight line and [`event pathfind`](/commands/event/pathfind/) lets the client find a short way.

```euo
path go 1434 1699
if #PathState <> arrived
  display ok Did not get there: #PathState
halt
```

## Work on a text

[`str`](/commands/str/) puts its result in [`#StrRes`](/variables/strres/), and the next `str` replaces it:
copy the result first.

```euo
set %list iron_gold_agapite
str count %list _
set %fields #StrRes + 1             ; => %fields = 3
str part %list _ 2
set %second #StrRes                 ; => %second = gold
str len %second
set %length #StrRes                 ; => %length = 4
halt
```

## Keep a list

In EasyUO Reforged, [`list`](/commands/list/) holds as many values as a script needs, under one name, in
place of numbered variables (`%item1`, `%item2`, ...). Positions start at 1; each answer is in
[`#ListRes`](/variables/listres/), and a line that changes a list answers with its count. Count the list before
a loop, and use `while`, which does nothing for an empty list (`for %i 1 0` runs twice).

```euo
list split ores iron_gold_IRON_agapite _
list merge ores ores                   ; the repeats go: iron gold agapite
list sort ores
list count ores
set %n #ListRes
set %i 0
set %text
while %i < %n
{
  set %i %i + 1
  list get ores %i
  set %text %text , #ListRes , /
}
halt                                   ; => %text = agapite/gold/iron/
```

`list join ores /` gives the same text without the last `/`. `list indexof` and `list find` say where a value
is (0 when it isn't); `list merge`, `list intersect` and `list subtract` build a new list from others.
`list tomenu ores orebox` fills a `menu` list box, combo box or memo with the values in one line, and
`list frommenu` reads one back (see [Lists in a menu](/commands/list/#lists-in-a-menu)).

## Time things and show progress

In EasyUO Reforged, a [`timer`](/commands/timer/) does what deadlines built on `#SCnt` did: give up after a
while, do something every so often, measure how long the script has run. Its answer is in
[`#TimerRes`](/variables/timerres/), in milliseconds. [`str duration`](/commands/str/#time-and-numbers-reforged)
writes seconds as `h:mm:ss` and `str decimal` writes skill tenths as `95.3`, for a status line. A skill gain per
hour is `gain * 3600 / seconds`, in tenths, then `str decimal`.

```euo
timer start run
set %start #Skill
mainloop:
  timer due status
  if #TimerRes
  {
    gosub showStatus run %start
    timer start status 10s
  }
  wait 1s
goto mainloop

; showStatus: logs how long the script has run and how much skill it gained, also per hour.
; Parameters:
;   %1 timer: the timer started with the script
;   %2 start: #Skill when the script started
; Returns: nothing
sub showStatus
  namespace push
  namespace local showStatus
  namespace clear
  set !timer %1
  set !start %2
  timer elapsed !timer
  set !secs #TimerRes / 1000 + 1
  set !gain #Skill - !start
  set !rate !gain * 3600 / !secs
  str duration !secs
  set !ran #StrRes
  str decimal !gain 1
  set !gained #StrRes
  str decimal !rate 1
  log Running !ran gained !gained ( , #StrRes , /h)
  namespace pop
return
```

[`str date` and `str clock`](/commands/str/#date-and-time-formats-reforged) write [`#Date`](/variables/date/) and
[`#Time`](/variables/time/) for people, in a format of your choice: `str clock #Time h:nn am/pm` gives `2:30 pm`.

## Ask with a window

[`menu`](/commands/menu/) builds a window of your own. A click on a button puts its name in
[`#MenuButton`](/variables/menubutton/), so set that to something else before you wait for it. There are two
`menu` systems, EasyUO 1.5's and 1.6's, and a script runs under one of them: read
[MENU: EasyUO 1.5 and 1.6](/commands/menu/versions/) before you write or change `menu` lines, and don't mix
their sub-commands.

```euo
menu Clear
menu Window Size 160 45
menu Button ok 10 10 60 25 OK
menu Show
set #MenuButton N/A
while #MenuButton = N/A
  wait 1
if #MenuButton = closed
  display ok You closed the window.
else
  display ok You clicked #MenuButton
halt
```

A window has no timer of its own: EUO scripts have no events that call them. To do something every so
often while you wait for a click, wait with a timeout:
[`waitfor`](/commands/waitfor/) `#MenuButton <> N/A 5s` ends at the click, or after five seconds. A
[`timer`](/commands/timer/) does the same for longer jobs between the waits.

```euo
menu Clear
menu Window Size 200 45
menu Button stop 10 10 80 25 Stop
menu Text count 100 15 0
menu Show
set %ticks 0
set #MenuButton N/A
while #MenuButton = N/A
{
  waitfor #MenuButton <> N/A 5s
  if #MenuButton = N/A
  {
    set %ticks %ticks + 1
    menu Set count %ticks
  }
}
halt
```

## Run until you stop it

A script that keeps working is a label, the work, a wait and a `goto` back. Keep the work in subs, after the
loop, and pass them what they need: here the loop counts the rounds.

```euo
set %rounds 0
mainloop:
  set %rounds %rounds + 1
  gosub oneRound %rounds
  wait 1s
goto mainloop

; oneRound: does one round of the work.
; Parameters:
;   %1 round: which round this is, from 1
; Returns: nothing
sub oneRound
  event sysmessage Round %1
return
```

## Keep data between runs

A `*` variable keeps its value when the script and EasyUO Reforged are closed. For more than a few values,
a settings file ([below](#save-and-load-settings)) or [`sql`](/commands/sql/) keeps them in a file of your own.
[Keeping data between runs](/guides/persistence/) compares the ways.

```euo
if *runs = N/A
  set *runs 0
set *runs *runs + 1
display ok This script has run *runs times.
halt
```

## Save and load settings

A file of `set` lines is a settings file: [`call`](/commands/call/) runs it and the variables are back.
[`logfile write`](/commands/logfile/write/) writes it, one line at a time, exactly as given. Glue `%` to a
name (`% , bandages`) to write the variable's name; the next word gives its value. One file per character
keeps each character's settings apart.

```euo
set %file medic , #CharID , .txt
call %file                            ; the settings; does nothing when the file isn't there yet
if %bandages = N/A
  set %bandages 50                    ; first run: the defaults
set %bandages %bandages - 1
gosub SaveSettings %file %bandages
halt

; SaveSettings: writes the settings to a file that call reads back.
; Parameters:
;   %1 file: the file's name
;   %2 bandages: how many bandages are left
; Returns: nothing; a line in the game window when the file can't be written
sub SaveSettings
  logfile open cfg %1 new
  logfile write cfg #smc , Settings of #CharName
  logfile write cfg set % , bandages %2
  logfile close cfg
  if #LogRes <> OK
    event sysmessage Settings not saved: #LogRes
return
```

Don't write files with `execute cmd /c echo ... >> file`, as older scripts do: each line waits two seconds,
flashes a console window, and breaks on `>`, `|`, `&` or `%` in the text. `logfile` writes at once and says in
[`#LogRes`](/variables/logres/) when it can't.

A value in a settings file must be one word: `call` reads `set %name Dr Who` as `Dr`.
[Keeping data between runs](/guides/persistence/) says when a settings file is the right choice.

## Talk to a web server

[`send get`](/commands/send/) reads a page, and `send post` sends data to one, over `http` or `https`. The answer
is kept, never run: [`#SendRes`](/variables/sendres/) is `OK` when the server answered,
[`#SendCode`](/variables/sendcode/) is its status (`200` when all went well), and
[`#SendReply`](/variables/sendreply/) holds what it sent. Pass a value that may hold spaces or `&` through
[`str urlencode`](/commands/str/#encode-for-send-reforged) before you glue it into form data. For JSON, use
`str jsonescape` and set [`#SendHeader`](/variables/sendheader/) to `Content-Type: application/json$` first.
These forms and the two `str` operations are new in Reforged. Don't use `send httppost` for this in Reforged: it
runs the server's reply as a script. It is still the only form EasyUO 1.5 has: for a script that must also run
there, see [a script for both](/commands/send/#a-script-for-both).

```euo
str urlencode #CharName
set %data name= , #StrRes , &gold= , #Gold
send post https://example.com/euo/report.php %data
if #SendRes <> OK || #SendCode <> 200
  event sysmessage Not sent: #SendRes #SendCode
halt
```
