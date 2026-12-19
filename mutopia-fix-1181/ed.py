# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: python3 -I ed.py DIR OP...
#
# Edits the four score files of PS-chopin-25-02 in DIR.  Each OP fails
# unless it matches exactly the expected number of times.
#
#   k     remove every call of Keil and the block that defines Keil (old
#         syntax: before the update)
#   num   write the instrument name 14 \hspace #-1 . as 14.
#   pp    add a commented \once\override DynamicText.self-alignment-X =
#         #LEFT before the note of the pp of bar 68 (new syntax)
#   mt    remove the call of Text before the markup "p molto legato" of the
#         first note of bar 1 (i files)
#   mv    attach the markup "p molto legato" to the upbeat instead of the
#         first note of bar 1 and remove its call of Text (i files, new
#         syntax)
#   mtw   remove the call of Text before the markup "p molto legato" of the
#         first note of bar 1 (wfp files)
#   pc    remove the call of Text before the markup "poco a poco cresc." of
#         bar 36 (letter files)
#   y63   put back the Y-offset entry of bar 63 that 681c59ba8 removes
#         (wfp files)
#   fae63 remove fixed-alignment-extra-space from the entry of bar 63
#         (wfp files)
#   d4    put back the calls of Dynamik before bars 16, 43, 45, and 64
#         (wfp files, old syntax); d3 leaves out bar 45
#   t1819 put back the calls of Text before s^\cresc of bar 18 and s^\dim
#         of bar 19 (old syntax)
#   ph    remove the three \hspace #8 from "poco a poco cresc." of bar 36
#         (a4-PS-chopin-25-02-i.ly)
#   ksx   put back the override of DynamicTextSpanner extra-offset of bar 48
#         in a4-chopin-25-02-wfp.ly and of bar 47 in the i files (old
#         syntax)
#   ksy   put back the override of bar 48 in a4-PS-chopin-25-02-i.ly
#   fo    remove the calls of Finger that move the left fingerings of bar
#         68 one staff space left (i files, old syntax)
#   ar    attach \arpeggio to the chord f' as of bar 68 that the bass part
#         moves to the upper staff (i files, old syntax)
#   po    add a commented \once\override TextScript.outside-staff-priority
#         = #200 before the upbeat (i files, new syntax)
import re, sys

names = {"a4w": "a4-chopin-25-02-wfp.ly", "lw": "letter-chopin-25-02-wfp.ly",
         "a4i": "a4-PS-chopin-25-02-i.ly", "li": "letter-PS-chopin-25-02-i.ly"}
ifiles = [names["a4i"], names["li"]]
d = sys.argv[1]
texts = {n: open(f"{d}/{n}", encoding="utf-8").read() for n in names.values()}

def sub(pattern, repl, text, expected, what):
    new, n = re.subn(pattern, repl, text, flags=re.M)
    if n != expected:
        sys.exit(f"{what}: matched {n} times, expected {expected}")
    return new

keil_count = {names["a4w"]: 28, names["lw"]: 29, names["a4i"]: 28, names["li"]: 29}

