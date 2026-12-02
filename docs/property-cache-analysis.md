# Item properties from the client's tooltip cache (scanprops)

Research of 2026-11-26/27 for forum item 6 of `docs/forum-feature-candidates.md` (fast item properties), and
what the `scanprops` command and `#FindProp` were built on. Addresses are file (link-time) addresses; the
betas are relocated at run time and every address there moves by the same delta. Tools: capstone over the
executables, REA, and read-only probes of the running clients (a Python harness and a Pascal port in the
session's scratchpad).

## 1. The decision

`event property` asks the client for one item per call: a cave the client runs on its next main-loop pass,
then up to a hundred 30 ms polls. Three ways to read many items were measured (section 7). The owner chose
**option B**: Reforged reads the cache itself and puts the tooltip text together with a Pascal port of the
client's formatter (`uo/uoprops.pas`). Only items the cache can't answer go through a cave, and that cave only
calls the client's own request function.

Owner's choices: `scanprops` (no parameters) over the last `finditem`; `#FindProp` follows `#FindIndex`;
uo.dll `ScanProps` plus a 12th `GetItem` value; no word filter in the port; ask-wait-fall-back for uncached
items, the wait following progress (1 s without an answer, 500 ms once only items with no entry are left, 15 s at
most); items with no entry are asked for too;
the newer formatting logic applied to the older clients as well; the English-tooltips option documented only.

## 2. The cache

A `std::map<serial, entry*>` the client keeps for every object whose tooltip it has heard of.

| | fixed-base (`client.exe`, MSVC 2008 STL) | betas (`client_beta.exe`, MSVC 2015+ STL) |
|---|---|---|
| map object | tree head pointer at +4 (`B_STLHEAD` 4) | tree head pointer at +0 (`B_STLHEAD` 0) |
| node | left +0, parent +4, right +8, key +$C, entry +$10, colour +$14, isnil +$15 | left +0, parent +4, right +8, colour +$C, isnil +$D, key +$10, entry +$14 |
| entry | +4 line list head (`B_PROPLIST`), +8 list size, +$C revision, +$10 state byte (`B_PROPSTATE`) | +0 line list head, +4 list size, +$C state byte |
| list node | next +0, previous +4, line pointer +8 | the same |
| line | cliloc +0, `wchar_t*` arguments +4 (tab separated, may be null) | the same |

The node layout is the cliloc map's, which `ClilocText` (ScanBuffs) already reads with `B_STLHEAD` /
`B_CLILOCKEY`; the entry pointer follows the key.

**State byte.** 4 = the server announced a tooltip (0xDC revision) that the client hasn't fetched; 0 once the
data arrived. client.exe 7.0.118.46: `0x43F140` makes a fresh entry with state 4 (an announce), `0x43EE90`
stores the data (it creates the entry when the serial has none). Beta 7.0.119.0: `0x425870` sets
`[entry+$C]=4`, `0x425510` clears it, `0x4257B0` tests it.

**The property check `E_ITEMCHECKADDR`.** Fixed-base `0x43F0A0`: `map[id]->state == 4` ("needs fetching").
Beta `0x427610` (fastcall): returns the entry's list size, so non-zero means "has lines"; an announced entry
that still has its old lines answers "cached" (why `PropFastCode` branches the other way).

**The request `E_ITEMREQADDR`.** Fixed-base `0x440470` (cdecl): inserts the ID into a request queue (container
at `0x75F010`) when it is not there yet; it does not look at the cache, so an ID with no entry is queued too.
`0x440800` walks the whole cache and calls the request for every state-4 entry. The code that sends the queue
to the server (0xD6) was not located statically; the hand tests measure how fast answers come.

**Size.** When the map holds more than 20,000 entries (`[map+8] > $4E20`), the client evicts 2,000 before
adding (`0x43DF50(0x7D0)`).

**Empty nodes.** The fixed-base name builder looks the item up with `operator[]` (`0x43ECA0`), which inserts a
node with a null entry for a serial it doesn't have. A null entry means "no entry".

## 3. The addresses: scan patterns

`C_PROPCACHE` is found by signature scan only (no table values):

| table | pattern | where |
|---|---|---|
| `ScannerTable_Post6062` | `8D4C24145133EDB911111111896C244489442418E8`, +8, mode 3 | the name builder's `mov ecx,CACHE` |
| `ScannerTable_Modern` | `8B303B35111111110F8411111111837E14000F84`, +4, mode 3 | next to the check: `cmp esi,[CACHE]` |

Emulated over every executable at hand (first match per line, last line wins), one hit each:

| build | C_PROPCACHE | E_ITEMCHECKADDR | E_ITEMREQADDR | C_CLILOC |
|---|---|---|---|---|
| 7.0.4.3 | $702F64 | $43F650 | | |
| 7.0.29.97 (`client_tc.exe`) | $717B04 | $440370 | | |
| 7.0.45.89 | $736704 | $43D990 | | |
| 7.0.108.0 (`client_noenc.exe`) | $75C804 | $43F0A0 | $440470 | $9FF39C |
| 7.0.117.33 | $75F004 | $43F0A0 | $440470 | $A01B9C |
| 7.0.118.46 | $75F004 | $43F0A0 | $440470 | $A01B9C |
| beta 7.0.117.31 | $20AA594 | $4269A0 | $424EE0 | $815170 |
| beta 7.0.118.132 | $21195C4 | $426790 | $424CD0 | $87C16C |
| beta 7.0.119.0 | $22F8FD8 | $427610 | $425A90 | $A64970 |

The state byte is `cmp byte [entry+$10],4` in the check of every fixed-base build from 7.0.4.3 to 7.0.118.46,
and `cmp byte [entry+$C],4` in all three betas. The layout rows sit in `SysVarMS140` (fixed-base) and
`SysVarModernLayout`.

## 4. The formatter (what the port copies)

client.exe 7.0.118.46 addresses; `uo/uoprops.pas` names each one.

- `ItemName 0x58B660` / `ItemProperties 0x58B560` call the name builder `0x43F260` (the first line) and the
  properties builder `0x43F530` (the other lines, joined with `<BR>`).
- **Template** `0x58E7C0` -> `0x58E570`: the cliloc's text, UTF-8 decoded by `0x5F6620` (no validation, at
  most $3FFE characters). A missing cliloc gives `Error (MegaCliloc) : StringId Not Found : <id>`, a null text
  `Error (MegaCliloc) : Null String : <id>`; the id is written in decimal (`%d`).
