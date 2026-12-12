"""Gump object fields read from the client's code: B_GUMPART, B_GUMPMIN, B_GUMPSERIAL, B_GUMPTYPE
(uo\\uoclidata.pas, the ScanGumps rows; docs\\gump-analysis.md sections 3, 4, 10 and 11), and the rows
`gump generic read` needs to walk a server gump's elements: B_GUMPITEMS, B_GUMPPAGE, B_GUMPFLAGS, B_GUMPHTML,
B_GUMPHTMLFLAGS, B_GUMPHTMLTEXT (docs\\gump-content-analysis.md sections 4, 5.2 and 6).

Each one is an offset inside a gump object, found from a code shape that is the same on every build
checked (7.0.29.97, 7.0.61.13, 7.0.117.x, 7.0.118.46 and the relocatable beta):

  serial, type ID  the generic gump's reply function, which builds the $B1 packet a button click
                   sends. It starts by copying `this` (ecx) into a register R and testing the serial
                   at [R+X]; after the $B1 opcode is stored (`push 0B1h` + call on the fixed-base
                   builds, `mov byte [esp+..], 0B1h` on the beta) it loads the type ID at [R+X+4].
                   This is the strongest evidence there is: the client sends those two values to the
                   server straight from the gump.
  art ID           the constructors that store a constant gump graphic: `mov dword [R+X], 4ECh`
                   (BuffIcons gump), cross-checked with `2A6Ch` (status gump) where it is a constant.
  minimized flag   the bring-to-front code: `cmp [R+X], ..` followed by loads of the size from
                   [R+B_CONTSIZEX] or from the minimized size 8 bytes further on.
  element list     the same reply function walks the gump's elements to count and write the ticked
                   switches and the text entries: `mov E, [R+X]` and then E's +$2C (first child), +$30
                   (next), +$3C (kind, compared with 6, 7, 8) and +$60 (live state). X is accepted only
                   when the walks use those offsets, the element layout the reader assumes.
  current page,    the page-visibility function: for every element it compares the element's page
  HTML control     (+$08) with the gump's current page [G+P], and for an HTML element (kind 10, +$3C)
                   it loads the element's HTML control [E+H]. The generic gump's constructor must also
                   store 1 at +P (a new gump starts on page 1).
  flags            the generic gump's constructor stores 1 in three dwords just before the serial:
                   movable, disposable, closable.
  HTML control     the HTML element constructor, found by its default colour $7BDE next to the flag
  fields           value $2002: it stores the control it makes at +H (the same H as above). The
                   control's own constructor tests its flags dword for "no scrollbar" (`test byte
                   [C+F], 4`), clears the text object and the scrollbar next to it, and stores the
                   scrollbar it made before testing the flags for $2001: the other cleared dword is the
                   text object.

`derive` takes any object with parallel `addr` / `mn` / `op` sequences and `func_of(va)` (disasm.Code,
or the small one the tests build) and returns {field: (value, evidence)} for conv-style merging.
"""
import collections
import re

MEM = re.compile(r'(byte|word|dword) ptr \[(e[a-z]{2}) \+ (0x[0-9a-f]+)\]')
B1_STORE = re.compile(r'^byte ptr \[esp(?: \+ 0x[0-9a-f]+)?\], 0xb1$')
LOAD = re.compile(r'^(e[a-z]{2}), dword ptr \[(e[a-z]{2}) \+ (0x[0-9a-f]+)\]$')
ART_CONSTANTS = (0x4EC, 0x2A6C)       # BuffIcons gump, status gump


def _index(code, va):
    if hasattr(code, 'index'):
        return code.index(va)
    try:
        return list(code.addr).index(va)
    except ValueError:
        return -1


def _b1_markers(code):
    n = len(code.addr)
    for k in range(n - 3):
        mn, op = code.mn[k], code.op[k]
        if mn == 'push' and op == '0xb1' and 'call' in (code.mn[k + 1], code.mn[k + 2]):
            yield k
        elif mn == 'mov' and B1_STORE.match(op):
            yield k


def reply_fields(code, max_scan=200):
    """-> (serial, type_id, evidence) or None"""
    r = _reply(code, max_scan)
    if r is None:
        return None
    serial, type_id, f, at = r
    return serial, type_id, 'the $B1 gump reply at %08X (function %08X) reads the serial at +$%X and the type ID at +$%X' % (
        at, f, serial, type_id)


