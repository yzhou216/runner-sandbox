# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Variants of the head of treewide/other-2: each removes one piece of
# appearance code.  variants.py NAME SRC DEST copies the piece directory
# SRC (the piece at the head) to DEST and applies the edits of NAME, each
# of which must match exactly once.  variants.py --list prints
# NAME<TAB>PIECE<TAB>description.
import sys, os, shutil

P = "MussorgskyM/pictures-at-an-exhibition"
L = "pictures-at-an-exhibition-lys/"
R = "RachmaninoffS/O23/rach-prelude23-05"
E = "SchubertF/D328/Erlkoenig_alt"
EL = "Erlkoenig_alt-lys/"
V = {
    "trav-fing": ("VerdiG/Traviata_13", "remove the Fingering extra-offset of bar 21", [
        ("Traviata_13.ly", " \\once\\override Fingering.extra-offset = #'(0 . -3)", "")]),
    "trav-text": ("VerdiG/Traviata_13", "remove the TextScript extra-offset of bar 21", [
        ("Traviata_13.ly", " \\once\\override TextScript.extra-offset = #'(2 . 1)", "")]),
    "hor-f1": ("HoretzkyF/horetzky56", "remove the DynamicText extra-offset of line 146", []),
    "hor-f2": ("HoretzkyF/horetzky56", "remove the DynamicText extra-offset of line 171", []),
    "erl-tn": ("SchubertF/D328/Erlkoenig_alt", "remove nombreNoletH", [
        (EL + "Erlkoenig_alt.ly", "nombreNoletH  = \\once \\override TupletNumber.extra-offset = #'(0 . 1.5)\n", ""),
        (EL + "Erlkoenig.C2PianoBasNotes.include.pianoBasNoteABC.ly", " \\nombreNoletH", "", 2)]),
    "erl-mf": ("SchubertF/D328/Erlkoenig_alt", "remove the dynamD of the mf of pianoDynPart.ly line 40", []),
    "erl-p": ("SchubertF/D328/Erlkoenig_alt", "remove the dynamD of the p of pianoDynPart.ly line 88", []),
    "rach-dim": (R, "remove \\dyn #'(8 . 6.8) before the dim. of line 719", [
        ("rach-prelude23-05.ly", "  \\dyn #'(8 . 6.8)\n", "")]),
    "rach-ff": (R, "remove the X-offset of the whiteff of line 740", [
        ("rach-prelude23-05.ly", "  \\once \\offset X-offset -3 DynamicText\n  \\dyn -1.2 s1\\whiteff", "  \\dyn -1.2 s1\\whiteff")]),
    "rach-mdx": (R, "remove the X-offset of the m.d. of line 469", [
        ("rach-prelude23-05.ly", "  % page 4\n  \\once \\offset X-offset -5 TextScript\n", "  % page 4\n")]),
    "rach-mdy": (R, "remove the extra-offset of the m.d. of line 469", [
        ("rach-prelude23-05.ly", "  \\once \\override TextScript.extra-offset = #'(0 . -1.25)\n", "")]),
    "rach-pppx": (R, "remove the X-offset of the ppp of line 762", [
        ("rach-prelude23-05.ly", "  \\once \\offset X-offset -4 DynamicText\n  \\dyn #'(4.5 . -5)\n", "  \\dyn #'(4.5 . -5)\n")]),
    "rach-pppd": (R, "remove \\dyn #'(4.5 . -5) before the ppp of line 762", [
        ("rach-prelude23-05.ly", "  \\dyn #'(4.5 . -5)\n", "")]),
    "rach-ffy": (R, "remove the Y-offset of the ff of line 783", [
        ("rach-prelude23-05.ly", "  \\once \\override DynamicText.Y-offset = -4\n", "")]),
    "rach-ffd": (R, "remove \\dyn #'(0.3 . 0) before the ff of line 783", [
        ("rach-prelude23-05.ly", "  \\dyn #'(0.3 . 0)\n", "")]),
    "rach-acc": (R, "remove the Script staff-padding before the accent of line 367", [
        ("rach-prelude23-05.ly", "  \\once\\override Script.staff-padding = ##f\n", "")]),
    "rach-s476": (R, "remove the \\shape of the slur of line 476", []),
    "rach-s607": (R, "remove the \\shape of the slur of line 607", []),
    "rach-s619": (R, "remove the \\shape of the slur of line 619", []),
    "rach-s621": (R, "remove the \\shape of the slur of line 621", []),
    "pict-sf": (P, "remove adjustSf of baba-allegro-brio.ily", [
        (L + "baba-allegro-brio.ily", "adjustSf = \\once \\override DynamicText.X-offset = #-1.8\n", ""),
        (L + "baba-allegro-brio.ily", "  | \\adjustSf g4 \\sfcrescsf g", "  | g4 \\sfcrescsf g")]),
    "pict-sf2": (P, "remove adjustSfTwo of baba-allegro-brio.ily", [
        (L + "baba-allegro-brio.ily", "adjustSfTwo = \\once \\override DynamicText.X-offset = #0.7\n", ""),
        (L + "baba-allegro-brio.ily", " \\adjustSfTwo af-^", " af-^")]),
    "pict-texty": (P, "remove adjustTextY of catacombae.ly", [
        (L + "catacombae.ly", "adjustTextY = \\once \\override TextScript.Y-offset = #-6\n", ""),
        (L + "catacombae.ly", " \\adjustTextY cs'2.", " cs'2.")]),
    "pict-slur2": (P, "remove slurAdjustTwo of catacombae.ly", []),
    "pict-tie": (P, "remove tieAdjust of great-gate-allegro.ily", []),
    "pict-octtie": (P, "remove adjustOctaveTie of great-gate-allegro.ily", []),
    "pict-slur-brio": (P, "remove adjustSlur of baba-allegro-brio.ily", [
        (L + "baba-allegro-brio.ily", "adjustSlur = \\shape #'((0 . 0) (0 . 0) (0 . 0.5) (0 . 0.5)) Slur\n", ""),
        (L + "baba-allegro-brio.ily", "{ \\adjustSlur <b' b'>4", "{ <b' b'>4", 2)]),
    "pict-slur-molto": (P, "remove adjustSlur of baba-allegro-molto.ily", [
        (L + "baba-allegro-molto.ily", "adjustSlur = \\shape #'((0 . 0) (0 . 0) (0 . 0.5) (0 . 0.5)) Slur\n", ""),
        (L + "baba-allegro-molto.ily", "{ \\adjustSlur <b' b'>4", "{ <b' b'>4", 2)]),
    "pict-shift": (P, "remove the forceShiftOn of limoges.ly lines 81 and 82", [
        (L + "limoges.ly", "{ cf16 ( \\f f ) } \\\\ { \\forceShiftOn <af, cf>8 }", "{ cf16 ( \\f f ) } \\\\ { <af, cf>8 }", 2)]),
}