- **Filler** `0x5907B0`, arguments split by `0x590BD0` on tabs (a trailing tab adds no empty argument; an empty
  text is one empty argument):
  - `~N_name~` is argument N (wtoi `0x5F69D0`); an argument `#id` becomes that cliloc's text, `~#id~` too, but
    only for ids 500000-1999999 and without filling that text in turn;
  - the 19 clilocs of `0x58C5F0` keep `#` arguments literal: $FE441, $FE465, $FE4C1, $FEB69, $FF78E, $1005BD
    (1050045), $102FC2, $102FC4..$102FC6, $1030F8, $103307, $103631, $103634..$103636, $103651, $103662, $105682,
    $105CB1;
  - an escaped `\~` appends `126` (the character's number, in decimal);
  - a bad token makes the whole line `Error (TID): Token Out of Range : N : cl` or `Error (TID): Provided Token
    Out of Range : N : cl`.
- **Title case** `0x5FDE40`: ASCII letters only, the first one and those after ' ', '-', LF, '[' or '>'; on the
  name and on every property line except cliloc 1062613 ($1036D5).
- A **1076226** ($106C02) line is the cliloc its first argument names (filled with the same arguments).
- **Colour tags** for 1062613, 1080418 ($107C62) and 1159561 ($11B189); `GetFormStr` removes them again.
- **Beta only**, `0x426910` coin plural: for a 1050039 name whose item cliloc is graphic $28E, $EED or $EF0
  (1020000+graphic) and an amount above 1, the item cliloc gets +1 for 2-5 and +2 above 5.
- **Left out** (owner's choice): the word filter `0x5C8EA0` (a bad-word table, applied to 1062613, 1072305
  ($105CB1) and 1076226 lines) masks swear words in player-written text; the port shows them unmasked.
- **Not ported**: the config option at `[0xA5D73E]` (a bool read from the client's settings at `0x563085`).
  When set, the name template comes from `0x5906F0`, which loads `cliloc.enu`: English tooltips on a client
  whose language is another one. The port reads the client's loaded cliloc table, so with that option it gives
  the client language's text. English clients are unaffected.

**Across builds** (normalized instruction streams of everything `ItemName` / `ItemProperties` call, four levels
deep):

- 7.0.108.0, 7.0.117.33 and 7.0.118.46: identical.
- The betas 7.0.117.31, 7.0.118.132 and 7.0.119.0: identical logic; 7.0.119.0's template takes an extra
  argument that these paths pass as 0, and object offsets moved.
- 7.0.29.97 and 7.0.45.89: the title case lacks '>' and the properties builder differs a little.
- 7.0.4.3: very different.

The owner chose to apply the newer logic to the older builds too and to say so in the documentation.

## 5. From the client's strings to `#Property`

`TUOEvent.GetFormStr` (unchanged since 1.5) reads 8,000 bytes of the client's UTF-16 string: the low byte of
each of the first 4,000 characters, cut at the first zero low byte; bytes below 32 become spaces; `<BR>`
(upper case only) becomes CRLF; then up to 500 `<...>` are removed (a `>` before the first `<` stops it).
`EvProperty` keeps the properties only when the name is not empty. `#Property` joins them as `name$` +
`props$` (when not empty) with CRLF -> `$`; since 2585cf8 the interpreter converts the result from Latin-1 to
UTF-8 (`Latin1ToUtf8`). `#FindProp` stores the Latin-1 text and converts the same way; uo.dll keeps Latin-1,
like `Property`.

`common/access.pas` `ReadMem` zeroes the buffer and binary-searches the readable length when a read fails, so
a client string near the end of a memory region still reads whole.

## 6. Verification of the port

Byte for byte against the client's own text (the batch cave of option A, which calls `ItemName` /
`ItemProperties`):

| client | objects | equal |
|---|---|---|
| client.exe 7.0.118.46, local ModernUO | 48 | 48 |
| beta 7.0.119.0, local ModernUO | 41 | 41 |
| client_noenc.exe 7.0.108.0, live shard UODreams | 1,682 | 1,682 |
| 7.0.108.0 against Reforged's real `event property` | 1,326 shared items | 1,326 |

The live shard found one port bug, now fixed: a cliloc that client's cliloc file lacks (1164872) showed the
error id as a raw character; the client writes it in decimal. Four items `finditem` saw had no cache entry
("Nodraw" objects): `event property` names them from the object itself.

## 7. The three options measured

| | client.exe .46 | beta 7.0.119.0 | live 7.0.108.0 |
|---|---|---|---|
| `event property` per item | 55 ms | 38.5 ms | 74.9 ms (1,330 items in 99.6 s) |
| empty cave pass | 47 ms | 3.5 ms | 47 ms |
| **A**: batch cave calling ItemName / ItemProperties | client 9 µs/item | client 10.5 µs/item | ~1.2 ms per object in all (client 45 µs) |
| **C**: cache read + cave calling the template / filler per distinct line | 2.1 µs/line | 2.2 µs/line | 19.2 µs/line, ~0.85 ms per object |
| **B**: cache read + Pascal formatter, read-only | 21-43 µs | 33-70 µs | 53-83 µs (~0.1 s for 1,682 objects) |

A also needs the client's string destructor as a new field: `ItemName` / `ItemProperties` construct a new
16-byte string object (pointer, length, 1, capacity) into the caller's slot every call, and nobody frees it,
so `event property` leaves two heap buffers in the client per call (a known limitation now). B creates no
client strings at all.

## 8. Uncached items (what scanprops does)

- Fetched entry: formatted at once.
- Announced (state 4) or no entry: requested in one round of cave passes. `PropReqCode` writes, per item, only
  the client's request call (`push id; call; add esp,4` fixed-base, `mov ecx,id; call` on the betas), 150 items
  per pass, below `IMAGEBASE+$F00`. Then the cache is read again every 50 ms; the wait ends after 1 s without a
  new answer (500 ms when only items with no entry are left), or after 15 s (constants `PROP_IDLE_MS`,
  `PROP_IDLE_NONE_MS`, `PROP_CAP_MS`). On the live shard 2 objects of 1,175 had no entry and never got an
  answer: with a 1 s wait every scan that included them took 1.25 s instead of ~0.1 s (owner chose 500 ms).
- Afterwards: an announced item still waiting stores the lines it still has (the betas keep the old tooltip) or
  `$`; an item with no entry gets one `event property` on the fixed-base clients and `$` on the betas, where
  `event property` would only request it again and give `$` after 3 s.
- No cache field (or `C_CLILOC` missing): every item gets one `event property`.

## 9. EUOMigrate

`tools/EUOMigrate/euomig/propfields.py` reads `B_PROPSTATE` and `B_PROPLIST` from code shapes (section 3 and
its own header): right on all eight builds above (7.0.29.97 to 7.0.118.46, the three betas).
`oracles.o_propcache` checks `C_PROPCACHE` in a running client (a consistent map, state bytes 0 or 4, lines
with cliloc numbers).

## 10. Hand tests (2026-11-27/28)

| stage | client | test | result |
|---|---|---|---|
| 1 | client.exe 7.0.118.46, local | backpack | 26 items: event property 1,437 ms, scanprops < 1 ms, 26/26 equal |
| 1 | | 1,024 new daggers (`[tile`), scanned as they appear | 6,891 ms while the tooltips arrived, none `$`; cached afterwards 78-94 ms |
| 1 | | self-test stages 5-6 (staff on) | 134 pass, 0 fail (5.26, 6.20 pass) |
| 2 | beta 7.0.119.0, local | backpack | 26 items: 1,000 ms vs < 1 ms, 26/26 equal |
| 2 | | 1,024 new daggers | 5,922 ms, none `$`; cached 188-203 ms |
| 2 | | self-test stages 5-6 | 134 pass, 0 fail |
| 3 | client_noenc 7.0.108.0, UODreams | every known object | 1,175: event property 82,469 ms, scanprops 1,250 ms (782 ms with the 500 ms wait), 1,175/1,175 equal |
| 3 | | bank box | 17 items: 1,218 ms vs < 1 ms, 17/17 equal |
| 3 | | uo.dll (a 64-bit FPC host) | ScanItems 966, ScanProps 665 ms, GetItem 12 values for all 966, the 12th equal to `Property` for 60/60; 11 values before any ScanProps; ScanProps with an argument: ERR_WRONGPAR |

The local clients fetch a new item's tooltip by themselves within a fraction of a second; scanprops only waits
for items it scans before that.

## 11. Open
- A later setting to choose between this implementation and option C (owner, not now).
- The second-phase ideas of section 12.7.
- The owner's live runs of section 12.8 (`prop` speed).

## 12. Property parsing: `prop` (2026-12-01)

Item 5 of the top-50 PSL ranking: getting values and facts out of an item's tooltip without string surgery.
The cache already holds each line as a cliloc number plus its arguments (section 2), so the investigation was
whether exposing that makes parsing simpler and language-independent.

### 12.1 What scripts do today

From the git-ignored `psl-scripts/` archive (top 50 PSL scripts; counts with `psl-scripts/tools/psl_scan.py` and
one copy per script): 29 scripts by 14 authors read `#Property`, with 137 `event property` sites and 317
`in` / `notin` tests (174 distinct phrases).

- **Values are cut out by position.** Uses remaining: the text after the *first* `:` of the whole tooltip (CEO,
  the same sub in 9 scripts); a BOD's amount to make: `make:` plus 8 characters (s7BodFiller, two digits only); a
  mod's value: 5 characters after its name (rank 37) or the word after the last space (rank 32); durability: after
  the `/` (rank 29) or up to it (rank 20); a container's `N items, M stones` (CEO).
- **Mods summed over worn items** take 30 to 190 lines (rank 37 `suit_properties`, rank 32, rank 18
  `ParseProperties`).
- **Text tests depend on the English wording**: `large , #spc , bulk`, `shadow , #spc , iron , #spc , ingots`.
- **Choosing items** loops `finditem` + `event property` + `wait 5` per item (about 87 sites); 79 of the 137
  `event property` sites don't wait at all.

### 12.2 A live client's cache (read-only)

2026-12-01, the owner's client on UODreams: `UOCH_n0p3_Client00.exe` = `client_beta.exe` 7.0.119.0 (same size,
another hash: a patched copy), loaded at `0x90000`, so `C_PROPCACHE` `0x1F88FD8` and `C_CLILOC` `0x6F4970` at run
time. Read with `ReadProcessMemory` only (a Python probe in the session's scratchpad, the walk of section 2). REA
was not needed: the layout and the formatter were already known (sections 2 to 4), and attaching a debugger or
Frida to a client on a live shard could trip its checks (the anti-cheat work's notes).

- 1,079 entries, every one fetched (state 0); 368 distinct clilocs. Most frequent: 501643 *locked down* (635),
  1072788 / 1072789 weight (557 / 319), 1038021 *Blessed* (410), 1041361 *a bank check* with 1074784 *Value*
  (309), 1073841 container contents (144), 1050043 *crafted by* (87), 1060636 *exceptional* (86).
- **The arguments are the values scripts want**, numbered as the template's `~n_~` tokens: durability 1060639
  `157⇥219`; weight 1072789 `2`; contents 1073841 `102⇥125⇥593` (items, most items, stones) and 1072241 with a
  fourth (most stones); lower reagent cost 1060434 `30`; skill bonus 1060451 `#1044077⇥10`; crafted by 1050043
  the name as written; a stack's name 1050039 `2⇥#1023613`.
- **Not every value is a whole number**: 1074784 `1,000,000`, weapon speed 1061167 `2.75s`, 1070721 `115.0`.
- **Some lines carry an empty argument** (a few 1072788 weight lines).
- **7 clilocs carry `#id` arguments**: 1050039, 1053099, 1060451, 1070721, 1070973, 1074267, 1080539 (names,
  skills, materials, colours).
- The name is line 1; the other lines' order varies (weight is line 2 or later).
- Uses remaining (1060584) and the BOD lines were not on that character; their texts were read from the client's
  cliloc table (all present, English), and their arguments from ModernUO's source (`SmallBOD.cs`, `LargeBOD.cs`:
  1060654 / 1060655, 1045141, the material 1045142-1045149 and 1049348-1049350, 1060656 amount, 1060658 + i
  `#item⇥amount done`).

### 12.3 The owner's decisions

1. A new command **`prop`**, verbs first, the item on every line, the answer in a new read-only **`#PropRes`**
   (VarNamesR 153): `count`, `get {line} [n]`, `find {line} [from]`, `cliloc {line}`. Every line reads the item
   now (fresh); an item not cached is asked for and waited for as `scanprops` does.
2. A line is chosen by position (1-64), cliloc number (500000 up; a 1076226 line counts as the cliloc it names)
   or text (findjournal's IN test: case ignored, `_` for a space). **`n` is the n-th argument** as sent; a `#id`
   argument reads as that cliloc's text, not title-cased.
3. **`prop filter {condition}`** after `finditem`: an `if` expression where `@line` is the line's argument 1,
   `@line:n` argument n, `@line:0` its text, `N/A` when missing; evaluated per item by `if`'s own code
   (`WordsToParList` + `EuoExpression.Eval`). It narrows FINDITEM's own results (`#FindCnt`, `#FindIndex` back to
   1, the first item selected as FINDITEM does) and stores the texts for `#FindProp`.
4. **Dynamic conditions**: the words are re-split at spaces after the line's variables are read (as
   `exevent GumpReply`), so whole conditions can sit in a variable; inside a filter a space is written `_` (keys,
   compared texts, `@` values). **`@` follows the variable rules**: built with `,` / `.` glue like a variable's
   name; `@%x` reads nothing, as `%%x` reads nothing. A condition with no `@` word gives `N/A` and changes
   nothing.