def _reply(code, max_scan=200):
    """-> (serial, type_id, function, marker address) or None"""
    found = collections.Counter()
    where = {}
    for k in _b1_markers(code):
        f = code.func_of(code.addr[k])
        if f is None:
            continue
        kf = _index(code, f)
        if kf < 0 or k - kf > max_scan:
            continue
        reg = None
        serial = None
        for j in range(kf, k):
            mn, op = code.mn[j], code.op[j]
            if reg is None:
                m = re.match(r'^(e[a-z]{2}), ecx$', op)
                if mn == 'mov' and m and m.group(1) not in ('ecx', 'esp'):
                    reg = m.group(1)
                continue
            m = MEM.search(op)
            if m and m.group(1) == 'dword' and m.group(2) == reg:
                serial = int(m.group(3), 16)
                break
        if reg is None or serial is None:
            continue
        type_id = None
        for j in range(k + 1, min(k + 24, len(code.addr))):
            m = LOAD.match(code.op[j]) if code.mn[j] == 'mov' else None
            if m and m.group(2) == reg and int(m.group(3), 16) != serial:
                type_id = int(m.group(3), 16)
                break
        if type_id is None or type_id != serial + 4:
            continue
        found[(serial, type_id)] += 1
        where.setdefault((serial, type_id), (f, code.addr[k]))
    if not found:
        return None
    (serial, type_id), cnt = found.most_common(1)[0]
    if len(found) > 1:
        return None                                   # two different answers: no guess
    f, at = where[(serial, type_id)]
    return serial, type_id, f, at


def art_offset(code):
    """-> (offset, evidence) or None"""
    per = {c: collections.Counter() for c in ART_CONSTANTS}
    for k in range(len(code.addr)):
        if code.mn[k] != 'mov':
            continue
        op = code.op[k]
        for c in ART_CONSTANTS:
            if op.endswith(', 0x%x' % c):
                m = MEM.search(op)
                if m and m.group(1) == 'dword' and op.startswith('dword ptr ['):
                    per[c][int(m.group(3), 16)] += 1
    buff = per[0x4EC]
    if not buff:
        return None
    off, cnt = buff.most_common(1)[0]
    status = per[0x2A6C]
    if status and status.most_common(1)[0][0] != off:
        return None                                   # the two constructors disagree
    how = 'the BuffIcons gump constructor stores its graphic $4EC at +$%X (%d stores)' % (off, cnt)
    if status:
        how += ', the status gump its $2A6C at the same offset'
    return off, how


def minimized_offset(code, contsize):
    """-> (offset, width, evidence) or None. contsize = B_CONTSIZEX."""
    if not contsize:
        return None
    c = collections.Counter()
    n = len(code.addr)
    for k in range(n):
        if code.mn[k] not in ('cmp', 'test'):
            continue
        m = MEM.search(code.op[k])
        if not m or not code.op[k].startswith(m.group(0)):
            continue
        size, reg, x = m.group(1), m.group(2), int(m.group(3), 16)
        if not 0x60 <= x <= 0x200:
            continue
        loads = set()
        for j in range(k + 1, min(k + 12, n)):
            lm = LOAD.match(code.op[j]) if code.mn[j] == 'mov' else None
            if lm and lm.group(2) == reg:
                loads.add(int(lm.group(3), 16))
        if {contsize, contsize + 4, contsize + 8, contsize + 12} <= loads:
            c[(x, size)] += 1
    if not c:
        return None
    ranked = c.most_common()
    if len(ranked) > 1 and ranked[1][1] == ranked[0][1]:
        return None
    (x, size), cnt = ranked[0]
    width = {'byte': 1, 'word': 2, 'dword': 4}[size]
    return x, width, ('the bring-to-front code tests the %s at +$%X and then takes the size from +$%X or +$%X '
                      '(%d places)' % (size, x, contsize, contsize + 8, cnt))


# ---- the element list, the page, the flags and the HTML control (gump generic read) ----------------------

