---
title: "Sub"
description: "Starts a named block of lines that gosub can call."
kind: command
category: flow
syntax: "sub {name}\n...\nreturn [value]"
related: ["gosub", "return", "goto"]
aliases: ["subroutine", "function", "procedure"]
source: wiki
---

`sub` starts a sub: a named group of lines that [`gosub`](/commands/gosub/) runs, ending with
[`return`](/commands/return/). Parameters passed by `gosub` are in `%1`, `%2`, … and their number is in
`%0`.

```euo
gosub say hello world
halt

; say: shows two words and how many words it was given.
; Parameters:
;   %1 first: a word
;   %2 second: another word
; Returns: nothing
sub say
  display ok %0 words: %1 %2
return
```

## Writing a sub

Every `%` variable belongs to the whole script, so a sub that reads variables set somewhere else can only be
understood by reading the whole script. Write each sub so that it reads on its own:

- a comment above the `sub` line says what it does, what each parameter holds (`Parameters:`) and what it
  gives back (`Returns:`);
- it gets everything it needs as parameters of its `gosub`;
- its own variables are `!` variables in a [namespace](/commands/namespace/) of its own, and its result goes
  back with `return`.

[Write a sub](/guides/patterns/#write-a-sub) shows it whole, with a sub that gives back more than one value and
one that calls itself.

## Where to put subs

When the normal flow of the script reaches a `sub` line, it does not run the sub: it jumps over it, to the
line after the sub's **first** `return`. A sub with an early `return`, such as one inside an `if`, is
therefore not skipped completely: the script lands in the middle of it. Two ways to avoid that:

- **Put the subs after the main part of the script**, after its `halt` or its final `goto`, where the flow
  never reaches them. This is the usual layout.
- **Or wrap the body in a block** right after the `sub` line. The script then skips the whole block:

```euo
; check: says whether a number is other than 0.
; Parameters:
;   %1 number: a whole number
; Returns: in #Result, 0 when the number is 0, else 1
sub check
{
  if %1 = 0
    return 0
  return 1
}

set %x 0
gosub check %x
display ok #Result         ; 0
halt
```

## Details

- Names are not case-sensitive. When two subs have the same name, `gosub` uses the last one in the script.
- Leave a sub with `return`, never with [`goto`](/commands/goto/).
