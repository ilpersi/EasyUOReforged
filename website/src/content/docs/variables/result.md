---
title: "#Result"
description: "Value given to the last return; N/A when it had none."
kind: variable
category: result
access: rw
type: string
related: ["Return", "Gosub"]
aliases: ["return value"]
source: wiki
---

`#Result` is the value the last [`return`](/commands/return/) gave back from a sub, or `N/A` when that `return`
had no value. A `return` outside a sub leaves it as it was.

A script can also `set` it. A sub with a [namespace](/commands/namespace/) of its own does, to hand over a value
of its `!` variables before `namespace pop` hides them: `set #Result !value`, `namespace pop`,
`return #Result` (see [Write a sub](/guides/patterns/#write-a-sub)). The next `gosub` replaces `#Result`, so
copy it right after the `gosub` that set it.

## Example

```euo
gosub double 21
display ok #Result            ; 42
halt

; double: doubles a number.
; Parameters:
;   %1 number: a whole number
; Returns: in #Result, the number times 2
sub double
return %1 * 2
```