ELEM_CHILD, ELEM_NEXT, ELEM_KIND, ELEM_STATE = 0x2C, 0x30, 0x3C, 0x60
KIND_HTML = re.compile(r'^dword ptr \[(e[a-z]{2}) \+ 0x3c\], 0xa$')
LOAD_PAGE = re.compile(r'^(e[a-z]{2}), dword ptr \[(e[a-z]{2}) \+ 8\]$')   # capstone writes 8, not 0x8
STORE = re.compile(r'^dword ptr \[(e[a-z]{2}) \+ (0x[0-9a-f]+)\], (.+)$')
REG_IMM = re.compile(r'^(e[a-z]{2}), (0x[0-9a-f]+|\d+)$')
WRITES = ('mov', 'movzx', 'movsx', 'lea', 'xor', 'or', 'and', 'add', 'sub', 'pop', 'inc', 'dec', 'imul',
          'shl', 'shr', 'sar', 'cmovne', 'cmove', 'xchg', 'neg', 'not', 'sbb', 'adc')


def _span(code, f):
    """instruction index range [k0, k1) of the function starting at f"""
    if hasattr(code, 'func_range'):
        try:
            return code.func_range(f)
        except (KeyError, AttributeError):
            pass
    k0 = _index(code, f)
    if k0 < 0:
        return 0, 0
    k1 = k0
    while k1 < len(code.addr) and code.func_of(code.addr[k1]) == f:
        k1 += 1
    return k0, k1


def _uses(code, j, reg):
    """offsets X of every [reg + X] operand of instruction j"""
    return {int(m.group(3), 16) for m in MEM.finditer(code.op[j]) if m.group(2) == reg}


def items_offset(code, serial, type_id, f, window=30):
    """-> (offset, evidence) or None. f = the reply function."""
    k0, k1 = _span(code, f)
    c = collections.Counter()
    used = set()
    for k in range(k0, k1):
        m = LOAD.match(code.op[k]) if code.mn[k] == 'mov' else None
        if not m:
            continue
        dst, x = m.group(1), int(m.group(3), 16)
        if x in (serial, type_id) or not 0x40 <= x <= 0x400 or dst == m.group(2):
            continue
        seen = set()
        for j in range(k + 1, min(k + window, k1)):
            seen |= _uses(code, j, dst)
        if {ELEM_CHILD, ELEM_NEXT, ELEM_KIND} <= seen:
            c[x] += 1
            used |= seen
    if len(c) != 1 or ELEM_STATE not in used:
        return None                                   # none, two answers, or not the element layout
    x, cnt = c.most_common(1)[0]
    return x, ('the $B1 gump reply (function %08X) walks the elements from +$%X %d times, through '
               'their +$2C, +$30, +$3C and +$60' % (f, x, cnt))


def _ones(code, k0, k1):
    """{(base register, offset)} of every dword store of 1 in [k0, k1): `mov dword [R+X], 1`, or of a
    register the function set to 1 and did not change since"""
    imm = {}
    out = set()
    for k in range(k0, k1):
        mn, op = code.mn[k], code.op[k]
        if mn == 'call':
            for r in ('eax', 'ecx', 'edx'):
                imm.pop(r, None)
            continue
        if mn == 'mov':
            m = STORE.match(op)
            if m:
                v = m.group(3)
                if v in ('1', '0x1') or imm.get(v) == 1:
                    out.add((m.group(1), int(m.group(2), 16)))
                continue
            m = REG_IMM.match(op)
            if m:
                imm[m.group(1)] = int(m.group(2), 0)
                continue
        if mn in WRITES and op[:3] in imm and (len(op) == 3 or op[3] == ','):
            imm.pop(op[:3], None)
    return out


def _stores(code, k0, k1):
    """{(base register, offset)} of every dword store in [k0, k1)"""
    out = set()
    for k in range(k0, k1):
        if code.mn[k] == 'mov':
            m = STORE.match(code.op[k])
            if m:
                out.add((m.group(1), int(m.group(2), 16)))
    return out