5. **uo.dll**: a Scan + Get pair, `ScanPropLines(id)` (count) and `GetPropLine(index)` (cliloc, text, arguments
   as sent with `#id` kept); no filter (programs filter in their own language).
6. No extras now (section 12.7).

### 12.4 How it is built

- `uo/uoprops.pas`: `FormatLines`' per-line body moved into `FormatLine` (same output); `TPropFormatter.View`
  gives each line's cliloc, text (its piece of `PropertyText`, so it matches `#FindProp`; per line if the pieces
  don't match) and arguments; `PropViewFromText` splits a `#Property` text (fallback items); `PropScan` fills an
  optional view store.
- `uo/uopropscan.pas`: `ReadItemView` (one item, `PropScan` on one ID) and `ScanItemViews` (the filter).
- `uo/uocommands.pas`: `KeepItems` / `KeepItemsIn` narrow `FilterList`.
- `parser/EuoPropLines.pas`: the rules, no client (unit tested). `EuoJournalSearch.HasAnyText` made public.
- `parser/EuoInterpreter.pas` `PropProc`; `uo/uowrap.pas` methods 072 / 073; checker rules
  `prop-filter-no-value`, `prop-filter-variable` and `glued-words` in a filter (`parser/EuoLint.pas`).

### 12.5 Verified

