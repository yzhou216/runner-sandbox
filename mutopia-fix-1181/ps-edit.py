# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: python3 -I ps-edit.py DIR OP...
#
# Applies edits to the four score files of PS-chopin-25-02 in DIR, in the
# old (2.8.1) or the new (2.26) syntax.  Each OP fails unless it matches
# exactly the expected number of times.
#
#   y:KEY=BAR,BAR  remove the \overrideProperty of line-break-system-details
#                  that places the system of each BAR (the \overrideProperty
#                  line, kept as \break if it begins with \break, and the
#                  alist line); KEY is a4w, lw, a4i, or li
#   t:BAR          remove the call of Text before the text of BAR in keile
#   d:BAR          remove the call of Dynamik before the dynamic of BAR in keile
#   s              remove every DynamicTextSpanner extra-offset override in keile
#   sx:KEY=DX/DY;. remove the DynamicTextSpanner extra-offset overrides of keile
#                  with these offsets from one file
#   OP@KEY,KEY     apply t, d, or s to these files only
#   k              remove every call of Keil in keile
#   dpp            remove the call of Dynamik before the pp of the last bars
#   paren          remove the call of Text before the parenthesis of bar 1 (i files)
import re, sys

names = {"a4w": "a4-chopin-25-02-wfp.ly", "lw": "letter-chopin-25-02-wfp.ly",
         "a4i": "a4-PS-chopin-25-02-i.ly", "li": "letter-PS-chopin-25-02-i.ly"}
d = sys.argv[1]
texts = {n: open(f"{d}/{n}", encoding="utf-8").read() for n in names.values()}

def keile_span(text):
    start = text.index("\nkeile = \\relative")
    end = text.index("\n}\n", start)
    return start, end

def in_keile(name, fn):
    text = texts[name]
    s, e = keile_span(text)
    texts[name] = text[:s] + fn(text[s:e]) + text[e:]

def sub(pattern, repl, text, expected, what):
    new, n = re.subn(pattern, repl, text, flags=re.M)
    if n != expected:
        sys.exit(f"{what}: matched {n} times, expected {expected}")
    return new

# Following line that holds the text or dynamic of each bar, after any
# Keil calls
follow = {
    18: r"[ \t]*s\^\\cresc s s ",
    19: r"[ \t]*s s s +s s\^\\dim s ",
    36: r"[ \t]*s2\^\\markup \{\n",
    40: r"[ \t]*s\^\\markup \{ \\italic do \}",
    51: r"[ \t]*s\^\\markup \{ \\italic \{ sempre ",
    62: r"[ \t]*s\^\\markup \{ \\italic poco \\hspace #1 \\dynamic rfz \}",
}

def bar_line(bar):
    return r"(?:[ \t]*#\(Keil [^)]*\)\n)*[ \t]*s\^\\[pf] [^\n]*% Takt +" + str(bar) + r"\n"

for op in sys.argv[2:]:
    # OP@KEY,KEY applies a t, d, or s edit to those files only
    op, _, keys = op.partition("@")
    targets = [names[k] for k in keys.split(",")] if keys else list(names.values())
    if op.startswith("y:"):
        key, bars = op[2:].split("=")
        name = names[key]
        for bar in bars.split(","):
            # The first line after the alist line that names a bar is that of BAR
            pat = (r"^([ \t]*(?:\\break)?)\\overrideProperty[^\n]*line-break-system-details[ \t]*\n"
                   r"[ \t]*#'\((?:\(fixed-alignment-extra-space \. [-.0-9]+\) )?\(Y-offset \. [.0-9]+\)\)[^\n]*\n"
                   r"(?=(?:(?![^\n]*% Takt)[^\n]*\n){0,10}[^\n]*% Takt +" + bar + r"\n)")
            def repl(m):
                return m.group(1) + "\n" if m.group(1).strip() else ""
            def fn(k, pat=pat, repl=repl, what=f"{name} y {bar}"):
                return sub(pat, repl, k, 1, what)
            in_keile(name, fn)
    elif op.startswith("t:"):
        bar = int(op[2:])
        for name in targets:
            pat = r"^[ \t]*#\(Text [-.0-9]+ [-.0-9]+ #[tf]\)\n(?=" + follow[bar] + ")"
            in_keile(name, lambda k, pat=pat: sub(pat, "", k, 1, f"{name} t {bar}"))
    elif op.startswith("d:"):
        bar = int(op[2:])
        for name in targets:
            pat = r"^[ \t]*#\(Dynamik [-.0-9]+ [-.0-9]+ #[tf]\)\n(?=" + bar_line(bar) + ")"
            in_keile(name, lambda k, pat=pat: sub(pat, "", k, 1, f"{name} d {bar}"))
    elif op == "s":
        for name in targets:
            pat = r"^[ \t]*\\override DynamicTextSpanner(?:\.extra-offset| #'extra-offset) = [^\n]*\n"
            in_keile(name, lambda k, pat=pat: sub(pat, "", k, k.count("DynamicTextSpanner.extra-offset") + k.count("DynamicTextSpanner #'extra-offset"), f"{name} s"))
    elif op.startswith("sx:"):
        # sx:KEY=DX/DY;DX/DY removes the overrides with those offsets
        key, values = op[3:].split("=")
        name = names[key]
        for v in values.split(";"):
            dx, dy = v.split("/")
            pat = (r"^[ \t]*\\override DynamicTextSpanner(?:\.extra-offset| #'extra-offset) = #'\("
                   + re.escape(dx) + r" \. " + re.escape(dy) + r"\)\n")
            in_keile(name, lambda k, pat=pat: sub(pat, "", k, 1, f"{name} sx {v}"))
    elif op == "dpp":
        for name in names.values():
            pat = r"^[ \t]*#\(Dynamik [-.0-9]+ [-.0-9]+ #t\)[ \t%]*% no-midi\n(?=(?:[^\n]*\n){0,3}?[^\n]*-\\pp\b)"
            texts[name] = sub(pat, "", texts[name], 1, f"{name} dpp")
    elif op == "paren":
        for name in ("a4-PS-chopin-25-02-i.ly", "letter-PS-chopin-25-02-i.ly"):
            pat = r"^[ \t]*#\(Text -\.4 1\.8 #t\)\n(?=[ \t]*#\(Dynamik 0 -2\.5 #t\)\n)"
            texts[name] = sub(pat, "", texts[name], 1, f"{name} paren")
    elif op == "k":
        for name in names.values():
            def fn(k, name=name):
                n = k.count("#(Keil ")
                k = re.sub(r"^[ \t]*#\(Keil [-.0-9]+ [-.0-9]+ #[tf]\)\n", "", k, flags=re.M)
                k = re.sub(r"#\(Keil [-.0-9]+ [-.0-9]+ #[tf]\) ", "", k)
                if "#(Keil " in k or n == 0:
                    sys.exit(f"{name} k: left Keil calls")
                return k
            in_keile(name, fn)
    else:
        sys.exit(f"bad op {op}")
    print("applied", op)

for n, t in texts.items():
    open(f"{d}/{n}", "w", encoding="utf-8").write(t)
