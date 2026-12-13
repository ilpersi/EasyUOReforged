---
title: "Return"
description: "Ends a sub and goes back to the line after its gosub, optionally with a value."
kind: command
category: flow
syntax: "return [value]"
related: ["gosub", "sub", "#Result"]
source: wiki
---

`return` ends the [`sub`](/commands/sub/) it is in. The script goes on with the line after the
[`gosub`](/commands/gosub/) that called it.

## Parameters

| Parameter | Meaning |
|---|---|
| `value` | Optional. A value or [expression](/language/expressions/) to put in [`#Result`](/variables/result/). Without it, `#Result` reads `N/A`. |

A `return` that is not inside a sub called with `gosub` does nothing at all, and leaves `#Result` as it was.

A sub that keeps its own `!` variables in a [namespace](/commands/namespace/) of its own puts its value in
`#Result` before `namespace pop`, which hides them, and then returns it: `set #Result !value`,
`namespace pop`, `return #Result`. See [Write a sub](/guides/patterns/#write-a-sub).

## Example

```euo
gosub lowercase #CharName
event sysmessage My name is #Result
halt

; lowercase: writes a text in lower case.
; Parameters:
;   %1 text: the text
; Returns: in #Result, the text in lower case
sub lowercase
  str lower %1
return #StrRes
```
