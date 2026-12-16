# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: python3 -I variants-2.py REPO COMMIT OUT [BASE]
#
# Writes one directory OUT/NAME per variant of the second review of
# MutopiaProject/MutopiaProject#1181, each with a pieces.txt and the files
# of its piece at COMMIT under ftp/, with one piece of appearance code of
# ChopinFF/O25/PS-chopin-25-02 or ChopinFF/O10/chopin-op-10-09-wfi removed.
# The variant head holds both pieces as they are.  Each edit must match:
# the script fails if it changes nothing in a file.
#
# Given BASE, the name of a variant of PS-chopin-25-02 such as ps-slur, it
# writes instead the variant BASE and each other variant of that piece on
# top of it, as OUT/BASE+NAME.

import pathlib
import re
import subprocess
import sys
import tarfile
import io

PS = "ChopinFF/O25/PS-chopin-25-02"
W09 = "ChopinFF/O10/chopin-op-10-09-wfi"
PS_FILES = [
    "a4-chopin-25-02-wfp.ly",
    "a4-PS-chopin-25-02-i.ly",
    "letter-chopin-25-02-wfp.ly",
    "letter-PS-chopin-25-02-i.ly",
]

repo, commit, out = sys.argv[1], sys.argv[2], pathlib.Path(sys.argv[3])
base = sys.argv[4] if len(sys.argv) > 4 else None


def snapshot(piece):
    """Files of a piece at COMMIT, as a dict of path to text."""
    data = subprocess.run(
        ["git", "-C", repo, "archive", commit, "ftp/" + piece],
        check=True,
        capture_output=True,
    ).stdout
    files = {}
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:
        for member in tar.getmembers():
            if member.isfile():
                files[member.name] = tar.extractfile(member).read()
    return files


def edit_lines(pattern):
    """Edit that deletes every uncommented line matching PATTERN."""
    regex = re.compile(pattern)

    def edit(text):
        return "".join(
            line
            for line in text.splitlines(keepends=True)
            if line.lstrip().startswith("%") or not regex.search(line)
        )

    return edit


def in_comment(text, pos):
    """Whether position POS of TEXT follows a % on its line."""
    return "%" in text[text.rfind("\n", 0, pos) + 1 : pos]


def edit_sub(pattern, repl):
    """Edit that replaces each match of PATTERN outside comments."""
    regex = re.compile(pattern, re.MULTILINE)

    def edit(text):
        def one(match):
            if in_comment(text, match.start()):
                return match.group(0)
            return repl(match) if callable(repl) else repl

        return regex.sub(one, text)

    return edit


def edit_nth_break(n):
    """Edit that deletes the Nth uncommented \\break of the file."""

    def edit(text):
        lines = text.splitlines(keepends=True)
        hits = [
            i
            for i, line in enumerate(lines)
            if not line.lstrip().startswith("%") and "\\break" in line.split("%")[0]
        ]
        i = hits[n]
        lines[i] = lines[i].replace("\\break", "", 1)
        return "".join(lines)

    return edit


# Alist argument of \overrideProperty, such as #'((a . 1) (b . 2))
ALIST = r"#'\((?:\s*\([^()]*\))+\s*\)"
LBSD = r"\\overrideProperty Score\.NonMusicalPaperColumn\.line-break-system-details"


def drop_fae(match):
    """One \\overrideProperty without its fixed-alignment-extra-space entry."""
    text = match.group(0)
    head, alist = re.match(r"(.*?)(" + ALIST + r")$", text, re.DOTALL).groups()
    entries = re.findall(r"\([^()]*\)", alist[2:])
    kept = [e for e in entries if "fixed-alignment-extra-space" not in e]
    if not kept:
        return ""
    return head + "#'(" + " ".join(kept) + ")"


def paper_line(key):
    return edit_lines(r"^\s*" + re.escape(key) + r"\s*=")


PS_VARIANTS = {
    "ps-brk": edit_sub(r"\\break(?=\\overrideProperty)", ""),
    "ps-brk-17": edit_nth_break(0),
    "ps-brk-20": edit_nth_break(1),
    "ps-brk-36": edit_nth_break(2),
    "ps-top-margin": paper_line("top-margin"),
    "ps-top-system": edit_lines(r"top-system-spacing\.basic-distance"),
    "ps-left-margin": paper_line("left-margin"),
    "ps-line-width": paper_line("line-width"),
    "ps-paper-width": paper_line("paper-width"),
    "ps-paper-height": paper_line("paper-height"),
    "ps-score-markup": edit_lines(r"score-markup-spacing\.basic-distance"),
    "ps-first-page-number": paper_line("print-first-page-number"),
    "ps-page-number": paper_line("print-page-number"),
    "ps-padding": edit_lines(r"system-system-spacing\.padding"),
    "ps-ragged-bottom": paper_line("ragged-bottom"),
    "ps-ragged-last-bottom": paper_line("ragged-last-bottom"),
    "ps-bottom-margin": paper_line("bottom-margin"),
    "ps-staff-size": edit_lines(r"set-global-staff-size"),
    "ps-lbsd": edit_sub(LBSD + r"\s*" + ALIST, ""),
    "ps-fae": edit_sub(LBSD + r"\s*" + ALIST, drop_fae),
    "ps-slur": edit_lines(r"\\override TupletNumber\.avoid-slur = #'outside"),
}

W09_VARIANTS = {
    "w09-pedal": edit_lines(r"\\set Staff\.pedalSustainStyle = #'mixed"),
    "w09-piano": edit_lines(r"^\s*\\Axpiano\s*$"),
    "w09-name": edit_lines(r"\\set GrandStaff\.instrumentName"),
    "w09-osp-pedal": edit_lines(r"\\override SustainPedalLineSpanner #'outside-staff-priority"),
    "w09-osp-text": edit_lines(r"\\override TextScript #'outside-staff-priority"),
}


def write(name, pieces, edit=None, edited=()):
    root = out / name
    for piece in pieces:
        for path, data in snapshot(piece).items():
            if edit is not None and path.endswith(edited):
                text = data.decode("utf-8")
                new = edit(text)
                if new == text:
                    sys.exit(f"{name}: no change in {path}")
                data = new.encode("utf-8")
            target = root / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
    (root / "pieces.txt").write_text("".join(p + "\n" for p in pieces))


if base is None:
    write("head", [W09, PS])
    for name, edit in PS_VARIANTS.items():
        write(name, [PS], edit, tuple(PS_FILES))
    for name, edit in W09_VARIANTS.items():
        write(name, [W09], edit, ("chopin-op-10-09-wfi.ly",))
else:
    first = PS_VARIANTS[base]
    write(base, [PS], first, tuple(PS_FILES))
    for name, edit in PS_VARIANTS.items():
        if name != base:
            write(f"{base}+{name}", [PS], lambda text, edit=edit: edit(first(text)), tuple(PS_FILES))
