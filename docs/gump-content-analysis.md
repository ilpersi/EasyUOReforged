# Server gump contents in client memory, and showing gumps from a script

Analysis of 2026-12-03/04 (command and variable names updated 2026-12-12 to `gump generic …` and
`#GenGump…`, shortened from `#GenericGump…` on 2026-12-13, see *Decisions on naming* in [`gump-system-prompt.md`](gump-system-prompt.md)). It continues [`gump-analysis.md`](gump-analysis.md), which covers the gump list
(`C_CONTPOS`, the `+$58` chain), the base gump fields and the `$B1` answer (its §11 already found the element
tree on 7.0.117.33). This page maps **what is inside a server gump** ("generic gump") and **how the client
builds one**, for two features:

1. commands that let a script read a server gump's contents, like Stealth's `GetGumpInfo`;
2. commands that show a gump made by the script, never sent by the shard, to replace the external MENU window,
   like Stealth's `SendGumpToClient`.

The build prompt for both is [`gump-system-prompt.md`](gump-system-prompt.md). §11 adds the ways to save a gump,
edit it outside the game (by hand or in GumpStudio) and put it in a script; the prompt builds them as its phase 3.

## 1. Sources

| Source | What | Reliability |
|---|---|---|
| client_beta.exe 7.0.119.0, PE stamp `$6AFC93F7`, relocatable, no RTTI | REA (Ghidra 12.1.4) decompilation; live reads of PID 49944 (load base `$970000`, delta `$570000`) with three server gumps open | Static and live agree on every field read |
| client.exe 7.0.118.46, PE stamp `$6AF2AF82`, fixed base, SHA-256 `3E5A0193…F41E`, RTTI present | REA decompilation only (no classic client was running) | Static; the element layout matches 7.0.117.33 (`gump-analysis.md` §11) |
| Stealth manuals: [Gumps](https://stealth.od.ua/manuals/Gumps/), [GetGumpInfo](https://stealth.od.ua/api/GetGumpInfo/), [SendGumpToClient](https://stealth.od.ua/api/SendGumpToClient/) | The model to copy: what a script sees and does | Packet-based, so only the model carries over |
| ModernUO source, `docs/modernuo-reference.md` §3.10 | How the shard treats a `$B1` for a gump it did not send | Source plus live runs |
| [GumpStudio](https://github.com/ShardTinkerer/GumpStudio) source, commit `6d37d6b` (2026-09-10), release 2.1.1 | Its file formats (§11), and its `docs/gump-commands.md`, written from an independent decompilation of the same client parser | Source read, the program not run |

Addresses below are link-time (image base `$400000`). Live addresses on the beta are these plus the load delta.

## 2. What Stealth offers, and what memory holds instead

Stealth sees the `$B0`/`$DD` packet, so it keeps the layout and the text pool exactly as sent. Reforged reads
the object the client built from that packet. Most of it survives; a few things do not.

| Stealth `TGumpInfo` | In client memory | Notes |
|---|---|---|
| Serial, GumpID | gump `B_GUMPSERIAL`, `B_GUMPTYPE` | already read by `ScanGumps` |
| X, Y | gump layout x/y (§4); on-screen position is the base gump's `+$34`/`+$38` | the client may move it to a position it remembers for that type ID (§6.4) |
| NoMove, NoDispose, NoClose | three dwords (§4), 1 = allowed | |
| NoResize | not found in the object | |
| Pages | each element's page (`+$08`), and the current page (§4) | the page count is the highest element page |
| Element arrays (one per command) | one linked list of element records in layout order (§5) | one record type for all, told apart by a kind number |
| ElemNum | position in the list; on the beta also an ordinal at `+$94` | |
| Text pool (`Text[]`) | **not kept**. Each element that shows text owns a UTF-16LE copy at `+$40` | unused pool lines are lost |
| XmfHTMLGump cliloc number | **not kept**. The parser resolves the cliloc (with `@args@` for `xmfhtmltok`) and keeps the resulting text | the text is there, the number is not |
| Tooltip cliloc | last element's `+$78` (-123 = none); its arguments in a string object near `+$7C` | |
| ItemProperty serial | last element's `+$8C` | |
| MasterGump | in a client-wide map by type ID, not in the gump | |
| — | **live state**: the text typed so far in each text entry (`+$40`), each checkbox/radio on or off (`+$60`), the current page | Stealth cannot see these until the answer is sent |

## 3. How the client builds a server gump

```
packet dispatcher (switch on the opcode)
  $B0 handler -- reads serial, type, x, y, layout, text lines from the packet
  $DD handler -- decompresses the layout and lines, closes an open OSI gump of the same type, then the same:
    new(size) ; GenericGump ctor(x, y, layout, lines, count, serial, type)
      ctor: header fields (§4), then the parser
        parser: { cmd args } ... -> one builder per command -> element records (§5)
                position from the client's memory for this type ID, if any
                [beta only] an open generic gump with the same serial AND type is deleted; the new one replaces it
                size, page visibility, text-entry drawing
                linked in at the head of the gump list (C_CONTPOS, +$58 / +$5C)
```

| Function | beta 7.0.119.0 | client.exe 7.0.118.46 |
|---|---|---|
| Packet dispatcher | `FUN_007454d0` | `FUN_0048b6f0` |
| `$B0` handler | `FUN_004335b0`, **packet in ECX** | `FUN_00464ed0`, **packet on the stack** |
| `$DD` handler | `FUN_00433b40` | `FUN_00465250` |
| Packet field readers | `FUN_0044f4c0` (ECX packet, EDX &cursor) | `FUN_0048a880` (+ 4-byte `FUN_0048aaa0`, 2-byte `FUN_0048a990`, n-byte `FUN_0048a6c0`) |
| Packet length table | `DAT_00a45918` | `DAT_00716900` |
| GenericGump ctor | `FUN_00640080`, object `$194` bytes | `FUN_004db710`, object `$F4` bytes |
| GenericGump vtable | `$00927E04` | `$006AFD6C` (RTTI `GenericGump`) |
| Base gump ctor | `FUN_0067fda0` | `FUN_004eac60` |
| Layout parser | `FUN_00640320` | `FUN_004d9cf0` |
| Element ctor | `FUN_00645600`, record `$98` | `FUN_004d43f0`, record `$94` (RTTI `GGumpItem`) |
| Link into the gump list | inline at the parser's end | `FUN_004ea8e0` (head `DAT_008dd458` = `C_CONTPOS`) |
| Position remembered per type ID | `FUN_006791f0` | `FUN_004fbe10` |
| Page visibility | `FUN_00642b30` | `FUN_004d67f0` |
| `$B1` answer builder | `FUN_00642df0` | found by EUOMigrate's `gumpfields.py` (`push 0B1h` + call on fixed-base builds) |
| Send | `FUN_004359f0` = `E_SENDPACKET` | `$00462940` = `E_SENDPACKET` |

### 3.1 The `$B0` packet as the handler reads it

Both handlers read the **whole packet, opcode first**. The reader adds the header length (3 for a
variable-length opcode, from the length table) to its cursor and checks every read against the packet length.

| Bytes | Field | Byte order |
|---|---|---|
| 1 | `$B0` | |
| 2 | packet length | **host order (low byte first)**: the client keeps lengths that way after receiving; the reader takes `*(ushort*)(packet+1)` as is. The send hook (`uoevents.pas`) already relies on the same fact. |
| 4 | serial | big-endian (`ntohl`) |
| 4 | type ID | big-endian |
| 4 | x | big-endian |
| 4 | y | big-endian |
| 2 | layout length (bytes) | big-endian (`ntohs`) |
| n | layout, ASCII | RunUO/ModernUO send it NUL-terminated, the NUL counted in the length: do the same |
| 2 | number of text lines | big-endian |
| per line: 2 + 2·n | length in characters, then the characters | UTF-16 big-endian; the handler converts them to host order |

The handler copies what it needs: the parser works on its own buffers, and every element keeps its own text.
After the call the packet buffer is no longer used, so a caller may reuse it. Lengths are 16-bit: a packet
cannot exceed 65,535 bytes (Stealth refuses past 64 KB too).

## 4. The generic gump object

All offsets inside the object. Beta minus `$98` gives the classic offset up to the serial and type; the beta then
has two more fields, so the element list is `$A0` apart.

| Field | beta 7.0.119.0 | client.exe 7.0.118.46 | Value |
|---|---|---|---|
| (base gump: vtable, `$FEEDBEEF` marker, name, position `+$34`/`+$38`, size, list links `+$58`..`+$68`) | as `gump-analysis.md` | same | |
| current page | `+$154` | `+$BC` | 1 at creation; page buttons change it |
| layout x, y | `+$164`, `+$168` | `+$CC`, `+$D0` | as sent |
| movable | `+$16C` | `+$D4` | 1; `nomove` clears it |
| disposable | `+$170` | `+$D8` | 1; `nodispose` clears it |
| closable | `+$174` | `+$DC` | 1; `noclose` clears it. A right-click close sends the answer with button 0 only when set |
| serial | `+$178` | `+$E0` | `B_GUMPSERIAL` |
| type ID | `+$17C` | `+$E4` | `B_GUMPTYPE` |
| element counter | `+$180` | — | beta only: the next ordinal |
| (byte, 1) | `+$184` | — | beta only |
| **first element** | `+$188` | `+$E8` | head of the element list (§5) |
| (0) | `+$18C` | `+$EC` | |
| focused text entry | `+$190` | `+$F0` (by analogy) | |
| object size | `$194` | `$F4` | |

Relative to the serial the page (`-$24`) and the three flags (`-$C`, `-$8`, `-$4`) sit at the same distance on
both builds; the element list does not (`+$8` classic, `+$10` beta). So the list needs a row of its own.

## 5. The element record

One record per layout command, chained from the gump's first element through `+$30` (next). Builders append at
the tail, so **list order is layout order**. A `group N` command makes a kind-0 element; the radios and
checkboxes inside it are its children (first child `+$2C`), not in the main list. Each builder also makes a
drawing object (`$108` bytes, in the gump's `+$D0` list, id = the element's ordinal); the drawing object keeps its
own copy of what it shows.

Identical on both builds up to `+$90`. The beta adds an ordinal at `+$94`, hence `$98` against `$94`.

| Offset | Meaning |
|---|---|
| `+$00` | vtable (beta `$927DE0`; HTML elements `$927DBC`) |
| `+$04` | parent group element (0 = none) |
| `+$08` | page (the `page N` in force when it was made; 0 = every page) |
| `+$0C` | copy of the page; for a group, its current page |
| `+$10` | group number |
| `+$14`, `+$18` | x, y |
| `+$1C`, `+$20` | width, height. `text` stores its measured size + 2; `croppedtext` and `textentry` store the layout's w + 2, h + 2; buttons, checkboxes and radios store the art's size |
| `+$24` | first art / gump ID: gumppic, tilepic, resizepic, gumppictiled and picinpic ID; button released art; checkbox/radio off art. **Text hue** for `text`, `croppedtext`, `textentry` |
| `+$28` | second art: button pressed art; checkbox/radio on art |
| `+$2C` | first child (groups) |
| `+$30` | next element |
| `+$38` | next text entry (the tab order) |
| `+$3C` | kind (table below) |
| `+$40` | the element's own UTF-16LE text: `text`, `croppedtext`; HTML's **resolved** text, markup included; a text entry's **live text**: each keystroke replaces it with a new buffer and frees the old one, so the shard's text is gone once the player types (seen live on both clients, §7) |
| `+$44` | button flags: bit 0 = sends an answer (layout type ≠ 0), bit 1 = page button (page_id ≠ 0) |
| `+$48` | the ID sent in the answer: button return value, switch ID, text-entry ID |
| `+$4C` | button page_id; checkbox/radio initial state (kept while the player clicks); `textentrylimited` maximum length, 1024 for a plain `textentry`; picinpic start x |
| `+$50`..`+$5C` | buttontileart: tile art, hue, art x, art y. picinpic start y at `+$50` |
| `+$60` | live state: checkbox/radio **on** (set from `+$4C` at creation, follows each click); text entry has the focus (the gump's focus field, beta `+$190` / classic `+$F0`, then points at it) |
| `+$64` | hue of `tilepichue`, `gumppichued` / `gumppicphued` (and `gumppic … hue=N`), `picinpichued` / `picinpicphued`, `tilepicasgumppic` (0 = none; the drawing object gets hue + 1) |
| `+$70` | the gump that owns it (set by the gumppic and picinpic builders) |
| `+$68`, `+$6C` | -1 |
| `+$78` | tooltip cliloc (-123 = none) |
| `+$8C` | itemproperty serial |
| `+$90` | enabled (byte, 1); a click on an element with 0 does nothing |
| `+$94` | beta: ordinal (= layout index, 1-based); -1 on HTML elements, whose ordinal is at `+$98` |
| HTML only | beta: ordinal `+$98`, word `+$9C`, HTML control `+$A0` (`$214` bytes). Classic: HTML control `+$94` (`$124` bytes). Background, scrollbar and colour: §5.2 |

**Kinds** (`+$3C`): 0 group, 1 gumppic (15: the same with a **partial** hue, `gumppicphued`, or a
`tilepicasgumppic` drawn that way), 2 tilepic, 3 resizepic, 4 text, 5 button, 6 checkbox, 7 radio, 8 textentry,
9 croppedtext, 10 html, 11 checkertrans, 12 gumppictiled, 13 buttontileart, 14 picinpic (17: partial hue,
`picinpicphued`).

### 5.1 Layout command to element

The builder's arguments are in the layout's order (RunUO/ModernUO and Stealth's manual), followed by the page and
the group in force. Read from the beta builders; the classic builders take the same arguments.

| Layout command | Builder (beta / classic) | Kind | Where its values go |
|---|---|---|---|
| `gumppic x y id [hue=h] [class=VirtueGumpItem]`, `gumppichued x y id hue`, `gumppicphued x y id hue` | `FUN_0063fdc0` → `FUN_006433e0` / `FUN_004d9970`, `FUN_004d56b0` (hued) | 1, or 15 for `phued` | id `+$24`, hue `+$64`. A bare fourth number on `gumppic` is **ignored** by the client (only `hue=` counts). `class=VirtueGumpItem` makes a larger (`$A0`) record |
| `gumppictiled x y w h id` | `FUN_00643270` / `FUN_004d55d0` | 12 | w/h, id `+$24` |
| `resizepic x y id w h` | `FUN_00643640` / `FUN_004d5870` | 3 | id `+$24`, w/h |
| `tilepic x y id`, `tilepichue x y id hue` | `FUN_00643b10` / `FUN_004d5be0` | 2 | id `+$24`, hue `+$64` |
| `tilepicasgumppic x y id a b c` | `FUN_00643d50` / `FUN_004d5d70` | 1 or 15 | id `+$24`, hue `+$64`; `b`, `c` not mapped |
| `picinpic x y id sx sy w h`, `picinpichued … hue`, `picinpicphued … hue` | `FUN_006437c0` / `FUN_004d5950` | 14, or 17 for `phued` | id `+$24`, sx `+$4C`, sy `+$50`, w/h, hue `+$64`. The source offset comes **before** the size (ServUO and ModernUO send it the other way round: GumpStudio's `gump-commands.md`) |
| `checkertrans x y w h` | `FUN_00644050` / `FUN_004d5fd0` | 11 | w/h |
| `text x y hue lineidx` | `FUN_006441c0` / `FUN_004d60b0` | 4 | hue `+$24`, text `+$40` |
| `croppedtext x y w h hue lineidx` | `FUN_00644370` / `FUN_004d61b0` | 9 | hue `+$24`, w/h + 2, text `+$40` |
| `textentry x y w h hue id lineidx`, `textentrylimited … max` | `FUN_006446d0` / not looked up (the element reads the same live) | 8 | hue `+$24`, id `+$48`, max `+$4C` (1024 for `textentry`), live text `+$40`; its edit box (beta `$108` bytes) points back at the element from its `+$58` and keeps no text of its own |
| `button x y up down type page id` | `FUN_006448e0` / `FUN_004d63d0` | 5 | up `+$24`, down `+$28`, flags `+$44`, id `+$48`, page `+$4C` |
| `buttontileart x y up down type page id art hue ax ay` | `FUN_00644a40` / `FUN_004d64f0` | 13 | as button, plus `+$50`..`+$5C` |
| `checkbox x y off on state id` | `FUN_00644bc0` / `FUN_004d6610` | 6 | off `+$24`, on `+$28`, id `+$48`, state `+$4C` and `+$60` |
| `radio x y off on state id` | `FUN_00644d20` / `FUN_004d6700` | 7 | as checkbox |
| `htmlgump x y w h lineidx bg scroll` | `FUN_006439f0` / `FUN_004d5b00` | 10 | text `+$40`; bg and scroll in the HTML control's flags, colour in its text object (§5.2) |
| `xmfhtmlgump x y w h cliloc bg scroll`, `…color … hue`, `xmfhtmltok x y w h bg scroll hue cliloc @args@` | same as htmlgump | 10 | the **resolved** cliloc text `+$40` (number not kept); bg, scroll and the colour as htmlgump (§5.2) |
| `group n` | `FUN_006431a0` / `FUN_004d5510` | 0 | children `+$2C` |
| `page n`, `endgroup`, `nomove`, `noclose`, `nodispose`, `tooltip`, `itemproperty`, `mastergump` | in the parser | — | state for the next elements, the gump flags, the last element's `+$78` / `+$8C`, a client map |
| `echandleinput`, `toggleupperwordcase`, `togglecroppedtext` | in the parser | — | each **flips a client-wide flag** (beta `DAT_00b59430`, `DAT_00b0810a`, `DAT_00b0810b`); nothing is kept in the gump. A script gump never sends them |

A text argument is an index into the packet's lines. An index past the last line gives an empty string.

### 5.2 The HTML control: background, scrollbar, colour (2026-12-06)

Read from the code of both builds (beta 7.0.119.0 and client.exe 7.0.118.46, disassembled with capstone), then
**confirmed live on both** the same day (§7: every HTML element of four ModernUO gumps). Every HTML command reaches the same builder with ten arguments: x, y, w, h, the text,
the page, the group, `bg != 0`, `scroll != 0`, and a colour (0 for `htmlgump` and `xmfhtmlgump`, the layout's
value for `xmfhtmlgumpcolor` and `xmfhtmltok`). The element constructor (beta `FUN_00646150`, classic
`FUN_004d48a0`) does the rest:

| | beta | client.exe |
|---|---|---|
| HTML control in the element | `+$A0` (`$214` bytes, `FUN_006926b0`) | `+$94` (`$124` bytes, `FUN_005066b0`) |
| **flags** in the control | `+$1F8` | `+$108` |
| text object in the control (`$2B3C` bytes, rebuilt each time the text is set) | `+$20C` | `+$11C` |
| scrollbar object in the control, **0 when there is none** | `+$210` (`$160` bytes) | `+$120` (`$D0` bytes) |
| background art, nine pieces (gump art 3000..3008 for a gump's HTML) | `+$1D4`..`+$1F4` | `+$E4`..`+$104` |
| the element, back from the control | `+$14C` | not set |

**Flags** (the dword above), set by the element constructor and written by no other code of the control:

| Bit | Meaning |
|---|---|
| `$80` | **no background**: set when the layout's `bg` is 0. The control skips its background when it is set |
| `$04` | **no scrollbar**: set when the layout's `scroll` is 0. The control then makes no scrollbar object |
| `$2000`, `$02` | always set for a gump's HTML; `$2000` picks the art set 3000..3008 |
| `$10` | set when a client-wide flag is on (beta `DAT_00b0810b`, the one `togglecroppedtext` flips, §5.1; classic `DAT_008dc92a`): not from this element's layout |

So `bg = flags and $80 = 0` and `scroll = flags and $04 = 0`; the scrollbar pointer agrees with the second.

**Colour:** the text object keeps it at `+$10` (both builds), as a 15-bit RGB value (`$7FFF` white; the link
colours at `+$18` and `+$1C` start as `$7C00`, red). When the layout gives 0, the constructor puts a default
there: **`$7BDE`** (light grey) when `scroll` is on and `bg` is off, **1** otherwise. The parser of the text
then lets a `<BODY TEXT=…>` tag replace it (`BGCOLOR`, `LINK`, `VLINK` fill `+$14`, `+$18`, `+$1C`).

Reading it back:
- `bg` and `scroll` are exact for every HTML element.
- The colour is the layout's own only for `xmfhtmlgumpcolor` / `xmfhtmltok`, and only when the text has no
  `<BODY TEXT=…>`. A colour other than the default for that `bg`/`scroll` means one of those two commands sent
  it. A colour equal to the default cannot be told apart from none, and looks the same.
- `htmlgump` has no colour argument and memory has no cliloc number (§4), so a save that writes `htmlgump` can
  keep a sent colour only inside the text, as `<BASEFONT COLOR=#rrggbb>`. Shards do exactly that: ModernUO's
  moongate gump colours the chosen facet with `<BASEFONT COLOR=#2DDC1B>…</BASEFONT>` in an `htmlgump` text, and
  that element's colour slot stays at the default (the tag is applied while drawing, not stored at `+$10`).
  Expand each 5-bit value `v` to `(v shl 3) or (v shr 2)`, so 31 becomes 255 and `$7FFF` becomes `#FFFFFF`;
  the client gets `v` back from that whether it cuts or rounds. A Reforged gump drawn that way is still to be
  seen (open item 5).

## 6. Behaviour that matters for script-made gumps

### 6.1 Clicks (beta `FUN_00645b20`)

- A button with bit 0 builds the `$B1` answer (§6.2) and then **deletes the gump**, except the OSI type IDs
  `$2410`, `$2432`, `$2448`, `$245F`..`$2462` with a button other than 0. So every answering button closes the
  gump: a menu loop shows the gump again after each answer, as Stealth scripts do.
- A button with bit 1 changes the current page locally (no answer): the gump's current page = the button's
  `+$4C` (or the group's page for a button inside a group), then page visibility and text entries are redrawn.
- A checkbox toggles `+$60`; a radio sets its own and clears **every other radio with the same group number in
  the whole gump, on every page** (seen live on both clients: the moongate's 32 radios are all group 0 on five
  pages, and a click on one page cleared the radio that was on on another).
- A right-click close (`FUN_00645040`), only when closable: the answer with button 0, then the delete.

### 6.2 The answer (beta `FUN_00642df0`)

Built only when **the serial is not 0** and the client is connected: `$B1`, serial, type ID, button, then every
checkbox/radio that is on (its `+$48`), then every text entry (`+$48` and its text, at most 239 characters,
read straight from `+$40` by `FUN_00646060`, children first; `+$40` follows each keystroke, §5). It
goes out through `E_SENDPACKET`, the function the existing click hook (`EUORGRH1`, `uoevents.pas`) already
watches. A gump with serial 0 never answers, so its clicks cannot be seen: a script gump needs a serial.

### 6.3 Replacing a gump

- **Beta 7.0.119.0:** at the end of parsing, an open generic gump with the **same serial and type ID** is
  deleted and the new one takes its place (keeping the drag state).
- **client.exe 7.0.118.46:** no such step in the parser: a second gump with the same serial is added beside the
  first.

So "update a shown gump" must delete Reforged's own previous copy first on every build, the way
`ExEv_GumpReply` already deletes a gump: `[vtable+0](1)` from the event cave, after checking `$FEEDBEEF` and the
vtable. No new address.

### 6.4 Position

After the layout is parsed the client looks up a position it remembers **for that type ID** and, when it has
one, uses it instead of the packet's x/y. A script gump shown again with the same type ID comes back where the
player dragged it.

## 7. Live results (beta 7.0.119.0 2026-12-03/04; HTML on both clients 2026-12-06)

Read with a scratch Python reader (ReadProcessMemory only) on three server gumps.

- **Tinkering menu** (serial `$13`, type `$9E26D92D`, 45 elements, page 1, all flags 1): resizepic 5054, seven
  gumppictiled 2624, checkertrans, HTML `<CENTER>TINKERING MENU</CENTER>`, `CATEGORIES`, `SELECTIONS`,
  `NOTICES`; buttons 4005/4007 with flags 1 and IDs 21 (`MAKE LAST`), 49, 42, 63, 7 (`IRON (175)`), 28, 1, 8,
  15, 22, 29, 36, 43, 50, 57; EXIT button 4017/4019 with ID 0. The category names are resolved clilocs
  (`Wooden Items`, `Tools`, …).
- **Travel gump** (serial `$11`, type `$5ADE91D7`, 26 elements): croppedtext `Towns` / `Dungeons` / `Sites`
  (w/h stored + 2), buttons 5601/5605 with IDs 4, 5, 6; HTML `<CENTER>Malas</CENTER>`.
- **Reward gump**: one long HTML text, OK = ID 1, Cancel = ID 0.
- Every element had page 0. HTML elements had ordinal -1 and their own at `+$98`.

**Text entries, checkboxes, radios and pages (2026-12-07), beta 7.0.119.0 then client.exe 7.0.118.46**, with
ModernUO's `[AddonGen` (texts `text`, four text entries, three checkboxes) and a moongate's *Pick your
destination* (32 radios on five pages, page buttons), changed one step at a time and read after each. Untouched,
the two clients gave the same values for all 115 elements (kind, position, size, hue, art, ID, page, `+$4C`,
`+$60`, text); header fields too (position `$CC`/`$D0`, flags `$D4`..`$DC`, page `$BC` on client.exe).

| Step | What changed in memory (both clients) |
|---|---|
| Untouched | `text`: hue `+$24`, measured size, text. Text entries `""`, `Server.Items`, `-128`, `127`: hue 1152, IDs 0..3, `+$4C` 1024, w/h + 2. Checkboxes on, on, off in both `+$4C` and `+$60`. Radios all off, group 0, each with its page in `+$08` and `+$0C`. Page buttons: flags 2, target page in `+$4C` |
| `XYZ` typed at the end of `Server.Items`, nothing clicked | the entry's `+$40` points at a **new** buffer holding `Server.ItemsXYZ`; its `+$60` 0 → 1; the gump's focus field (beta `+$190`, classic `+$F0`) → the element |
| Searched the whole process for the old text | the only whole `Server.Items` (beta) was the old, freed buffer, which nothing points to; on client.exe it was already overwritten. The shard's text is **not kept** |
| *Specify Z Range* ticked | its `+$60` 0 → 1, `+$4C` stays 0; the text entry loses the focus (`+$60` 1 → 0, focus field 0) |
| A page button (Trammel) | the gump's current page (beta `+$154`, classic `+$BC`) → 2; no element changes |
| A radio, then a second one on the same page | `+$60` 1 on the first; the second click sets the second and clears the first |
| Another page, a radio there | the radio that was on on the other page is cleared: a radio group is the whole gump |

The veteran reward selection menu (opened from the Reward gump) holds only resizepic, buttons, HTML and text.

**HTML background, scrollbar and colour (2026-12-06), beta 7.0.119.0 and client.exe 7.0.118.46**, the same four
ModernUO gumps open on each, read the same way. Both clients gave the same values, element for element:

| Gump (type ID) | HTML elements | Flags | `bg` / `scroll` | Scrollbar object | Colour |
|---|---|---|---|---|---|
| Help menu (`$7510FA8F`) | 10 text boxes (its pages) | `$2002` | on / on | yes | 1 (default) |
| Help menu | title, "NO …" line | `$2086` | off / off | none | 1 (default) |
| Moongate, *Pick your destination* (`$22E12657`) | 45 labels, the chosen facet as `<BASEFONT COLOR=#2DDC1B>…</BASEFONT>` | `$2086` | off / off | none | 1 (default) |
| Tinkering menu (`$9E26D92D`) | 20 labels | `$2086` | off / off | none | **`$7FFF`, sent** (`xmfhtmlgumpcolor`) |
| Reward gump (`$9ECCBC5C`) | the message box; OK, Cancel | `$2002`; `$2086` | on / on; off / off | yes; none | 1 (default) |

The text object's own flags (`+$28`) equal the control's; its four colour slots were the colour, 0, `$7C00`,
`$7C00`. Bit `$10` was never set. Not seen: `bg` on with no scrollbar, and a scrollbar with no background (where
the default colour is `$7BDE`); they rest on the code.

This was also the **first live read of the element list on client.exe**: serial `$E0`, type ID `$E4`, first
element `$E8`, the generic gump found by its RTTI name (`GenericGump`), and in each element the kind `+$3C`,
x/y/w/h `+$14`..`+$20`, text `+$40`, next `+$30` and children `+$2C`, as on the beta. The HTML control is at
`+$94` there, where the beta keeps its ordinal.

**Not yet seen live:** gumppic (and its hue), tilepic, buttontileart, picinpic, `textentrylimited`, group
elements (kind 0, `group n`), tooltips and `itemproperty`: none of the gumps tried had them. A runebook's gump
has gumppic art.

## 8. Showing a gump made by a script

### 8.1 Chosen approach (owner, 2026-12-04)

Reforged builds a standard `$B0` packet and calls the client's own **`$B0` handler** from the event cave, on
the client's main thread, as every exevent runs. The client parses the layout itself, so every element kind
works, and nothing of the gump object is built by hand.

- **One new address per build**, approved by the owner: the `$B0` handler. A value row on fixed-base clients,
  a scanned pattern on relocated betas, 0 (feature off) where unknown.
- Rejected: `new` + the ctor (two addresses plus an object-size row, and the object half-built by hand), and
  calling the dispatcher (more general than needed).

### 8.2 The call

The two builds pass the packet differently (beta in ECX, classic on the stack) and pop differently. One cave
covers both by saving ESP in a register both MSVC conventions preserve:

```
push ebx
mov  ebx, esp          ; whatever the callee pops, esp comes back from here
mov  ecx, PKT          ; beta: the packet in ecx
push PKT               ; classic: the packet on the stack
<call HANDLER>         ; push ret / push HANDLER / ret, as the other caves do
mov  esp, ebx
pop  ebx
ret
```

The packet goes in a page of its own (`VirtualAllocEx`, like the hook page), not in the cave page: the cave
page leaves `$1000 - $620` bytes for code and packet together (`ExEv_GumpReply`), and a gump with some text is
bigger. The page can be reused for the next gump (§3.1).

### 8.3 Answers

Script gumps get serials from a Reforged range (proposed: `$7F000000`..`$7FFFFFFF`, never 0, the same idea as
Stealth's `$7F000001`). A click builds the `$B1` and calls `E_SENDPACKET`. The send hook, changed (owner,
2026-12-04), records it as today and, **for a serial in Reforged's range, returns without sending**: the shard
never sees an answer to a gump it never sent. The return must pop like the send function: `ret` for cdecl,
`ret 4` for thiscall (`F_SENDTHISCALL`, already in the table).

The hook already in a running client is version 1 (`EUORGRH1`) and nothing removes it. The new hook needs a new
magic, and an attach that finds a version-1 page must be able to replace it: the jmp at `E_SENDPACKET` is
re-pointed (from the event cave, main thread) at a new page built from the old header's saved instructions, and
the old page is left as is. Without that, a client hooked by an older Reforged would send script gumps' answers
to the shard.

### 8.4 Reading a script gump

The reading commands work on script gumps too: a script can read what the player has typed or ticked **while the
gump is still open**, before any button is clicked. Writing into the gump object is not a way to change what it
shows (the drawing objects keep their own copies): show it again instead.

## 9. Risks

- **A wrong handler address** runs arbitrary client code on the main thread. The scanned pattern must be unique
  on every build it is used for, the fixed-base values checked by hand, and the feature off where the row is 0
  (as `SendExEvent` does with `E_SENDPACKET`).
- **The layout** is parsed by the same code that parses the shard's packets. Reforged builds it only from
  checked element arguments (the owner chose the element model, not raw layout text from scripts).
- **OSI type IDs** (`$2410`, `$2432`, `$2448`, `$245F`..`$2462`, `$F3ECC`, `$F3ECD`) behave differently on
  click and on `$DD`: refuse them for script gumps. Refuse serial 0.
- **Classic stacks, beta replaces** a gump with the same serial and type (§6.3): delete Reforged's own previous
  copy first.
- **Anti-cheat:** client.exe 7.0.118.46 checks for EUOX/OpenEUO names, the parent process and debuggers, and
  hides `BF.24` reports (the anti-cheat work's notes, not in `docs/`). Calling the client's own handler from the existing cave adds no new
  kind of action; no evidence was found either way about gump checks. No packet reaches the shard.
- **Hook versions** (§8.3).

## 10. MENU and gumps

| MENU 1.6 | Gump element | Difference |
|---|---|---|
| button | button (answer) | **a click closes the gump**; show it again |
| label | text / croppedtext | |
| edit | textentry / textentrylimited | read live while open, or in the answer |
| check box, radio | checkbox, radio (+ group) | |
| image | gumppic / tilepic | UO art only, no files |
| panel, group box | resizepic, checkertrans | |
| memo (read-only) | htmlgump with scrollbar | |
| tab control | page buttons + pages | the page changes locally, no answer |
| list, combo, menus, status bar, progress bar, timer | none | a list becomes buttons on pages; a progress bar a gumppictiled shown again |

The gump lives inside the game window (no second window, no focus changes) and uses the game's art. MENU keeps
its window open across clicks and has richer controls. Both stay: gumps do not replace MENU in Reforged's
contract, they give scripts the in-game choice.

## 11. Saving a gump, editing it outside the game, putting it in a script (2026-12-06)

The owner's question: how does a user save a gump, change it on their PC and include it in a script? §8 and the
build prompt only cover a gump inside one run (read, change, show). Editing a gump line by line is a lot of work,
so the owner proposed [GumpStudio](https://github.com/ShardTinkerer/GumpStudio), a visual gump editor, as the
editor in the middle. This section lists the routes, GumpStudio's formats, and what Reforged can and cannot
write for it.

### 11.1 The routes

They combine: a user can capture with one and come back with another.

| Route | Out of Reforged | Edited in | Back into a script | New address | Owner's decision (§11.8) |
|---|---|---|---|---|---|
| **A. Script lines** | `gump generic save` (or an editor command) writes `gump generic new`, `gump generic type`, one `gump generic add` per element, `gump generic show` | the script editor | they are the script | none | taken: the saved form |
| **B. GumpStudio, layout text** | Reforged writes the client's own layout text (§11.3) to a file or the clipboard | GumpStudio: *Import layout*, edit, *Export → layout* | converted once into script lines (A) (§11.5) | none | no (`gump generic load` declined, §11.8) |
| **C. GumpStudio, its `.gump` XML** | Reforged writes GumpStudio's own document file | GumpStudio: *File → Open*, *Save* | as B, reading the XML | none | not taken (§11.8) |
| **D. A Reforged exporter inside GumpStudio** | B or C to get the gump in | GumpStudio | GumpStudio's *Export* writes the script lines itself | none | proposed upstream later (§11.8) |
| **E. Exact capture** | a hook on the generic gump constructor copies the layout and text lines exactly as the shard sent them | any | any | **one more** (the constructor) | later (§11.8) |

Route A is what was proposed first; in short:
- The saved form is ordinary script text, so the editor, the checker and autocomplete already know it, the script
  stays one file, a line can use variables, and `call` takes it from another file if wanted.
- Three ways to make it, cheapest first: a phase-1 loop that writes `gump generic add #GenGumpElemKind #GenGumpElemArgs` with
  `logfile`; a `gump generic save <file>` sub-command (or `gump generic code` into a variable); an editor command
  *Tools → Insert gump* that lists the open gumps and inserts the lines at the cursor (also an EUOCli/MCP tool).
- A saved gump gets a type ID of its own (the shard's would share the client's remembered position, §6.4, and OSI
  type IDs are refused); the server's button IDs stay, and the script decides what they mean.

Routes B–D replace the editing step by a visual editor. A and B share almost everything: the writer of B is the
writer of A with another syntax, and the reader of B is needed by A's editor command too.

### 11.2 GumpStudio

- *GumpStudio Resurrection*: a rewrite (2026, .NET 10, Avalonia) of Bradley Uffner's 2004 VB.NET editor. MIT.
  Releases with NativeAOT binaries for Windows and Linux (2.0.0 on 2026-09-08 to 2.1.1 on 2026-09-10; nothing to
  install). It draws the real art from the user's UO folder (`.mul` and `.uop`), clilocs included.
- A GUI and a headless CLI, `gumpstudio`: `import [--in file.txt] [--out file.gump]` (or standard input), `export
  --in file.gump --format layout|pol|runuo|sphere|uox3 [--dialect …] [--out file]`, `render` to PNG.
- It knows every command of the client's layout table, read from the client's `parseGumpDefinition`; its
  `docs/gump-commands.md` agrees with §5.1 on every point both cover (button slots, `picinpic` order, `xmfhtmltok`
  order, the ignored bare `gumppic` hue, tooltips attaching to the previous element, groups not spanning pages).

| Format | GumpStudio reads | GumpStudio writes | Notes |
|---|---|---|---|
| **Layout text**, the client's own grammar (`[layout]` commands + texts) | *File → Import layout* (a window that pastes from the clipboard), CLI `import` | *Export → layout*, CLI `export --format layout` | the interchange form: what packet sniffers dump and shard authors paste. §11.3 |
| `.gump`, its own XML document (format version 4) | *File → Open*, CLI `--in` | *File → Save* | hand-written XML: `<gump version="4">`, `<properties x y movable closable disposable typeId …>`, one `<page>` per page with one element per child (`<button x y normalId pressedId kind param …>`, `<label>`, `<html kind clilocId scrollbar background color>`, …). Unknown attributes are ignored, a newer version is refused |
| `.gump` / `.gumpling` of GumpStudio 1.8 (.NET BinaryFormatter) | *Import a GumpStudio 1.8 file* | no | legacy only |
| POL, RunUO/ServUO C#, Sphere 0.56/0.99, UOX3 JS | no | *Export* | shard scripts; of no use to Reforged |

### 11.3 Layout text as GumpStudio reads and writes it

**Reading** (`LayoutStringParser`, lenient by design, never refuses a whole paste):
- `//` lines are comments. A header like `// Gump 0x1CC at (50, 50) — serial 043CAD798` sets the type ID and the
  position; the serial is ignored.
- `[layout]` and `[text]` (or `[data]`, `[strings]`) mark the sections; both are optional.
- Commands `{ verb n n … }`: braces optional, several per line, extra spaces ignored; numbers decimal or `0x`; from
  the first `@` on, the argument list of `tooltip` / `xmfhtmltok`.
- `nomove`, `noclose`, `nodispose`, `mastergump`, the three toggles become gump properties. Unknown commands, too
  few arguments and the Enhanced Client's `kr_` commands become warnings.
- In the text section **each line is one text**, numbered from 0 in order; one pair of outer braces is stripped and
  the line trimmed.

**Writing** (`LayoutScriptBuilder`): comments (`// Opens at x,y`, `// movable=1 closable=1 disposable=1`), then
`[layout]` with the gump-level tokens and one `{ command }` per line (`endgroup` after each group, `gumppichued`
for a full tint), then `[data]` with one `index<TAB>text` line per text, line breaks replaced by spaces.

**A mismatch, read from the source and not run:** the importer does not strip the `index<TAB>` that its own export
writes, so re-importing an export would put `0<TAB>`, `1<TAB>`, … in front of every text. Reforged therefore
**writes** the form captures use (`[text]` + `{ text }` lines) and **reads both**.

What a text cannot carry: a line break (one line per text), leading or trailing spaces (trimmed). A `{` or `}`
inside a text is fine in the text section, never inside a command.

### 11.4 What Reforged can write from a gump in memory

Every element record maps back to its layout command (§5.1 read backwards), so a read gump becomes layout text
close to a capture:

| Kept | Lost or approximated |
|---|---|
| resizepic, gumppictiled, checkertrans; gumppic / tilepic / picinpic with their hue and partial-hue form (`+$64`, kinds 15 and 17); every HTML element's `bg` and `scroll` (§5.2) | **cliloc numbers**: `xmfhtmlgump`, `…color` and `xmfhtmltok` come out as `htmlgump` with the resolved text (GumpStudio shows the text; fine for a gump Reforged shows) |
| text, croppedtext (w/h minus the 2 the client adds), textentry and textentrylimited | the `xmfhtmlgumpcolor` / `xmfhtmltok` colour: `htmlgump` has no colour argument, so it goes into the text as `<BASEFONT COLOR=…>`, as shards do (§5.2; a Reforged gump drawn that way not seen yet) |
| button (type from bit 0 of `+$44`, page `+$4C`, ID `+$48`), buttontileart | a tooltip's arguments (only its cliloc `+$78` is mapped) |
| checkbox, radio, group / endgroup, page | `tilepicasgumppic`'s `b`, `c` |
| tooltip cliloc, itemproperty | `mastergump`, the three toggles (client-wide, §5.1), unused text lines |
| nomove / noclose / nodispose, position, type ID (as the header comment) | the serial (not wanted) |

A save writes the values the shard sent (owner, §11.8): a checkbox or radio's initial state from `+$4C`, not its
state now (`+$60`). A text entry is the exception: its only text, `+$40`, follows the typing, and the client keeps
no copy of the shard's text (§7, both clients), so a save made after the player typed writes the typed text.
Only route E could keep the shard's.

### 11.5 Back from GumpStudio into a script

GumpStudio's output is layout text (*Export → layout*, or copied) or its `.gump` XML. Three ways in:

1. **Convert once into script lines** (route A's lines): an editor command (*Insert gump from layout*, from a file
   or the clipboard) and the same in EUOCli. Each layout command becomes one `gump generic add`, through the same checks as
   a typed line; an unknown command is reported, not passed on. The script keeps the element model, stays one file
   and can be edited further. No owner decision changes.
2. **`gump generic load <file>` at run time** (declined, §11.8): the layout file ships beside the script, and a change made
   in GumpStudio needs no conversion step. It would still go through the element model (parsed, checked, rebuilt
   by Reforged's own packet builder; no text from the file reaches the client unchecked), but it is layout text
   coming from a script, which the owner ruled out for phase 2, and the owner kept that ruling.
3. **Route D** (later, proposed upstream once 1 works in Reforged, §11.8): GumpStudio's *Export* writes the script
   lines itself. A GumpStudio converter is one class (`IGumpConverter`: id, name, extension,
   `Convert(GumpLayout, options)`) plus one line in `GumpConverters.All`,
   and its layout IR has already settled absolute positions, pages, radio groups and text slots. It needs the
   GumpStudio maintainer to accept it, or a fork to keep up.

### 11.6 The easy path, end to end (proposal)

1. With the gump open in the game: *Tools → Copy gump for GumpStudio* in the editor (or a two-line script:
   `gump generic read`, `gump generic save tinker.txt layout`). The layout text goes to the clipboard or the file.
2. In GumpStudio: *File → Import layout*. The window fills itself from the clipboard when the text looks like a
   layout. Accept, edit with the real art, then *Export → layout* (to a file, or copy it).
3. In the editor: *Tools → Insert gump from layout*. The `gump generic new … gump generic show` lines land at the cursor. Run the
   script, look at the gump in the game, go back to GumpStudio if needed.

A gump designed from scratch in GumpStudio needs only steps 2 and 3.

### 11.7 Route E: an exact capture

Both packet handlers end in the generic gump constructor, which receives the layout and the text lines already
decompressed (`$DD` too): beta `FUN_00640080`, client.exe `FUN_004db710`, both `(x, y, layout, lines, count,
serial, type)`. A hook at its entry, built like the send hook, could copy the layout string and the lines into a
page of its own: exactly what a packet sniffer sees, cliloc numbers included. Costs: one more address per build
(the owner's rule), a hook that copies variable-length strings (more machine code inside the client), and only
gumps opened after the hook is in. Reading memory (§11.4) gives a user everything needed to edit a gump; E adds
the cliloc numbers and the exact text pool.

### 11.8 Owner's decisions (2026-12-06)

1. **Format: layout text.** Reforged writes and reads the client's layout text (§11.3), to a file or the
   clipboard. GumpStudio's `.gump` XML (route C) is not written or read.
2. **Back into a script: converted once** into script lines (§11.5, way 1), by an editor command and the same in
   EUOCli. No `gump generic load`: scripts still hand Reforged no raw layout text.
3. **Route E (capture hook): later.** Reading from memory comes first, with no address beyond the approved `$B0`
   handler; the capture hook is decided once saving from memory has been tried.
4. **Route D (a Reforged exporter in GumpStudio): propose it upstream later,** as an addition once export and import
   work well in Reforged.
5. **A saved gump carries the shard's values,** not the current ones: a checkbox or radio's initial state
   (`+$4C`), and for a text entry the shard's text only until the player types: after that the client has only the
   typed text (§11.4, §7).

## 12. Open items

1. Live checks of the element kinds: **done 2026-12-07 on both clients** for text, text entries (typing, focus, the
   shard's text not kept), checkboxes, radios (group = whole gump) and pages (§7). Still open: the kinds no gump
   tried had (gumppic, tilepic, buttontileart, picinpic, `textentrylimited`, groups, tooltips, `itemproperty`):
   phase 1's hand tests, with a runebook or another gump that has them.
2. Live check of the whole element read on client.exe 7.0.118.46: **done 2026-12-06/07** for the header (`$BC`,
   `$CC`/`$D0`, `$D4`..`$DC`, `$E0`, `$E4`, `$E8`, focus `$F0`), the list links and every kind item 1 covers;
   the rest as item 1.
3. The first-element and page offsets on older milestones (serial `$D8` builds and others): derive with
   EUOMigrate, from the answer function (it walks the element list) and the page-visibility function.
4. The `$B0` handler on every supported build: values for fixed-base milestones, a unique pattern for the
   relocated betas, and EUOMigrate knowledge so the next build gets it.
5. The HTML control's background, scrollbar and colour: **mapped 2026-12-06** from the code and confirmed live on
   both clients (§5.2, §7; the gumppic hue too, `+$64`, from `FUN_006433e0`; the `$A0` record is only for
   `class=VirtueGumpItem`). Left: the two mixed cases (`bg` without `scroll`, `scroll` without `bg`) if a gump
   with them turns up, and, once phase 2 can show gumps, a Reforged gump whose `htmlgump` text starts with a
   converted `<BASEFONT COLOR=#rrggbb>`, to see the colour come out the same as the sent one.
6. A hand test of the length-word byte order by calling the handler directly (static evidence says host order).
7. GumpStudio 2.1.1 run for real: import a layout text Reforged wrote, export it back, and confirm the
   `[data]` mismatch of §11.3.