def generic_ctor_ones(code, serial, type_id):
    """-> {function: set of offsets that get 1} for the functions that store the serial and the type ID
    into the same register and 1 into three dwords just before the serial (the generic constructor)"""
    out = {}
    seen = set()
    for k in range(len(code.addr)):
        if code.mn[k] != 'mov':
            continue
        m = STORE.match(code.op[k])
        if not m or int(m.group(2), 16) != serial:
            continue
        f = code.func_of(code.addr[k])
        if f is None or f in seen:
            continue
        seen.add(f)
        k0, k1 = _span(code, f)
        if (m.group(1), type_id) not in _stores(code, k0, k1):
            continue
        ones = {x for r, x in _ones(code, k0, k1) if r == m.group(1)}
        if {serial - 0xC, serial - 8, serial - 4} <= ones:
            out[f] = ones
    return out


def page_and_html(code, window=12):
    """-> (page, html, evidence) or None: the page-visibility function"""
    found = collections.Counter()
    where = {}
    done = set()
    for k in range(len(code.addr)):
        if code.mn[k] != 'cmp':
            continue
        m = KIND_HTML.match(code.op[k])
        if not m:
            continue
        f = code.func_of(code.addr[k])
        if f is None or f in done:
            continue
        done.add(f)
        k0, k1 = _span(code, f)
        pages, htmls = set(), set()
        for j in range(k0, k1):
            if code.mn[j] == 'cmp':
                hm = KIND_HTML.match(code.op[j])
                if hm:
                    e = hm.group(1)
                    for i in range(j + 1, min(j + window, k1)):
                        lm = LOAD.match(code.op[i]) if code.mn[i] == 'mov' else None
                        if lm and lm.group(2) == e and int(lm.group(3), 16) >= 0x40:
                            c = lm.group(1)
                            if any(code.mn[q] == 'test' and code.op[q] == '%s, %s' % (c, c)
                                   for q in range(i + 1, min(i + 3, k1))):
                                htmls.add(int(lm.group(3), 16))
                            break
            lm = LOAD_PAGE.match(code.op[j]) if code.mn[j] == 'mov' else None
            if lm:
                a, e = lm.group(1), lm.group(2)
                for i in range(j + 1, min(j + 4, k1)):
                    if code.mn[i] != 'cmp':
                        continue
                    cm = re.match(r'^%s, dword ptr \[(e[a-z]{2}) \+ (0x[0-9a-f]+)\]$' % a, code.op[i])
                    if cm and cm.group(1) != e and 0x40 <= int(cm.group(2), 16) <= 0x400:
                        pages.add(int(cm.group(2), 16))
        if len(pages) == 1 and len(htmls) == 1:
            key = (pages.pop(), htmls.pop())
            found[key] += 1
            where.setdefault(key, f)
    if len(found) != 1:
        return None
    (page, html), cnt = found.most_common(1)[0]
    return page, html, ('the page-visibility function %08X compares each element\'s page (+$8) with the '
                        'gump\'s +$%X and loads an HTML element\'s control from +$%X' % (where[(page, html)], page, html))


def _call_target(op):
    try:
        return int(op, 16)
    except ValueError:
        return None


def html_fields(code, window=60):
    """-> (html, flags, text, evidence) or None: the HTML element constructor and its control's"""
    found = collections.Counter()
    where = {}
    for k in range(len(code.addr)):
        if code.mn[k] != 'mov' or not code.op[k].endswith(', 0x7bde'):
            continue
        if not any(code.op[j].endswith(', 0x2002') for j in range(k + 1, min(k + 12, len(code.addr)))):
            continue
        f = code.func_of(code.addr[k])
        if f is None:
            continue
        k0, k1 = _span(code, f)
        zeroed = {(m.group(1), int(m.group(2), 16)) for j in range(k0, k)
                  for m in [STORE.match(code.op[j]) if code.mn[j] == 'mov' else None]
                  if m and m.group(3) in ('0', '0x0')}
        html = ctor = None
        last_call = None
        for j in range(k + 1, min(k + window, k1)):
            if code.mn[j] == 'call':
                last_call = _call_target(code.op[j])
                continue
            m = STORE.match(code.op[j]) if code.mn[j] == 'mov' else None
            if m and m.group(3) == 'eax' and (m.group(1), int(m.group(2), 16)) in zeroed:
                html, ctor = int(m.group(2), 16), last_call
                break
        if html is None or ctor is None:
            continue
        r = _control_fields(code, ctor)
        if r is None:
            continue
        key = (html, r[0], r[1])
        found[key] += 1
        where.setdefault(key, (f, ctor))
    if len(found) != 1:
        return None
    (html, flags, text), cnt = found.most_common(1)[0]
    f, ctor = where[(html, flags, text)]
    return html, flags, text, ('the HTML element constructor %08X (default colour $7BDE) stores its control at '
                               '+$%X; the control\'s constructor %08X keeps its flags at +$%X and its text '
                               'object at +$%X' % (f, html, ctor, flags, text))


