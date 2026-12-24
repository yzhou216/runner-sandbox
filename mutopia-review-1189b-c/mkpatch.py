# usage: mkpatch.py REV OUT.diff OP FILE [OP FILE ...]
# Writes one git-style diff for the files of the Clementi piece, each
# changed by a named operation, and checks that each operation changes
# something
import sys, re, subprocess, difflib
REPO = "/home/yiyu/.t3/worktrees/MutopiaProject/llm-e3d6cad2-c52fcfa72ce09780"
BASE = "ftp/ClementiM/O42/clementi-op42/clementi-op42-lys/"
PAIR = r"\(\s*-?[\d.]+\s*\.\s*-?[\d.]+\s*\)"
CPTS = r"#'\s*\((?:\s*" + PAIR + r"\s*)+\)"


def sub_lines(text, pat, rep=""):
    return re.sub(pat, rep, text)


def drop_xo(t):
    # Remove extra-offset overrides and reverts; keep definitions valid
    t = re.sub(r"(\\once\s+)?\\override\s+[\w.]*extra-offset\s*=\s*#'\s*" + PAIR, "", t)
    t = re.sub(r"\\revert\s+[\w.]*extra-offset", "", t)
    t = re.sub(r"(?m)^(\s*\w+\s*=)\s*$", r"\1 {}", t)
    return t


def drop_cp(t):
    t = re.sub(r"(\\once\s+)?\\override\s+[\w.]*control-points\s*=\s*" + CPTS, "", t)
    return t


def drop_sp(t):
    t = re.sub(r'(?m)^(\s*)" +" (\\general-align)', r"\1\2", t)
    t = re.sub(r'(?m)^(\s*\})\s*" +"\s*$', r"\1", t)
    return t


def drop_nb(t):
    return re.sub(r"[ \t]*\\noBreak", "", t)


def p04_xo(t):
    t = re.sub(r"(?m)^(lift|sink)Note(One|Two) = .*\n", "", t)
    return re.sub(r"\\(lift|sink)Note(One|Two)", "", t)


def drop_vspace(t):
    return re.sub(r"%% vertical space skip\n#\(define-markup-command \(vspace.*?\n\n", "", t, flags=re.S)


def drop_prop(t):
    return re.sub(r"\\setProportionalScore", "", t)


def drop_shape(t):
    return re.sub(r"\\shapeSlur\s+#'\([^)]*\)", "", t)


def drop_nhstencil(t):
    return re.sub(r"[ \t]*\\override NoteHead\.stencil = #\(ly:make-stencil.*\n[ \t]*\\override Stem\.stencil = ##f\n[ \t]*\\override Flag\.stencil = ##f\n", "", t)


def drop_barnum(t):
    t = re.sub(r'\\with\s*\{\s*\\consists\s+"Bar_number_engraver"\s*\}', "", t)
    t = re.sub(r'\\context\s*\{\s*\\Score\s*\\remove\s+"Bar_number_engraver"\s*\}', "", t)
    return t


def drop_rest(t):
    # Pitched rests become plain rests
    return re.sub(r"\b[a-g](?:is|es|s)*[',]*(\d*\.*)\\rest", r"r\1", t)


def drop_align(t):
    # Markup alignment commands removed
    return re.sub(r"\\(right-align|left-align|halign #CENTER)\s*", "", t)


def drop_ic(t):
    # NoteColumn ignore-collision shortcuts removed
    return re.sub(r"\\ignoreClashNote(Once)?(?![A-Za-z])", "", t)


def drop_shiftoff(t):
    return re.sub(r"\\shiftOff(?![A-Za-z])", "", t)


def drop_stem(t):
    return re.sub(r"\\stem(Up|Down|Neutral)(?![A-Za-z])", "", t)


def drop_pos(t):
    # Beam positions overrides and reverts removed; definitions kept valid
    t = re.sub(r"(\\once\s+)?\\override\s+[\w.]*positions\s*=\s*#'\s*" + PAIR, "", t)
    t = re.sub(r"\\revert\s+[\w.]*positions", "", t)
    t = re.sub(r"(?m)^(\s*\w+\s*=)\s*$", r"\1 {}", t)
    return t


OPS = {k: v for k, v in globals().items() if callable(v) and k not in ("sub_lines",)}

rev, out, args = sys.argv[1], sys.argv[2], sys.argv[3:]
chunks = []
for op, f in zip(args[0::2], args[1::2]):
    path = BASE + f
    a = subprocess.run(["git", "-C", REPO, "show", f"{rev}:{path}"], capture_output=True, text=True, check=True).stdout
    b = OPS[op](a)
    if a == b:
        sys.exit(f"NO CHANGE {op} {f}")
    chunks.append("".join(difflib.unified_diff(a.splitlines(True), b.splitlines(True), "a/" + path, "b/" + path)))
    print(op, f, sum(1 for l in chunks[-1].splitlines() if l.startswith("-") and not l.startswith("---")), "lines removed/changed", file=sys.stderr)
open(out, "w").write("".join(chunks))
