# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Applies a named variant to a checkout of MutopiaProject at the head of
#1191.  Usage: variant.py NAME REPO.  Every edit must match exactly once
(or, for line deletions, at least once), or the script fails."""

import glob
import os
import re
import subprocess
import sys

L = "ftp/LullyJB/"
P05 = L + "LWV05/lwv05/lwv05-lys/"
P08 = L + "LWV08/lwv08/lwv08-lys/"
P22 = L + "LWV22/LWV22LesPlaisirsDeLIleEnchantee/LWV22LesPlaisirsDeLIleEnchantee-lys/"
P56 = L + "LWV56/lwv56/lwv56-lys/"
PIECE = {"05": P05, "08": P08, "22": P22, "56": P56}

repo = sys.argv[2]


def rd(p):
    with open(os.path.join(repo, p), encoding="utf-8") as f:
        return f.read()


def wr(p, s):
    with open(os.path.join(repo, p), "w", encoding="utf-8") as f:
        f.write(s)


def rep(p, old, new):
    s = rd(p)
    n = s.count(old)
    if n != 1:
        sys.exit(f"{p}: {n} matches for {old!r}")
    wr(p, s.replace(old, new))
    print(f"edited {p}")


def dellines(p, regex, minimum=1):
    s = rd(p)
    lines = s.splitlines(keepends=True)
    keep = [ln for ln in lines if not re.search(regex, ln)]
    n = len(lines) - len(keep)
    if n < minimum:
        sys.exit(f"{p}: {n} lines match {regex!r}")
    wr(p, "".join(keep))
    print(f"{p}: deleted {n} lines matching {regex!r}")


def subs_all(root, regex, new=""):
    total = 0
    for f in sorted(glob.glob(os.path.join(repo, root, "**", "*.i*ly"), recursive=True)
                    + glob.glob(os.path.join(repo, root, "**", "*.ly"), recursive=True)):
        rel = os.path.relpath(f, repo)
        s = rd(rel)
        s2, n = re.subn(regex, new, s)
        if n:
            wr(rel, s2)
            total += n
            print(f"{rel}: {n} substitutions")
    if total == 0:
        sys.exit(f"no match for {regex!r} under {root}")


def delmidi(p):
    s = rd(p)
    s2, n = re.subn(r"%% Custom staff groups in MIDI output\n\\midi \{\n(?:(?:  .*)?\n)*?\}\n\n?",
                    "", s)
    if n != 1:
        sys.exit(f"{p}: {n} midi blocks")
    wr(p, s2)
    print(f"{p}: removed the \\midi block")


def revert(sha):
    diff = subprocess.run(["git", "-C", repo, "show", "--format=", sha],
                          check=True, capture_output=True).stdout
    subprocess.run(["git", "-C", repo, "apply", "--reverse", "-"], input=diff,
                   check=True)
    print(f"reverted {sha}")


def pts(n):
    if n in ("05", "08"):
        rep(PIECE[n] + "common/common.ily",
            '  \\include "common/titling.ily"\n\n  left-margin = 15\\mm',
            '  \\include "common/titling.ily"\n\n  page-top-space = #(* 5 mm)\n'
            '  left-margin = 15\\mm')
    elif n == "22":
        rep(P22 + "common/layout.ily",
            "  #(define page-breaking ly:minimal-breaking)\n\n  %% Margins, line width\n"
            "  left-margin",
            "  #(define page-breaking ly:minimal-breaking)\n"
            "  page-limit-inter-system-space = ##t\n"
            "  page-limit-inter-system-space-factor = 1.4\n\n"
            "  %% Margins, line width\n  page-top-space = #(* 5 mm)\n  left-margin")
    else:
        rep(P56 + "common/layout.ily",
            "\\paper {\n  %% Margins, line width\n  left-margin",
            "\\paper {\n  page-limit-inter-system-space = ##t\n"
            "  page-limit-inter-system-space-factor = 1.4\n\n"
            "  %% Margins, line width\n  page-top-space = #(* 5 mm)\n  left-margin")


def mve(n):
    rep(PIECE[n] + "common/common.ily",
        '    \\consists "Mark_engraver"\n  }\n}\n',
        '    \\consists "Mark_engraver"\n  }\n  \\context {\n    \\Lyrics\n'
        "    minimumVerticalExtent = #'(-0 . 0)\n  }\n}\n")


def staffstart(n):
    p = PIECE[n] + "common/clef-key.ily"
    rep(p, "         \\once \\override Staff.InstrumentName.self-alignment-X = #RIGHT\n",
        "         \\once \\override Staff.InstrumentName.self-alignment-X = #RIGHT\n"
        "         \\once \\override Staff.InstrumentName.self-alignment-Y = #UP\n"
        "         \\once \\override Staff.InstrumentName.Y-offset = #4\n")
    rep(p, "            (system-start-text::print grob))",
        "            ;; hack. Why are Staff.InstrumentName overrides permanent,\n"
        "            ;; even with \\once, and non re-overridable?\n"
        "            (let ((short-text (ly:grob-property grob 'text)))\n"
        "              (if (markup? short-text)\n"
        "                  (set! (ly:grob-property grob 'text)\n"
        "                        (markup #:null #:raise -4.5 #:concat (short-text #:hspace 0.5)))))\n"
        "            (system-start-text::print grob))")


def ms_layout(n):
    rep(PIECE[n] + "common/layout.ily",
        "    \\override InstrumentName.space-alist = #'((left-edge extra-space . 2.0))\n",
        "    \\override InstrumentName.space-alist = #'((left-edge extra-space . 2.0))\n"
        "    \\override VerticalAlignment.max-stretch = #ly:align-interface::calc-max-stretch\n")


def ms_part():
    rep(P56 + "Lully/Opera/LWV56Psyche/part.ly",
        '\\include "common/common18.ily"\n\\include "Lully/Opera/LWV56Psyche/personnages.ily"',
        '\\include "common/common18.ily"\n\\layout {\n  \\context {\n    \\Score\n'
        "    \\override VerticalAlignment.max-stretch = ##f\n  }\n}\n\n"
        '\\include "Lully/Opera/LWV56Psyche/personnages.ily"')


def argvs():
    p = P08 + "lwv08.ly"
    rep(p, "  \\null\n  \\fill-line { \\null \\fontsize #4 ARGUMENT. \\null }\n  \\justify {",
        "  \\null\n  \\vspace #10\n  \\fill-line { \\null \\fontsize #4 ARGUMENT. \\null }\n"
        "  \\vspace #2\n  \\justify {")
    rep(p, "  }\n  \\fill-line { \\null \\fontsize #3 \\italic Acteurs. \\null }",
        "  }\n  \\vspace #3\n  \\fill-line { \\null \\fontsize #3 \\italic Acteurs. \\null }")
    rep(p, '  \\fill-line { \\null \\caps "La Raison." \\null \\caps "Le Dépis." \\null }\n}',
        '  \\fill-line { \\null \\caps "La Raison." \\null \\caps "Le Dépis." \\null }\n'
        "  \\vspace #36\n}")


DIALOGUE = [P22 + "Lully/Fete/LWV22LesPlaisirsDeLIleEnchantee/BAEdialogue/lyciscas.ily",
            P22 + "Lully/Fete/LWV22LesPlaisirsDeLIleEnchantee/BEAdialogue/moron.ily"]


def variant(name):
    m = re.match(r"(v|head)(05|08|22|56)?-?(.*)", name)
    n = m.group(2)
    rest = m.group(3)
    if name.startswith("head"):
        return
    if rest == "pts":
        pts(n)
    elif rest == "mve":
        mve(n)
    elif rest == "nomidi":
        delmidi(PIECE[n] + ("common/common.ily" if n in ("05", "08") else "common/layout.ily"))
    elif rest == "noquinte":
        os.remove(os.path.join(repo, P08 + "LWV08/ACritournelle/quinte.ily"))
        print("deleted quinte.ily")
    elif rest == "argvs":
        argvs()
    elif rest == "staffstart":
        staffstart(n)
    elif rest == "ms":
        ms_layout(n)
        if n == "56":
            ms_part()
    elif rest == "msp":
        ms_part()
    elif rest == "minimal":
        rep(P56 + "common/layout.ily", "\\paper {\n  %% Margins, line width",
            "\\paper {\n  %% Page breaking\n  #(define page-breaking ly:minimal-breaking)\n\n"
            "  %% Margins, line width")
    elif rest in ("regexC", "oldmarkup"):
        revert({"22": "c4663b6d7", "56": "158c300ce"}[n])
    elif rest == "ts":
        for p in DIALOGUE:
            dellines(p, r"^\s*(\\once\s+)?\\override Voice\.TextScript\.")
    elif rest == "tsh":
        for p in DIALOGUE:
            dellines(p, r"^\s*(\\once\s+)?\\override Voice\.TextScript\.extra-spacing-height")
    elif rest == "tsw":
        for p in DIALOGUE:
            dellines(p, r"^\s*(\\once\s+)?\\override Voice\.TextScript\.extra-spacing-width")
    elif rest == "nominimal":
        dellines(P22 + "common/layout.ily", r"^\s*#\(define page-breaking ly:minimal-breaking\)")
    elif rest == "nospacing":
        f = PIECE[n] + ("common/common.ily" if n in ("05", "08") else "common/layout.ily")
        dellines(f, r"^\s*obsolete-")
    elif rest == "noragged":
        f = PIECE[n] + ("common/common.ily" if n in ("05", "08") else "common/layout.ily")
        dellines(f, r"^\s*ragged-(last-)?bottom = ")
    elif rest == "autobeam":
        subs_all(PIECE[n], r"\\set Voice ?\. ?autoBeaming = ##f")
    elif rest == "incipitpad":
        dellines(PIECE[n] + "common/clef-key.ily",
                 r"\\once \\override Staff\.InstrumentName\.(self-alignment-X|padding) = ")
    elif rest == "noincipit":
        f = {"22": P22 + "LWV22LesPlaisirsDeLIleEnchantee.ly", "56": P56 + "lwv56.ly"}[n]
        rep(f, '\\version "2.26.0"\n', '\\version "2.26.0"\n#(ly:set-option \'non-incipit #t)\n')
    elif rest == "dialstaff":
        for p in DIALOGUE:
            dellines(os.path.dirname(p) + "/score.ily", r"\\override StaffSymbol\.(stencil|line-count) = ")
    elif rest == "vag":
        dellines(PIECE[n] + "common/layout.ily", r"\\override VerticalAxisGroup\.minimum-Y-extent = ")
    elif rest == "iname":
        dellines(PIECE[n] + "common/layout.ily", r"\\override InstrumentName\.space-alist = ")
    elif rest == "bfig":
        dellines(PIECE[n] + "common/layout.ily", r"\\override BassFigureAlignment(Positioning)?\.")
    elif rest == "blankline":
        dellines(P22 + "Lully/Fete/LWV22LesPlaisirsDeLIleEnchantee/ACcollation.ily", r"^  \\line \{ \}$")
    elif rest == "hspace":
        dellines(P22 + "Lully/Fete/LWV22LesPlaisirsDeLIleEnchantee/BDacteII.ily", r"^  \\hspace #1$")
    elif rest == "version":
        f = PIECE[n] + ("lwv05.ly" if n == "05" else "lwv08.ly")
        wr(f, '\\version "2.26.0"\n\n' + rd(f))
        print(f"added \\version to {f}")
    else:
        sys.exit(f"unknown variant {name}")


for part in sys.argv[1].split("+"):
    variant(part)
