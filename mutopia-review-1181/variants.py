# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Build the layout variants of the review of MutopiaProject#1181.

Usage: variants.py REPO OUT

REPO is a checkout of the branch to test, OUT the variants directory of
the sandbox session.  Each variant gets OUT/NAME/pieces.txt and a copy of
its piece directories under OUT/NAME/ftp with the changes applied.
"""
import re
import shutil
import sys
from pathlib import Path

repo, out = Path(sys.argv[1]), Path(sys.argv[2])

M23 = "Mendelssohn-BartholdyF/O23/Mendelssohn-BartholdyF_op_23_No_1"
NUNC = "Mendelssohn-BartholdyF/O69/MWV60/Nunc-dimittis"
W09 = "ChopinFF/O10/chopin-op-10-09-wfi"
PS = "ChopinFF/O25/PS-chopin-25-02"
GLAD = "SousaJP/TheGladiator"


def sub(text, pattern, repl, count_min=1, flags=re.M):
    new, n = re.subn(pattern, repl, text, flags=flags)
    if n < count_min:
        raise SystemExit(f"pattern {pattern!r} matched {n} times")
    return new


def no_paper_counts(t):
    # \paper block that only holds page-count and system-count
    return sub(t, r"^\s*\\paper\s*\{\s*(?:(?:page|system)-count = \d+\s*)+\}\n", "")


def no_page_breaks(t):
    t = sub(t, r"^\s*\\(?:no)?[pP]ageBreak\s*\n", "")
    t = sub(t, r"^\s*\\break\s*\n", "", 0)
    t = sub(t, r"^cbreak = \{ \\break \}\n", "", 0)
    return t


def nunc_breaks(t):
    return sub(t, r' \\break$', "", 2)


def no_staff_size(t):
    return sub(t, r"^#\(set-global-staff-size \d+\)\n", "")


def w09_no_osp(t):
    return sub(t, r"^\s*\\override (?:SustainPedalLineSpanner|TextScript) #'outside-staff-priority = #\d+\n", "", 2)


def w09_no_overrides(t):
    t = sub(t, r"^\s*\\once \\override Script #'avoid-slur = #'outside\n", "", 3)
    return no_staff_size(w09_no_osp(t))


SYS = r"\\overrideProperty Score\.NonMusicalPaperColumn\.line-break-system-details"


def ps_no_system_details(t):
    lines = t.split("\n")
    result, i, n = [], 0, 0
    while i < len(lines):
        line = lines[i]
        m = re.match(r"^(\s*)(\\break)?" + SYS + r"(.*)$", line)
        if m and not line.lstrip().startswith("%"):
            n += 1
            rest = m.group(3).strip()
            if m.group(2):
                result.append(m.group(1) + "\\break")
            if not rest:
                # value on the next line, possibly followed by a commented alternative
                i += 1
                assert lines[i].lstrip().startswith("#'(("), lines[i]
                if i + 1 < len(lines) and lines[i + 1].lstrip().startswith("%#'(("):
                    i += 1
            i += 1
            continue
        result.append(line)
        i += 1
    if n == 0:
        raise SystemExit("no system details")
    return "\n".join(result)


def ps_no_breaks(t):
    return sub(t, r"^(\s*)\\break(?=\\overrideProperty)", r"\1")


def ps_no_paper(t):
    # Keep the paper size; drop the margins, spacing, and raggedness
    return sub(t, r"^\\paper\s*\{.*?^\}[^\n]*\n", "", flags=re.M | re.S)


def ps_all(t):
    return ps_no_staff(ps_no_paper(ps_no_breaks_all(ps_no_system_details(t))))


def ps_no_breaks_all(t):
    return sub(t, r"^\s*\\break\s*\n", "", 0)


def ps_no_staff(t):
    return sub(t, r"^#\(set-global-staff-size [0-9.]+\)\n", "")


def ps_no_tuplet_overrides(t):
    for name in ("TriolenZahlOben", "TriolenZahlUnten", "KlammerWeg", "TriolenZahlWeg", "TriolenZahl"):
        t = sub(t, r"^(" + name + r" = ).*$", r"\1{}")
    t = sub(t, r"^\$\(define\* \((KlammerZahl|Triole) dx dy #:optional once\)\n.*$",
            r"$(define* (\1 dx dy #:optional once)\n   (make-music 'SequentialMusic))", 2)
    return t


def glad_tremolo(t):
    return sub(t, r"\\repeat tremolo 4 \{d,16\[\( d'\)\]\}", r"\\repeat tremolo 4 {d,16( d')}", 4)


VARIANTS = {
    "m23-a": (M23, [no_paper_counts]),
    "m23-b": (M23, [no_paper_counts, no_page_breaks]),
    "nunc-a": (NUNC, [no_paper_counts]),
    "nunc-b": (NUNC, [no_paper_counts, nunc_breaks]),
    "w09-a": (W09, [no_staff_size]),
    "w09-b": (W09, [w09_no_osp]),
    "w09-c": (W09, [w09_no_overrides]),
    "ps-a": (PS, [ps_no_system_details]),
    "ps-b": (PS, [ps_no_breaks]),
    "ps-c": (PS, [ps_no_paper]),
    "ps-d": (PS, [ps_no_staff]),
    "ps-e": (PS, [ps_all]),
    "ps-t": (PS, [ps_no_tuplet_overrides]),
    "glad-a": (GLAD, [glad_tremolo]),
}

HEAD = [M23, NUNC, W09, PS, GLAD]

if out.exists():
    shutil.rmtree(out)
for name, (piece, funcs) in VARIANTS.items():
    dst = out / name / "ftp" / piece
    shutil.copytree(repo / "ftp" / piece, dst, symlinks=True)
    (out / name / "pieces.txt").write_text(piece + "\n")
    for ly in sorted(dst.rglob("*.ly")):
        text = ly.read_text(encoding="utf-8")
        new = text
        for f in funcs:
            try:
                new = f(new)
            except SystemExit as e:
                if piece == PS and "-wfp" in ly.name or piece == PS:
                    raise SystemExit(f"{name} {ly}: {e}")
                raise SystemExit(f"{name} {ly}: {e}")
        if new != text:
            ly.write_text(new, encoding="utf-8")
            print(f"{name}: changed {ly.relative_to(out / name)}")
dst = out / "head"
for piece in HEAD:
    shutil.copytree(repo / "ftp" / piece, dst / "ftp" / piece, symlinks=True)
(dst / "pieces.txt").write_text("".join(p + "\n" for p in HEAD))