- FPCUnit: `EuoPropLinesTests` (new, 19), `UoPropsTests` (views), `EuoInterpreterTests` (no client, a sub or
  label called `prop`), `UoWrapPathTests` (dll without a client), `EuoLintTests` (the rules). Every suite but
  `TLiveClientTests` (a real-shard client was up): 1,408 tests, 0 errors, 0 failures (2026-12-01).
- `CheckDocsCoverage.ps1`, `CheckAgentPack.ps1`, `CheckSelfTestCoverage.ps1` OK; `npm run build` OK, all links
  valid; uo.dll, `EUOCli.exe` and `EasyUOReforged.exe` build in Release.
- Through `EUOCli mcp`: `euo_check` finds no warning in the self-test and the hand-test scripts and the four new
  findings in a broken script; `euo_run` without a client skips `prop` (`#PropRes` stays `N/A`) and `gosub prop`
  still reaches its sub.
- The common clilocs' English texts on the `prop` page were read from the live client's cliloc table.
- Hand tests: see 12.6.

### 12.6 Hand tests

| test | client | result |
|---|---|---|
| 1 `tests/euo/prop-hand-test-1-lines.euo` (run through `EUOCli mcp` `euo_run_live`, client 1) | beta 7.0.119.0, UODreams | 22 backpack items, the first 10 checked: the `prop get` lines joined back equal `#FindProp` for 10 of 10; line counts, name clilocs and weight values right (a blessed spellbook has no weight line: `N/A`, checked against the cache) |

