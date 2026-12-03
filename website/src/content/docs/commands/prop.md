---
title: "Prop"
description: "Reads an item's property lines by cliloc number, position or text: a line's text and its values (uses left, durability, a resist), and keeps only the found items whose properties pass a condition. The answer goes to #PropRes."
kind: command
category: client
syntax: "prop count {item}\nprop get {item} {line} [n]\nprop find {item} {line} [from]\nprop cliloc {item} {line}\nprop filter {condition}"
origin: reforged
needsClient: true
sets: ['#PropRes', '#FindCnt', '#FindProp']
related: ['#PropRes', 'ScanProps', '#FindProp', 'FindItem', 'event Property', '#Property', 'dll:ScanPropLines', 'dll:GetPropLine']
dll: ScanPropLines
aliases: ['properties', 'property', 'tooltip', 'item properties', 'uses remaining', 'charges', 'durability', 'weight', 'resists', 'mods', 'cliloc', 'filter items', 'bulk order', 'bod']
---

`prop` reads the property tooltip of an item, the text that pops up when you hover over it, one line at a
time. It finds a line by its **cliloc number** (the number the shard sends for it, the same whatever the
client's language), by its **position**, or by a **piece of its text**, and gives the line's text or one of
its **values**. After a [`finditem`](/commands/finditem/), `prop filter` keeps only the items whose properties
pass a condition. Each line answers in [`#PropRes`](/variables/propres/).

```euo
set %tool ABCDEFG                   ; the ID of a tool
prop get %tool 1060584 1            ; uses remaining
if #PropRes < 10
  log The tool has #PropRes uses left
halt
```

| Line | `#PropRes` |
|---|---|
| `prop count {item}` | How many lines the tooltip has, the name included; `0` when it has none. |
| `prop get {item} {line}` | The line's text, as [`#Property`](/variables/property/) shows it. |
| `prop get {item} {line} {n}` | The line's `n`-th value (see [Values](#values)); `0` gives the text. |
| `prop find {item} {line} [from]` | The position of the first line that matches, from position `from` on (1 when left out); `0` if none. |
| `prop cliloc {item} {line}` | The line's cliloc number. |
| `prop filter {condition}` | Keeps the items of the last `finditem` whose properties pass the condition; how many it kept (see [Filtering found items](#filtering-found-items)). |

`{item}` is the ID of an item or a character, as [`event Property`](/commands/event/property/) takes it:
`#FindID`, `#BackpackID`, a `%variable`. A line with a missing word, a word after `prop` it doesn't know, or a
line or value the item doesn't have sets `#PropRes` to `N/A`.

## Choosing a line

| `{line}` | Chooses |
|---|---|
| `1` to `64` | The line at that position. Line 1 is the item's name. |
| `500000` and up | The first line with that cliloc number: `1060639` is the durability line. |
| anything else | The first line whose text contains it: `durability`, `lower_reagent_cost`. |

A text is compared the way `in` compares: case doesn't matter, and `_` stands for a space, so one word can
hold a text with spaces. A number from 65 to 499999 is looked for as text too (`219`).

Cliloc numbers are the safer choice: they don't depend on the client's language or on how a text is worded.
[Common property lines](#common-property-lines) lists the usual ones, and
[Finding IDs](/guides/finding-ids/#a-property-lines-cliloc-number) shows how to read them off any item.

```euo
set %bag ABCDEFG                    ; the ID of a bag
prop count %bag
set %lines #PropRes
prop get %bag 1073841 1             ; Contents: 12/125 items, 30 stones
set %items #PropRes
prop get %bag 1073841 3
log The bag holds %items items, #PropRes stones, in %lines tooltip lines
halt
```

## Values

The shard sends each property line as a cliloc number plus its values, and the client puts the values into
the cliloc's text in place of `~1_...~`, `~2_...~` and so on. `prop get {item} {line} {n}` gives value `n`:

| The line shows | Cliloc text | Value 1 | Value 2 |
|---|---|---|---|
| Durability 157 / 219 | `durability ~1_val~ / ~2_val~` | `157` | `219` |
| Weight: 2 Stones | `Weight: ~1_WEIGHT~ stones` | `2` | |
| Lower Reagent Cost 30% | `lower reagent cost ~1_val~%` | `30` | |
| Tailoring +10 | `~1_skillname~ +~2_val~` | `Tailoring` | `10` |
| Crafted By Shaka Of Virgo | `crafted by ~1_NAME~` | `Shaka of Virgo` | |

- A value is what the shard sent, so it is not always a whole number: a bank check's value is `1,000,000`
  and a weapon's speed `2.75s`. Compare those as text: `<` and `>` are false for them.
- A value that is itself a cliloc (the skill above, a stack's item name) reads as that cliloc's text.
- A value keeps its own spelling; the line's text has every word capitalised.
- A line without values, such as *Exceptional*, has one empty value: `prop get %item exceptional 1` is empty
  when the line is there and `N/A` when it isn't.

## Common property lines

The numbers EA's clients and the free shards (ModernUO, RunUO, ServUO) use. A shard can add its own;
[Finding IDs](/guides/finding-ids/#a-property-lines-cliloc-number) shows how to read any line's number.

| Property | Cliloc | Values |
|---|---|---|
| Uses remaining | `1060584` | 1: uses left |
| Charges | `1060741` | 1: charges |
| Durability | `1060639` | 1: now, 2: most |
| Weight | `1072788` (1 stone), `1072789` (stones) | 1: stones |
| Contents of a container | `1073841` | 1: items, 2: most items, 3: stones |
| Contents with a weight limit | `1072241` | 1: items, 2: most items, 3: stones, 4: most stones |
| A stack's name (line 1) | `1050039` | 1: amount, 2: item name |
| Crafted by | `1050043` | 1: the crafter |
| Exceptional | `1060636` | none |
| Blessed | `1038021` | none |
| Insured | `1061682` | none |
| Strength requirement | `1061170` | 1 |
| Physical, fire, cold, poison, energy resist | `1060448`, `1060447`, `1060445`, `1060449`, `1060446` | 1: percent |
| Lower mana cost, lower reagent cost | `1060433`, `1060434` | 1: percent |
| Faster casting, faster cast recovery | `1060413`, `1060412` | 1 |
| Spell damage increase | `1060483` | 1: percent |
| Hit chance increase, defense chance increase | `1060415`, `1060408` | 1: percent |
| Strength, dexterity, intelligence bonus | `1060485`, `1060409`, `1060432` | 1 |
| Luck | `1060436` | 1 |
| Skill bonus | `1060451` to `1060455` | 1: the skill, 2: the bonus |
| Weapon damage | `1061168` | 1: lowest, 2: highest |
| Weapon speed | `1061167` | 1: seconds, written like `2.75s` |
| Small, large bulk order | `1060654`, `1060655` | none |
| Bulk order: all items exceptional | `1045141` | none |
| Bulk order: the material | `1045142` to `1045149` (dull copper to valorite ingots), `1049348` to `1049350` (spined, horned, barbed leather) | none |
| Bulk order: amount to make | `1060656` | 1: amount |
| Bulk order: each item and how many are done | `1060658` to `1060663`, one per item (`1060658` on a small one) | 1: the item, 2: how many are done |

## Filtering found items

`prop filter` works on the items the last [`finditem`](/commands/finditem/) found. It reads all their
tooltips at once, as [`scanprops`](/commands/scanprops/) does, and keeps only the items whose properties pass
the condition. Afterwards [`#FindCnt`](/variables/findcnt/) counts only those,
[`#FindIndex`](/variables/findindex/) is back at 1, [`#FindID`](/variables/findid/) is the first of them, and
[`#FindProp`](/variables/findprop/) shows each one's tooltip text. `#PropRes` is how many were kept.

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

A second `prop filter` narrows what the first one kept, so two filters in a row work like one with `&&`. To
start again from every item, run `finditem` again.

### How a condition is written

The condition is an [`if`](/commands/if/) condition: the same operators, the same order, the same rules. The
only new thing is the `@` word, which stands for one of the item's values. For each item, `prop filter` puts the
item's values in place of the `@` words, works the condition out exactly as `if` would, and keeps the item when
it is true.

| Word | For each item, it is |
|---|---|
| `@{line}` | The line's first value. |
| `@{line}:{n}` | Its `n`-th value. |
| `@{line}:0` | Its text. |

`{line}` chooses a line as [above](#choosing-a-line): a cliloc number (`@1060433`), a position (`@1` is the name)
or a piece of the text (`@lower_mana_cost`).

Around the `@` words you write what `if` takes:

- **Compare** with `=`, `<>`, `<`, `>`, `<=`, `>=`, and test a text with `in` and `notin` (case is ignored).
- **Combine** conditions with `&&` (and) and `||` (or), and turn one round with `!` (not).
- **Group** with parentheses, nested as deep as you need:
  `( @1060433 >= 10 || @1060434 >= 20 ) && ( @1060412 >= 2 || ( @1060413 >= 1 && @1060483 >= 10 ) )`.
  The innermost pair is worked out first.
- **Calculate** with `+`, `-`, `*`, `/`, `%` and `abs`, on whole numbers.

Where there are no parentheses, the [order of operations](/language/operators/#order-of-operations) decides,
as in `if`: calculations first, then comparisons, then `&&`, then `||`. So
`@1060433 >= 10 || @1060434 >= 20 && @1060412 >= 2` means
`@1060433 >= 10 || ( @1060434 >= 20 && @1060412 >= 2 )`, and `!` takes only the word right after it: write
`! ( @1060636 <> N/A )`, not `! @1060636 <> N/A`. When in doubt, add parentheses.

Every word, operator and parenthesis needs a space on both sides, as in `if`: `@1060433>=10` is one word, a
line called *1060433>=10* that no item has. [`EUOCli check`](/guide/euocli/) warns about it.

**A value the item doesn't have** is `N/A`, and it behaves as any text does in `if`:

- `<`, `>`, `<=` and `>=` are false: for an item without lower mana cost, `@1060433 >= 10` and `@1060433 < 10`
  are both false.
- `=` and `<>` compare it as text: `@1060636 = N/A` holds for an item without the line *exceptional*, and
  `@1060636 <> N/A` for one that has it.
- In a calculation it counts as `0`: in `@1060448 + @1060447 >= 30`, an item without a fire resist adds 0.
  Dividing by 0 gives 0, so `@1060639:1 * 100 / @1060639:2 < 50` would also keep every item that has no
  durability line (0 is below 50). Test that the line is there first:
  `@1060639 <> N/A && @1060639:1 * 100 / @1060639:2 < 50`.

A value that is not a whole number (`2.75s`, `1,000,000`) behaves the same way: compare it as text.

### Examples

One condition for each way of filtering. Each goes after `prop filter`, as in the scripts below; `%min`, `%op`,
`%cl`, `%n` and `%cond` are variables the script sets first.

| To keep the items that | Condition |
|---|---|
| have lower mana cost 10 or more (a line by its cliloc number) | `@1060433 >= 10` |
| the same, the line found by its text | `@lower_mana_cost >= 10` |
| are a stack of 100 or more (line 1 by position: a stack's name has the amount as its first value) | `@1 >= 100` |
| have a name that contains *ring* (a line's text, `:0`) | `ring in @1:0` |
| have a name without *bone* in it | `bone notin @1:0` |
| have a durability of 200 or more at most (a second value, `:2`) | `@1060639:2 >= 200` |
| are exceptional (they have the line) | `@1060636 <> N/A` |
| are not blessed (they don't have the line) | `@1038021 = N/A` |
| were crafted by Shaka of Virgo (a text value; `_` for each space) | `@1050043 = Shaka_of_Virgo` |
| were crafted by anyone with *shaka* in the name | `shaka in @1050043` |
| give +10 or more to Magery (a skill bonus line, found by its skill) | `@magery:2 >= 10` |
| have both lower mana cost 10+ and faster cast recovery 1+ (and) | `@1060433 >= 10 && @1060412 >= 1` |
| have a fire or a cold resist of 15 or more (or) | `@1060447 >= 15 \|\| @1060445 >= 15` |
| are not exceptional (not) | `! ( @1060636 <> N/A )` |
| have lower mana cost 10+ or lower reagent cost 20+, and also faster cast recovery 2+, or faster casting 1+ with spell damage 10+ (nested parentheses) | `( @1060433 >= 10 \|\| @1060434 >= 20 ) && ( @1060412 >= 2 \|\| ( @1060413 >= 1 && @1060483 >= 10 ) )` |
| have resists adding up to 70 or more (a calculation; a missing resist adds 0) | `@1060448 + @1060447 + @1060445 + @1060449 + @1060446 >= 70` |
| are worn below half their durability (a calculation on two values, once the line is there) | `@1060639 <> N/A && @1060639:1 * 100 / @1060639:2 < 50` |
| have fewer than 10 uses left | `@1060584 < 10` |
| are small exceptional shadow iron bulk orders for 20 items | `@1060654 <> N/A && @1045141 <> N/A && @1045143 <> N/A && @1060656 = 20` |
| reach a minimum held in a variable | `@1060433 >= %min` |
| pass a comparison held in a variable (`%op` is `>=`, say) | `@1060433 %op %min` |
| have the line whose cliloc number a variable holds | `@ , %cl >= 10` |
| have that line's `n`-th value, `n` held in a variable | `@ , %cl , : , %n >= 200` |
| pass a whole condition held in a variable | `%cond` |

This keeps the pieces of jewelry a caster wants, with the nested condition of the table:

```euo
finditem * C_ , #BackpackID
; (lower mana cost 10+ or lower reagent cost 20+) and
; (faster cast recovery 2+ or (faster casting 1+ and spell damage increase 10+))
prop filter ( @1060433 >= 10 || @1060434 >= 20 ) && ( @1060412 >= 2 || ( @1060413 >= 1 && @1060483 >= 10 ) )
log #PropRes items pass
if #FindCnt > 0
{
  for #FindIndex 1 #FindCnt
    log #FindID #FindProp
}
halt
```

This one counts the bulk orders a smith can fill with shadow iron, all exceptional, 20 at a time:

```euo
finditem * C_ , #BackpackID
prop filter @1060654 <> N/A && @1045141 <> N/A && @1045143 <> N/A && @1060656 = 20
log #PropRes small exceptional shadow iron bulk orders for 20
halt
```

This one keeps what you wear with resists adding up to 70 or more, then the items worn below half their
durability among them, with a second filter:

```euo
finditem * C_ , #CharID
prop filter @1060448 + @1060447 + @1060445 + @1060449 + @1060446 >= 70
log #PropRes worn items have 70 or more resists in all
prop filter @1060639 <> N/A && @1060639:1 * 100 / @1060639:2 < 50
log #PropRes of them are below half their durability
halt
```

### A condition built at run time

The condition is read after the line's variables are, and its words are then cut again at every space. So a
whole condition, or any part of it, can come from a variable:

```euo
set %lmc 10
set %wantfcr 1
set %cond @1060433 , #spc , >= , #spc , %lmc
if %wantfcr = 1
  set %cond %cond , #spc , && , #spc , @1060412 , #spc , >= , #spc , 1
finditem * C_ , #BackpackID
prop filter %cond
log #PropRes items pass %cond
halt
```

Parentheses can be put in a variable too: `set %cond ( , #spc , %cond , #spc , ) , #spc , || , #spc , @1060636 , #spc , <> , #spc , N/A`
wraps the condition so far in a pair and adds *or exceptional*.

The minimum, the operator and the line can each come from a variable on their own:

```euo
set %cl 1060433                    ; lower mana cost
set %op >=
set %min 10
finditem * C_ , #BackpackID
prop filter @ , %cl %op %min
log #PropRes items have lower mana cost %op %min
halt
```

That is why, inside a filter, a space is written `_`: in a line's name (`@lower_mana_cost`), in a text you
compare (`@1050043 = Shaka_of_Virgo`), and in what an `@` word gives (its spaces become `_`).

An `@` word follows the rules of a variable's name: you build it with `,` or `.` as you build a variable's name,
and it reads another variable only through them:

| Written | The filter gets |
|---|---|
| `@ , %cl` or `@ . %cl` | `@1060433` when `%cl` is `1060433`. |
| `@ , %cl , : , %n` | `@1060639:2` when `%cl` is `1060639` and `%n` is `2`. |
| `@%cl` | `@%cl`: no variable is read, just as `%%cl` reads none, so it matches no line. |

A filter with no `@` word at all gives `N/A` and changes nothing, so a misspelled variable can't empty the
found items by mistake. [`EUOCli check`](/guide/euocli/) warns about both.

## Items without a tooltip yet

Each `prop` line reads the item's tooltip when it runs, so it sees a change at once (a charge used, a stack
split). An item whose tooltip the client hasn't fetched yet is asked for and waited for the way
[`scanprops`](/commands/scanprops/#items-without-a-tooltip-yet) does it, and `prop filter` asks for all of them at
once. On a client where the tooltip cache can't be read, or for an object the client has nothing for, `prop`
uses `event Property`'s text: positions and texts still work, but cliloc numbers and values read `N/A`
(`prop cliloc` gives `0`).

## Notes

- Only `prop filter` changes anything: the found items and the texts `#FindProp` shows. `#Property`,
  `event Property` and `scanprops` behave as before.
- The texts are in UTF-8, as `#FindProp`'s are.
- Like `finditem`, it does nothing without a client.

## Reforged notes

New in EasyUO Reforged. A line starting with the word `prop` used to be ignored; a sub or label called `prop`
keeps working. Its uo.dll methods are [`ScanPropLines`](/dll/scanproplines/) and
[`GetPropLine`](/dll/getpropline/). How the client keeps the lines is described in the repository's
`docs/property-cache-analysis.md`.