def _control_fields(code, ctor, around=4):
    """-> (flags, text) or None: the HTML control's constructor"""
    k0, k1 = _span(code, ctor)
    if k1 <= k0:
        return None
    found = set()
    for k in range(k0, k1):
        if code.mn[k] != 'test':
            continue
        m = re.match(r'^byte ptr \[(e[a-z]{2}) \+ (0x[0-9a-f]+)\], 4$', code.op[k])
        if not m:
            continue
        c, flags = m.group(1), int(m.group(2), 16)
        cleared = set()                               # stores of 0 (or of a register holding it)
        for j in range(max(k0, k - around), min(k1, k + around + 1)):
            sm = STORE.match(code.op[j]) if code.mn[j] == 'mov' else None
            if sm and sm.group(1) == c and sm.group(3) != 'eax' and int(sm.group(2), 16) != flags:
                cleared.add(int(sm.group(2), 16))
        if len(cleared) != 2:
            continue
        scroll = None
        for j in range(k + 1, k1):
            sm = STORE.match(code.op[j]) if code.mn[j] == 'mov' else None
            if sm and sm.group(1) == c and sm.group(3) == 'eax' and int(sm.group(2), 16) in cleared:
                if any(code.mn[q] == 'test' and code.op[q] == 'dword ptr [%s + 0x%x], 0x2001' % (c, flags)
                       for q in range(j + 1, min(j + 3, k1))):
                    scroll = int(sm.group(2), 16)
                break
        if scroll is None:
            continue
        text = [x for x in cleared if x != scroll]
        if len(text) == 1:
            found.add((flags, text[0]))
    if len(found) != 1:
        return None
    return found.pop()


def derive(code, values):
    """values: the base state (needs B_CONTSIZEX). -> {field: (value, evidence)}"""
    out = {}
    r = reply_fields(code)
    if r:
        out['B_GUMPSERIAL'] = (r[0], r[2])
        out['B_GUMPTYPE'] = (r[1], r[2])
        out.update(content_fields(code))
    a = art_offset(code)
    if a:
        out['B_GUMPART'] = a
    m = minimized_offset(code, values.get('B_CONTSIZEX', 0))
    if m:
        out['B_GUMPMIN'] = (m[0], m[2] + ('' if m[1] == 4 else ' -- NOTE: not a dword, ScanGumps reads 4 bytes'))
    return out


def content_fields(code):
    """the rows `gump generic read` needs -> {field: (value, evidence)}; a field whose code shape is not found
    or does not agree with the others is left out (it stays 0 in the table: the feature is off)"""
    out = {}
    r = _reply(code)
    if r is None:
        return out
    serial, type_id, f, at = r
    it = items_offset(code, serial, type_id, f)
    if it:
        out['B_GUMPITEMS'] = it
    ctors = generic_ctor_ones(code, serial, type_id)
    if len(ctors) == 1:
        cf, ones = next(iter(ctors.items()))
        out['B_GUMPFLAGS'] = (serial - 0xC, 'the generic gump constructor %08X stores 1 at +$%X, +$%X and +$%X, '
                              'just before the serial (movable, disposable, closable)' % (cf, serial - 0xC, serial - 8, serial - 4))
        ph = page_and_html(code)
        if ph and ph[0] in ones:
            out['B_GUMPPAGE'] = (ph[0], ph[2] + '; the generic constructor starts it at 1')
            hf = html_fields(code)
            if hf and hf[0] == ph[1]:
                out['B_GUMPHTML'] = (hf[0], hf[3])
                out['B_GUMPHTMLFLAGS'] = (hf[1], hf[3])
                out['B_GUMPHTMLTEXT'] = (hf[2], hf[3])
    return out