| 2 `tests/euo/prop-hand-test-2-filter.euo` (the same way) | beta 7.0.119.0, UODreams | a `prop get` loop counts 2 backpack items of 2 stones or more; `prop filter @weight >= 2`, the same condition from a variable, and `@1072788 >= 2 \|\| @1072789 >= 2` each keep those 2 (`#FindCnt` 2, `#FindProp` their texts); `@1060412 >= 1 && @1060413 >= 1` keeps only the spellbook with faster cast recovery 2 and faster casting 1, the one object of the whole cache with both |

| 3 `tests/euo/prop-hand-test-3-modernuo.euo` (the same way) | beta 7.0.119.0, local ModernUO (TestReforged, staff character) | 10 pass, 0 fail: freshly added tinker tools read 63 uses by cliloc and by text; after `[serial … set UsesRemaining 7` `prop` read 7 after 62 ms; a small smith BOD: *small bulk order* at line 4, amount to make 15, item *helmet* with 0 done, *all items exceptional* at line 5; a large one: *large bulk order* and four item lines (ringmail gloves, tunic, sleeves, leggings); `prop filter @1060654 <> N/A` over 27 backpack items kept only the small BOD |

The first two runs of test 3 found no new item: the script read the backpack with `finditem * C_`, which skips the
items of a container whose gump is not open (just after logging in). The self-test reads it with `CA_`; so does the
script now.