for op in sys.argv[2:]:
    if op == "k":
        for name, t in texts.items():
            n = t.count("#(Keil ")
            if n != keil_count[name] + 0:
                sys.exit(f"{name} k: {n} calls")
            own = len(re.findall(r"^[ \t]*#\(Keil [-.0-9]+ [-.0-9]+ #[tf]\)\n", t, flags=re.M))
            t = re.sub(r"^[ \t]*#\(Keil [-.0-9]+ [-.0-9]+ #[tf]\)\n", "", t, flags=re.M)
            t = sub(r"#\(Keil [-.0-9]+ [-.0-9]+ #[tf]\) ", "", t, n - own, f"{name} k inline")
            # Definition block: header, the helper definitions, Keil, footer, and the % after it
            t = sub(r"^%+\n%+  Keil verschieben  %+\n%+\n(?:[^%\n].*\n)*?"
                    r"#\(define\* \(Keil dx dy #:optional once\)\n.*\n%+\n%\n",
                    "", t, 1, f"{name} k def")
            if "Keil" in t:
                sys.exit(f"{name} k: Keil left")
            texts[name] = t
    elif op == "num":
        for name, t in texts.items():
            texts[name] = sub(r"(\\markup \{ \\number \{ 14) \\hspace #-1 (\. \} \})", r"\1\2", t, 1, f"{name} num")
    elif op == "pp":
        for name, t in texts.items():
            pat = r"^([ \t]*)(#\(Dynamik [-.0-9]+ [-.0-9]+ #t\)[ \t%]*% no-midi\n)(?=[ \t]*c2[ %N-]*(?:\\pp)?)"
            repl = (r"\1\2\1% Without this override, the pp touches the arpeggio.\n"
                    r"\1\\once\\override DynamicText.self-alignment-X = #LEFT % no-midi\n")
            texts[name] = sub(pat, repl, t, 1, f"{name} pp")
    elif op in ("mt", "mv"):
        for name in ifiles:
            t = texts[name]
            markup = "-\\markup { \\dynamic p \\italic { molto \\hspace #'-.04 legato } }"
            pat = (r"^[ \t]*#\(Text -9\.5 -\.4 #t\)\n([ \t]*c8%N\n[ \t]*-2%F\n[ \t]*_1%F\n)"
                   + (r"[ \t]*" + re.escape(markup) + r"\n" if op == "mv" else ""))
            t = sub(pat, r"\1", t, 1, f"{name} {op}")
            if op == "mv":
                pat = (r"^([ \t]*)(_\\markup \{ \\fontsize #'-2 \\musicglyph \"accidentals\.leftparen\" \}\n)"
                       r"(?=[ \t]*\\p\n[ \t]*\(\n[ \t]*% _+ % Auftakt)")
                t = sub(pat, lambda m: m.group(1) + m.group(2) + m.group(1) + markup + "\n", t, 1, f"{name} mv add")
            texts[name] = t
    elif op == "mtw":
        for name in (names["a4w"], names["lw"]):
            pat = r"^[ \t]*#\(Text -9\.5 -\.[56] #t\)\n(?=[ \t]*c8\n[ \t]*-\\markup \{ \\dynamic p )"
            texts[name] = sub(pat, "", texts[name], 1, f"{name} mtw")
    elif op == "y63":
        for name, y in ((names["a4w"], "86.6"), (names["lw"], "83.9")):
            pat = (r"^([ \t]*)(%#'\(\(fixed-alignment-extra-space \. -7\)\) +% ohne Zeilen-Korrektur\n"
                   r"(?:[ \t]*#\(Keil [^\n]*\n)?[ \t]*s s s +s\^\\> s s +s s s +s s \\! s +% Takt 63\n)")
            repl = lambda m, y=y: (
                m.group(1) + '\\overrideProperty #"Score.NonMusicalPaperColumn" #\'line-break-system-details\n'
                + m.group(1) + "#'((fixed-alignment-extra-space . -7) (Y-offset . " + y + ")) % mit Zeilen-Korrektur\n"
                + m.group(1) + m.group(2))
            texts[name] = sub(pat, repl, texts[name], 1, f"{name} y63")
    elif op == "fae63":
        for name in (names["a4w"], names["lw"]):
            texts[name] = sub(r"#'\(\(fixed-alignment-extra-space \. -7\) \(Y-offset \. (86\.6|83\.9)\)\) % mit",
                              r"#'((Y-offset . \1)) % mit", texts[name], 1, f"{name} fae63")
    elif op == "pc":
        for name in (names["lw"], names["li"]):
            pat = r"^[ \t]*#\(Text 0 2\.[68] #t\)\n(?=[ \t]*s2\^\\markup \{\n[ \t]*\\italic \{\n[ \t]*poco )"
            texts[name] = sub(pat, "", texts[name], 1, f"{name} pc")
    elif op in ("d4", "d3"):
        # Calls of Dynamik before bars 16, 43, 45, and 64 (wfp files)
        lines = {16: r"s\^\\p s s +s s s +s s s +s s s +% Takt 16\n",
                 43: r"s\^\\f s s +s\^\\< s s +s \\! s s +s s s +% Takt 43\n",
                 45: r"s\^\\p s s +s\^\\< s s +s s \\! s +s s s +% Takt 45\n",
                 64: r"s\^\\p s s +s s s +s s s +s s s +% Takt 64\n"}
        calls = {names["a4w"]: {16: ".5 2.9 #f", 43: ".5 3.3 #t", 45: "0 4 #t", 64: "0 3 #t"},
                 names["lw"]: {16: ".5 2.9 #f", 43: ".5 2.7 #t", 45: "0 3 #t", 64: "0 3 #t"}}
        for name, c in calls.items():
            if op == "d3":
                c = {k: a for k, a in c.items() if k != 45}
            for bar, args in c.items():
                texts[name] = sub(r"^([ \t]*)(%s)" % lines[bar], r"\1#(Dynamik %s)\n\1\2" % args,
                                  texts[name], 1, f"{name} d4 {bar}")
    elif op == "t1819":
        for name, t in texts.items():
            t = sub(r"^([ \t]*)(s\^\\cresc s s +s s s +s s s +s s s +% Takt 18\n)",
                    r"\1#(Text 0 2.8 #f)\n\1\2", t, 1, f"{name} t18")
            texts[name] = sub(r"^([ \t]*)(s s s +s s\^\\dim s +s s s +s s s +% Takt 19\n)",
                              r"\1#(Text 0 2 #f)\n\1\2", t, 1, f"{name} t19")
    elif op == "ph":
        n = names["a4i"]
        texts[n] = sub(r"^([ \t]*)poco \\hspace #8 a\n([ \t]*)\\hspace #8 poco \\hspace #8 cresc\.\n",
                       r"\1poco a\n\2poco cresc.\n", texts[n], 1, f"{n} ph")
    elif op in ("ksx", "ksy"):
        p48 = r"^(.*s\^\\< s s +% Takt 47\n)([ \t]*)(s s s +s s s +s s s +s s s +% Takt 48\n)"
        o48 = r"\1\2\\override DynamicTextSpanner #'extra-offset = #'(0 . -3.3)\n\2\3"
        if op == "ksx":
            texts[names["a4w"]] = sub(p48, o48, texts[names["a4w"]], 1, "a4w ksx")
            for n, v, dp in ((names["a4i"], "3.8", "11"), (names["li"], "4.3", "10")):
                pat = (r"^([ \t]*)(\\setTextCresc\n)"
                       r"(?=[ \t]*\\override DynamicTextSpanner #'dash-period = #'%s\n)" % dp)
                repl = r"\1\2\1\\override DynamicTextSpanner #'extra-offset = #'(0 . %s)\n" % v
                texts[n] = sub(pat, repl, texts[n], 1, f"{n} ksx")
        else:
            texts[names["a4i"]] = sub(p48, o48, texts[names["a4i"]], 1, "a4i ksy")
    elif op == "po":
        for name in ifiles:
            pat = r"^([ \t]*)(c'4%N\n[ \t]*-3%F\n[ \t]*_2%F\n[ \t]*_\\markup \{ \\fontsize #'-2 \\musicglyph \"accidentals\.leftparen\" \}\n)"
            repl = lambda m: (m.group(1) + "% Without this override, the hidden p pushes the parenthesis onto\n"
                              + m.group(1) + '% "molto".\n'
                              + m.group(1) + "\\once\\override TextScript.outside-staff-priority = #200\n"
                              + m.group(1) + m.group(2))
            texts[name] = sub(pat, repl, texts[name], 1, f"{name} po")
    elif op == "fo":
        for name in ifiles:
            t = sub(r"^[ \t]*#\(Finger -1 0 #t\)\n", "", texts[name], 1, f"{name} fo bass")
            texts[name] = sub(r"^[ \t]*#\(Finger -1 \.2 #t\)\n", "", t, 1, f"{name} fo treble")
    elif op == "ar":
        for name in ifiles:
            pat = (r"^([ \t]*)(\\oben \\tieDown\n[ \t]*\\set fingeringOrientations = #'\(left\)\n"
                   r"(?:[ \t]*#\(Finger -1 \.2 #t\)\n)?"
                   r"[ \t]*<f'%N\n[ \t]*-1%F\n[ \t]*as%N\n[ \t]*-2%F\n[ \t]*>\n)")
            texts[name] = sub(pat, r"\1\2\1\\arpeggio\n", texts[name], 1, f"{name} ar")
    elif op in ("rb", "rlb", "top", "bt", "brk", "si", "brk36", "tm", "bm"):
        # Removals from the wfp files (old syntax)
        pats = {
            "rb": (r"^[ \t]*ragged-bottom=##f[^\n]*\n", 1),
            "rlb": (r"^[ \t]*ragged-last-bottom=##f[^\n]*\n", 1),
            "top": (r"^[ \t]*page-top-space = [^\n]*\n", 1),
            "bt": (r"^[ \t]*before-title-space = [^\n]*\n", 1),
            "brk": (r"^[ \t]*\\break[ \t]*\n", 3),
            "brk36": (r"^[ \t]*\\break[ \t]*\n(?=[ \t]*(?:%[^\n]*\n[ \t]*)*(?:#\(Text [-.0-9 #tf]+\)\n[ \t]*)?s2\^\\markup \{\n)", 1),
            "tm": (r"^[ \t]*top-margin = [^\n]*\n", 1),
            "bm": (r"^[ \t]*bottom-margin = [^\n]*\n", 1),
            "si": (r"^[ \t]*\\layout\{\n[ \t]*\\context \{ \\Score \\override SpacingSpanner #'spacing-increment = #1\.4 \}\n[ \t]*\}\n", 1),
        }
        pat, n = pats[op]
        for name in (names["a4w"], names["lw"]):
            texts[name] = sub(pat, "", texts[name], n, f"{name} {op}")
    else:
        sys.exit(f"bad op {op}")
    print("applied", op)

for n, t in texts.items():
    open(f"{d}/{n}", "w", encoding="utf-8").write(t)
