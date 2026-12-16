# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Cleanup edits of MutopiaProject#1181.

Usage: edits.py REPO STEP

Applies one step to the checkout REPO.  Each substitution must match the
expected number of times, or the script stops without writing.
"""
import re
import sys
from pathlib import Path

repo, step = Path(sys.argv[1]), sys.argv[2]
PS = repo / "ftp/ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-lys"
PS_FILES = sorted(PS.glob("*.ly"))


def edit(path, subs):
    text = path.read_text(encoding="utf-8")
    new = text
    for pattern, repl, expected in subs:
        new, n = re.subn(pattern, repl, new, flags=re.M)
        ok = n == expected if isinstance(expected, int) else n in expected
        if not ok:
            raise SystemExit(f"{path}: {pattern!r} matched {n}, expected {expected}")
    if new == text:
        raise SystemExit(f"{path}: unchanged")
    path.write_text(new, encoding="utf-8")
    print(f"changed {path.relative_to(repo)}")


def w09_staff_size():
    edit(repo / "ftp/ChopinFF/O10/chopin-op-10-09-wfi/chopin-op-10-09-wfi.ly",
         [(r"^#\(set-global-staff-size 19\)\n\n", "", 1)])


def ps_props():
    for f in PS_FILES:
        edit(f, [
            # Definitions
            (r"^ViertelBalken = \\set Staff\.beatLength = \\musicLength 4\n", "", 1),
            (r"^Extraspace = \\once\\override Score\.SeparationItem\.padding = #\.2\n"
             r"HalbExtraSpace = \\once\\override Score\.SeparationItem\.padding = #\.5\n%\n", "", 1),
            # Uses
            (r"\\ViertelBalken(?![A-Za-z])", "", 5),
            (r"^[ \t]*\\Extraspace[ \t]*%[ \t]*% no-midi\n", "", 2),
            (r"^[ \t]*\\HalbExtraSpace\n", "", 1),
            # PianoStaff context that only held the override
            (r"^[ \t]*\\context \{\n[ \t]*\\PianoStaff\n[ \t]*\\override VerticalAlignment\.forced-distance = #15\.6\n[ \t]*\}\n",
             "", 1),
        ])


def bmh():
    edit(repo / "ftp/EmmettDD/bmh/bmh.ly", [
        (r"\\new PianoStaff \\with \{\n"
         r"[ \t]*% Usually fix at #7 for piano staves, but need more space\n"
         r"[ \t]*% for the many staff crossings, and for dynamics/articulations\n"
         r"[ \t]*\\override VerticalAlignment\.forced-distance = #9\n"
         r"[ \t]*\} <<\n",
         "\\\\new PianoStaff <<\n", 1),
    ])


def sor():
    edit(repo / "ftp/SorF/O2/sor_op2_2/sor_op2_2.ly", [
        (r"^% MACRO for hiding tuplet brackets and numbers\n", "% MACRO for hiding tuplet brackets\n", 1),
        (r"^[ \t]*\\override TupletBracket\.number-visibility % number-visibility is deprecated\. Tune the TupletNumber instead\n[ \t]*= ##f\n",
         "", 1),
        (r"%tweak to switch tuplet brackets and numbers off$", "%tweak to switch tuplet brackets off", 1),
    ])


def sousa(name):
    edit(repo / f"ftp/SousaJP/{name}/{name}.ly", [
        (r"^[ \t]*\\override VerticalAlignment #'forced-distance = #[0-9.]+\n", "", 1),
    ])


TUPLET_MACROS = ("TriolenZahlOben", "TriolenZahlUnten", "KlammerWeg", "TriolenZahlWeg", "TriolenZahl")
TUPLET_FUNCS = ("KlammerZahl", "Triole")
# Line of the keile voice that hides the tuplets of its hidden note
KEILE = r"^([ \t]*)\\TriolenZahlWeg\\KlammerWeg\\ViertelSpanner$"
KEILE_MACROS = ("TriolenZahlWeg", "KlammerWeg")


def ps_tuplets(macros=TUPLET_MACROS, funcs=TUPLET_FUNCS, keep_keile=False):
    for f in PS_FILES:
        text = f.read_text(encoding="utf-8")
        subs = []
        if keep_keile:
            # Protect the keile line from the removal of uses
            subs.append((KEILE, r"\1\\KEILEHIDE\\ViertelSpanner", 1))
        for name in macros:
            if keep_keile and name in KEILE_MACROS:
                continue
            subs.append((r"^" + name + r" = \\override Tuplet(?:Bracket|Number)\.[a-z-]+ = [^\n]*\n", "", 1))
        used = [m for m in macros if m != "TriolenZahl"]
        if used:
            # Uses of the macros: inline in a group of macros, or alone on a line
            uses = r"\\(?:" + "|".join(used) + r")(?![A-Za-z])"
            n_uses = len(re.findall(uses, text))
            subs.append((r"^[ \t]*(?:" + uses + r")+[ \t]*\n", "", range(0, 20)))
            subs.append((uses, "", range(0, n_uses + 1)))
        # Function definitions with their banner, and their calls
        for name in funcs:
            subs.append((r"^%\n%{20,}\n%%%%%%  " + name + r" verschieben  %+\n%{20,}\n"
                         r"#\(use-modules \(ice-9 optargs\)\)\n"
                         r"#\(define\*-public \(mus:make-context[^\n]*\n(?:[ \t][^\n]*\n)*?"
                         r"#\(define\*-public \(mus:override[^\n]*\n(?:[ \t][^\n]*\n)*?"
                         r"\$\(define\* \(" + name + r" dx dy #:optional once\)\n[ \t]*\(mus:override 'Bottom 'Tuplet(?:Bracket|Number) 'extra-offset \(cons dx dy\) once\)\)\n"
                         r"%{20,}\n",
                         "", 1))
            subs.append((r"^[ \t]*#\(" + name + r" [-.0-9]+ [-.0-9]+ #[tf]\)[ \t]*\n", "", range(1, 40)))
        if keep_keile:
            subs.append((r"\\KEILEHIDE", r"\\TriolenZahlWeg\\KlammerWeg", 1))
        edit(f, subs)
        names = [m for m in macros if not (keep_keile and m in KEILE_MACROS)] + list(funcs)
        body = f.read_text(encoding="utf-8")
        left = [n for n in names if re.search(r"\\" + n + r"(?![A-Za-z])|#\(" + n + r" |^" + n + r" =", body, re.M)]
        if left:
            raise SystemExit(f"{f}: left {left}")


STEPS = {
    "w09": w09_staff_size,
    "ps-props": ps_props,
    "bmh": bmh,
    "sor": sor,
    "gladiator": lambda: sousa("TheGladiator"),
    "eagle": lambda: sousa("TheInvincibleEagle"),
    "liberty": lambda: sousa("TheLibertyBell"),
    "ps-tuplets": ps_tuplets,
    "ps-hide": lambda: ps_tuplets(("TriolenZahlWeg", "TriolenZahl"), (), keep_keile=True),
    "ps-dir": lambda: ps_tuplets(("TriolenZahlOben", "TriolenZahlUnten"), ()),
    "t-hide": lambda: ps_tuplets(("TriolenZahlWeg", "TriolenZahl"), ()),
    "t-hide-keile": lambda: ps_tuplets(("TriolenZahlWeg", "TriolenZahl"), (), keep_keile=True),
    "t-bracket": lambda: ps_tuplets(("KlammerWeg",), ()),
    "t-dir": lambda: ps_tuplets(("TriolenZahlOben", "TriolenZahlUnten"), ()),
    "t-offset": lambda: ps_tuplets((), TUPLET_FUNCS),
    "t-all-keile": lambda: ps_tuplets(keep_keile=True),
}
STEPS[step]()