| uo.dll (a 64-bit Python host through `ctypes`) | the same | `ScanPropLines` on the tools and both BODs of test 3: 3, 8 and 11 lines; `GetPropLine` gives each one's cliloc, text and arguments as sent (`#1025130⇥0` for the small BOD's helmet; the materials 1045142 dull copper and 1045143 shadow iron); the index past the end gives nil; no argument gives `ERR_WRONGPAR` |

Open: self-test case 6.21 (runs with the whole self-test); test 3's two steps added with section 12.8 (a change
read with no wait after the tooltip has been read: the tools' uses, an iron ingot stack's amount).

### 12.7 Second-phase ideas (not built)

- `prop total {line} {n}`: the sum of a value over the last finditem's items (the mod-summing subs of 12.1).
- Named shortcuts (`uses`, `durability`, `weight`, `contents`) for the common cliloc numbers.
- The n-th number of a line's text, for lines known only from text (old clients, objects with no cache entry).
- A `raw` form for scripts, giving a `#id` value as its number (language-independent).
- A uo.dll filter.
- **A batch form** (idea E of the speed work, 2026-12-02; not built: the owner's decision).
  `prop lines {item} {texts} [{clilocs} [{values}]]` would read the tooltip once and fill named lists (the `list`
  command's): one entry per line, in line order: its text (UTF-8, as `prop get {item} {n}`); its cliloc (0 for a
  line known only from text); its arguments joined with `$` (`list split {list} {entry} $` takes them apart; a line
  without arguments gives one empty value, as `prop get` does; `N/A` for a text-only line). `#PropRes` would be
  the number of lines, `0` (lists emptied) for an item with no tooltip, `N/A` for a broken line. The fit: `LINES`
  added to `PROP=` in `parser/EuoVocabulary.pas` (autocomplete, and `EuoLint`'s `unknown-subcommand` reads it);
  `PropVerbValid` 3-5 words; `EUOSyn.hlr` lists no `prop` verbs (only the command), so nothing there;
  `CheckDocsCoverage.ps1` then wants `prop lines` on `commands/prop.md` (one page documents every verb), plus a
  `reforged/whats-new.md` entry and a row in the agent pack's rules if it changes how scripts are written.
  uo.dll already has the batch form: `ScanPropLines` reads the item once and `GetPropLine` reads from that copy,
  so no `GetPropLines`. Worth it? After section 12.8 a `prop` line costs ~40 us, so a script like
  `equip_summary.euo` would save little: it spends a `list get` line per value instead of a `prop get` line, and
  at `#LPC 1000` every script line costs at least 50 us of the engine's wait anyway. Recommendation: not now.

### 12.8 Speed on cached tooltips (2026-12-02)

The owner measured `prop` slower than parsing `#FindProp`: `equip_summary.euo` (sums every property of what a
character wears, `#LPC 1000`) took 1.70 s on a 10-item character against 1.15 s for the text-parsing version, and
0.18 s against 0.01 s on a 2-item one: ~450 `prop` lines on tooltips already cached, 1.2-2 ms each. Goal: well
under 0.1 ms per line, no documented behaviour changed, every line still reading the item's tooltip when it runs.

**Where the time went.** A read-only probe (a `TUOCmd` whose `RWV` counts and times reads; it asks for nothing
and skips items not fetched) on the owner's client: beta 7.0.119.0 on UODreams, 13 worn items, 12 of them cached;
cliloc map 124,490 entries, tooltip cache 1,175. Per call, average over the 12 items:

| part | reads | us |
|---|---|---|
| the entry (`StlFind` on the cache, 2 reads a level; the entry; 3 reads a line) | 59 | 121 |
| cliloc lookups: a new formatter per call, so every cliloc of the item and its `#id` arguments again (~16 tree levels, 2 reads each, plus the text) | 404 | 830 |
| formatting twice (`PropertyText` for a store thrown away, then `View`), UTF-8, answer | - | 62 |
| a whole call (`ReadItemView` + `PropViewUtf8` + `PropAnswer`) | 464 | 926 |

A 15-line item: 724 reads, 1,481 us. One `ReadProcessMemory` costs 1.1 us up to 256 bytes and 1.8-2.0 us from 512
bytes to a whole 4 KB page; an item's list nodes, lines and argument texts lie on 2 to 4 heap pages.

**What changed** (the answers are the same):
- **Templates kept** (`uo/uoprops.pas` `TPropCache`, owned by `TUOCmd`): cliloc texts are looked up once while
  `TUOCmd.PropCacheKey` stays the same: the client's number, window, process handle and ID, `C_CLILOC`,
  `C_PROPCACHE`, the coin step, the cliloc manager, and the cliloc map's head node and size (one 8-byte read; the
  size follows the head on both layouts). 2 reads per call; a client switch, restart or detach, or a cliloc table
  read again, empties the cache.
- **Formatted tooltips kept per item**, keyed on the raw lines: formatting is a pure function of the lines, the
  templates and the coin step, so an entry read now whose lines (count, clilocs, argument texts) equal the stored
  ones gets the stored `#Property` text and view back (the same array); any other lines are formatted at once.
  At most 2,048 items. `PropProc` keeps the UTF-8 copy of the last view (`EuoPropLines.PropViewUtf8Keep`). The
  entry itself is read on every call: a changed tooltip shows at once.
- **Fewer reads**: `StlFind` reads each node once (children, key and the value after it; they were apart), which
  also speeds `scanbuffs`' lookups; `ReadPropEntry` reads the entry's list head and state byte together, and walks
  the lines page by page (`PropRead`: a page read once per call, its copy dropped when the call ends).
- **Less work**: `uoprops.PropReadView` reads one item without the scan's dictionaries (anything not fetched goes
  through `PropScan` as before); `FormatLines` runs once for both texts (`TextAndView`); `PropFormStr` fills a
  string sized once instead of appending letter by letter.