def edit_lines(path, fn):
    with open(path, encoding="utf-8") as f: lines = f.read().split("\n")
    with open(path, "w", encoding="utf-8") as f: f.write("\n".join(fn(lines)))


def apply(name, dest):
    piece, desc, edits = V[name]
    for e in edits:
        rel, old, new = e[:3]
        count = e[3] if len(e) > 3 else 1
        p = os.path.join(dest, rel)
        s = open(p, encoding="utf-8").read()
        n = s.count(old)
        if n != count: sys.exit(f"{name}: {rel}: {n} matches of {old!r}, expected {count}")
        open(p, "w", encoding="utf-8").write(s.replace(old, new))
    special(name, dest)


def delete_line(dest, rel, lineno, expect):
    p = os.path.join(dest, rel)
    def fn(lines):
        if expect not in lines[lineno - 1]: sys.exit(f"{rel}:{lineno}: {lines[lineno - 1]!r} lacks {expect!r}")
        return lines[:lineno - 1] + lines[lineno:]
    edit_lines(p, fn)


def special(name, dest):
    r = "rach-prelude23-05.ly"
    if name == "hor-f1":
        delete_line(dest, "horetzky56.ly", 146, "DynamicText.extra-offset = #'(-2.5 . 2.0)")
    elif name == "hor-f2":
        delete_line(dest, "horetzky56.ly", 171, "DynamicText.extra-offset = #'(-2.5 . 2.0)")
    elif name == "erl-mf":
        p = os.path.join(dest, EL + "Erlkoenig.C3PianoDynamiques.include.pianoDynPart.ly")
        def fn(lines):
            if lines[39].strip() != "\\dynamD s1\\mf": sys.exit(f"line 40: {lines[39]!r}")
            lines[39] = lines[39].replace("\\dynamD ", ""); return lines
        edit_lines(p, fn)
    elif name == "erl-p":
        p = os.path.join(dest, EL + "Erlkoenig.C3PianoDynamiques.include.pianoDynPart.ly")
        def fn(lines):
            if lines[87].strip() != "\\dynamD s1\\p": sys.exit(f"line 88: {lines[87]!r}")
            lines[87] = lines[87].replace("\\dynamD ", ""); return lines
        edit_lines(p, fn)
    elif name in ("rach-s476", "rach-s607", "rach-s619", "rach-s621"):
        n = int(name[6:])
        p = os.path.join(dest, r)
        def fn(lines):
            i = n - 1
            if "\\shape" not in lines[i]: sys.exit(f"line {n}: {lines[i]!r}")
            j = i
            while not lines[j].rstrip().endswith("Slur") and not lines[j].rstrip().endswith("Tie"):
                j += 1
            if not lines[j].rstrip().endswith("Slur"): sys.exit(f"line {n}: not a Slur shape")
            # The shape may share its first or last line with music
            first = lines[i][:lines[i].index("\\shape")]
            last = lines[j][lines[j].rindex("Slur") + 4:]
            joined = (first.rstrip() + " " + last.lstrip()).rstrip() if (first.strip() or last.strip()) else None
            return lines[:i] + ([joined] if joined is not None else []) + lines[j + 1:]
        edit_lines(p, fn)
    elif name == "pict-slur2":
        p = os.path.join(dest, L + "catacombae.ly")
        s = open(p, encoding="utf-8").read()
        d = "slurAdjustTwo = \\shape #'(\n                           ((0.0 . 0.0) (0.0 . -0.5) (0.0 . 0.0) (0.0 . -0.5))\n                           ((0.0 . 1.0) (0.0 . 0.0) (0.0 . 0.0) (0.0 . 0.0))\n                           )Slur\n"
        u = "{ \\forceShiftOn \\slurAdjustTwo d2."
        if s.count(d) != 1 or s.count(u) != 1 or s.count("slurAdjustTwo") != 2: sys.exit("pict-slur2: no match")
        open(p, "w", encoding="utf-8").write(s.replace(d, "").replace(u, "{ \\forceShiftOn d2."))
    elif name == "pict-tie":
        p = os.path.join(dest, L + "great-gate-allegro.ily")
        s = open(p, encoding="utf-8").read()
        d = "tieAdjust = \\once \\override Tie.Y-offset = #0.5\n"
        if s.count(d) != 1 or s.count("\\tieAdjust ") != 4: sys.exit("pict-tie: no match")
        open(p, "w", encoding="utf-8").write(s.replace(d, "").replace("\\tieAdjust ", ""))
    elif name == "pict-octtie":
        p = os.path.join(dest, L + "great-gate-allegro.ily")
        s = open(p, encoding="utf-8").read()
        a = s.index("adjustOctaveTie =\n"); b = s.index("\n\n", a) + 1
        d = s[a:b]
        if s.count(" \\adjustOctaveTie") != 2: sys.exit("pict-octtie: no match")
        open(p, "w", encoding="utf-8").write(s.replace(d, "").replace(" \\adjustOctaveTie", ""))


if __name__ == "__main__":
    if sys.argv[1] == "--list":
        for k, (piece, desc, _) in V.items(): print(f"{k}\t{piece}\t{desc}")
        sys.exit()
    name, src, dest = sys.argv[1:4]
    if os.path.exists(dest): shutil.rmtree(dest)
    shutil.copytree(src, dest, symlinks=True)
    apply(name, dest)