- **Not done.** Remembering the cache node of an item and checking it with one read: after an eviction (2,000
  entries at a time above 20,000) a freed node and its freed parent can still hold the old key and links, so the
  check would pass on freed memory. The beta entry's `+8` holds what looks like the shard's property hash (values
  like `31F2D3`, `19626E7`, all below `$4000000`, as RunUO-style hashes are); not used as the change signal: it is
  unverified, and a shard that sent changed lines under the same hash would go unseen. The lines are compared.
- The engine's 50 ms wait after every `#LPC` lines is part of the contract (owner) and stays: old scripts run
  exactly as before.

**After** (the same probe on the same client and items):

| | reads | us |
|---|---|---|
| `prop get`, tooltip already read | 17 | 41 (was 926) |
| `prop count`, the same | 17 | 41 |
| first read of an item, templates not yet known | 104 | 256 |

The entry read is 15-18 reads (about 12 in the tree, 2-4 pages) instead of 59-76. **Same answers**: a read-only
program built once against the old sources and once against the new gave the same 962 answers for the 12 items
(`count`; every line's text, values 1-3 and cliloc; `find` and `get` by cliloc and by text), 292 of them `N/A`.

Tests (no client): `UoPropsTests` (9: `Lookup` 0 times and `ReadEntry` once on a second read; a changed entry seen
on the next read; a key or coin-step change, or no key, empties the cache; other states through the scan; a scan
with the cache gives the same texts and views; the bound; `TextAndView` = `PropertyText` + `View`),
`CstDbModernBuildTests` (5 reads for a two-line entry on the fake client, an argument text across a page end, the
key following the cliloc map's head and size), `EuoPropLinesTests` (`PropViewUtf8Keep`). Every suite but
`TLiveClientTests` (a real-shard client was up): 1,418 tests, 0 errors, 0 failures; `CheckDocsCoverage.ps1`,
`CheckAgentPack.ps1`, `CheckSelfTestCoverage.ps1` OK; uo.dll, `EUOCli.exe` and `EasyUOReforged.exe` build in
Release.

**Benchmark.** `tests/euo/prop-bench.euo` (the owner's, copied): phases 3-6 run at `#LPC 100000` with 2,000
repetitions and an empty loop as long as the `prop` loop (owner's choice), since at `#LPC 1000` every script line
costs at least 50 us of the engine's wait and a phase of 600 lines holds 0 or 1 such waits (+-250 us per call).
`EasyUOReforged-before.exe` / `EUOCli-before.exe` (git-ignored, built from the sources before this change) give
the "before" run.

`prop-bench.euo` run through `EUOCli mcp` `euo_run_live` (owner's yes), client 1 = the owner's UODreams client
(beta 7.0.119.0), the same character (10 worn items, 128 tooltip lines), one run with `EUOCli-before.exe` and one
with the new `EUOCli.exe`, 2026-12-02:

| phase | before | after |
|---|---|---|
| 1 scan (`scanprops`, one item not cached and waited for) | 640 ms | 516 ms |
| 2 text (the old way) | 79 ms | 78 ms |
| 3 pattern, per call, loop included (981 calls) | 1,305 us | 270 us |
| 4 `prop get`, per call, empty loop taken off | 976 us | **63 us** |
| 5 `prop count`, the same | 984 us | 70 us |
| 6 empty loop, 2,000 turns | 110 ms | 109 ms |
| sig | 324 lines, 246 N/A, 6,444 characters | **identical** |

Phase 4 meets the target (<= 100 us). Phase 3 is 4.8x faster per call, not 10x: its figure includes the script
lines around each `prop` line (about 10: `gosub sig`, `str`, `set`, `if`), and even at `#LPC 100000` a script line
costs ~18 us of wall time (phase 6: 2,000 turns of 3 lines in 109 ms; the engine also sleeps 1 ms every 1,024
lines, `EuoExecutor`'s guard against a frozen thread, left as it is). Those ~200 us per call were there before too
(1,305 = 976 + ~330) and do not depend on `prop`, whose own share went from ~976 to ~63 us.

A change seen at once (owner's request, 2026-12-02, `euo_run_live` on the local ModernUO, beta 7.0.119.0, staff
character): new tinker tools read 26 uses, five more reads in a row 26 (from the cache), `[serial ... set
UsesRemaining 13`, then the very first `prop get` read 13 (the shard's change had arrived 62 ms after its journal
line); by text 13 too; the lines joined back equal `#FindProp` from a fresh `scanprops`
(`Tool Kit$Weight: 1 Stone$Uses Remaining: 13$`). 6 PASS, 0 FAIL.

Open (the owner's, on a live client): `equip_summary.euo` on the 10-item (<= 1.15 s) and 2-item (<= 0.03 s)
characters (its total keeps the engine's 50 ms per 1,000 lines at `#LPC 1000`); hand tests 1-3 with test 3's new
steps (test 3 needs the local ModernUO client); self-test case 6.21.
