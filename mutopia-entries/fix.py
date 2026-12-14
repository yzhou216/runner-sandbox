# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Apply the proposed fix of a group to the files of pieces.

Usage: python3 -I fix.py GROUP PIECE...

Run it at the root of a checkout of MutopiaProject/MutopiaProject.  Each
PIECE is a directory under ftp/, such as BachJS/BWV582/Passacaglia.  The
edits apply to the sources as they are in the repository, before
engrave-piece.sh converts them, and each is valid in the LilyPond version
that the piece declares unless its function says otherwise.  It prints the
number of edits made in each file.
"""

import pathlib
import re
import subprocess
import sys

EXTS = {".ly", ".ily", ".lyi"}


def sources(piece):
    root = pathlib.Path("ftp") / piece
    return sorted(p for p in root.rglob("*")
                  if p.is_file() and p.suffix in EXTS and not p.name.startswith("."))


def read(path):
    return path.read_bytes().decode("utf-8", errors="surrogateescape")


def write(path, text):
    path.write_bytes(text.encode("utf-8", errors="surrogateescape"))


def sexp_end(s, i):
    """Index after the Scheme list that opens at s[i]"""
    depth, j = 0, i
    while j < len(s):
        c = s[j]
        if c == '"':
            j += 1
            while j < len(s) and s[j] != '"':
                j += 2 if s[j] == "\\" else 1
        elif c == ";":
            while j < len(s) and s[j] != "\n":
                j += 1
            continue
        elif s.startswith("#\\", j):
            j += 3
            continue
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
            if depth == 0:
                return j + 1
        j += 1
    raise ValueError(f"unbalanced Scheme list at {i}")


def sexp_children(s, i):
    """Spans of the elements of the Scheme list that opens at s[i]"""
    out, j, end = [], i + 1, sexp_end(s, i) - 1
    while j < end:
        if s[j].isspace():
            j += 1
            continue
        k = j
        while s[k] in "'`,#":
            k += 1
        if s[k] == "(":
            e = sexp_end(s, k)
        elif s[k] == '"':
            e = k + 1
            while s[e] != '"':
                e += 2 if s[e] == "\\" else 1
            e += 1
        else:
            e = k
            while e < end and not s[e].isspace() and s[e] not in "()":
                e += 1
        out.append((j, e))
        j = e
    return out


def brace_end(s, i):
    """Index after the LilyPond block that opens with { at s[i]"""
    depth, j = 0, i
    while j < len(s):
        if s.startswith("%{", j):
            j = s.find("%}", j) + 2
            continue
        c = s[j]
        if c == "%":
            j = s.find("\n", j)
            j = len(s) if j < 0 else j
            continue
        if c == '"':
            j += 1
            while j < len(s) and s[j] != '"':
                j += 2 if s[j] == "\\" else 1
        elif c == "#" and s.startswith("#(", j):
            j = sexp_end(s, j + 1)
            continue
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return j + 1
        j += 1
    raise ValueError(f"unbalanced block at {i}")


def remove_spans(s, spans):
    """Text without the spans, dropping lines that become blank"""
    for a, b in sorted(spans, reverse=True):
        line_start = s.rfind("\n", 0, a) + 1
        line_end = s.find("\n", b)
        line_end = len(s) if line_end < 0 else line_end
        if (s[line_start:a] + s[b:line_end]).strip() == "":
            s = s[:line_start] + s[line_end + 1:]
        else:
            s = s[:a] + s[b:]
    return s


# Groups

def layout_spacing(s):
    """Remove between-system-space and -padding from \\layout blocks, where
    convert-ly rewrites them with staff-space, which only \\paper binds"""
    spans = []
    for m in re.finditer(r"\\layout\s*\{", s):
        a = m.end() - 1
        try:
            b = brace_end(s, a)
        except ValueError:
            continue
        for v in re.finditer(r"between-?system-?(space|padding)\s*=\s*#?[-\d.]+\s*(\\(mm|cm|in|pt))?",
                             s[a:b]):
            spans.append((a + v.start(), a + v.end()))
    return remove_spans(s, spans)


def auto_beam(s):
    """Remove the auto-beam settings of LilyPond 2.12, which 2.14 removed:
    beams then follow the default of the time signature"""
    spans = []
    for m in re.finditer(r"#\(\s*(override|revert)-auto-beam-setting\b", s):
        spans.append((m.start(), sexp_end(s, m.start() + 1)))
    for m in re.finditer(r"(\\set\s+)?([A-Za-z]+\s*\.\s*)?autoBeamSettings\s*=\s*#\s*[`']?", s):
        k = m.end()
        if s[k] == "(":
            spans.append((m.start(), sexp_end(s, k)))
    return remove_spans(s, spans)


def unfold_repeats(s):
    """unfold-repeats takes a list of repeat types since LilyPond 2.23"""
    s = re.sub(r"\\applyMusic\s*#\s*unfold-repeats\b", r"\\unfoldRepeats", s)
    return re.sub(r"\(unfold-repeats\s+(?!')", "(unfold-repeats '() ", s)


STRING = r'"(?:[^"\\]|\\.)*"'
TERM = rf"(?:{STRING}|\\[A-Za-z]+)"


def string_concat(s):
    """LilyPond 2.26 has no + between strings: drop the LaTeX taglines of
    LilyPond 2.4 and join the other strings with string-append"""
    s = re.sub(r"(?m)^[ \t]*tagline\s*=\s*\"\\\\raisebox.*\n", "", s)

    def join(m):
        terms = re.findall(TERM, m.group(0))
        args = [t[1:] if t.startswith("\\") else t for t in terms]
        return "#(string-append " + " ".join(args) + ")"

    return re.sub(rf"{TERM}(?:\s*\+\s*{TERM})+", join, s)


def deprecated_cresc(s):
    """Write \\deprecatedcresc and its kin, which convert-ly makes of the
    \\cresc of LilyPond 2.12 and LilyPond 2.20 removed, as the text
    crescendo of LilyPond 2.26.  Valid only in LilyPond 2.26, so it applies
    after convert-ly."""
    s = re.sub(r"([-^_])\s*\\deprecated(cresc|dim)\b", r"\1\\\2", s)
    s = re.sub(r"([-^_])\s*\\deprecatedend(cresc|dim)\b", r"\1\\!", s)
    s = re.sub(r"\\deprecated(cresc|dim)\b", r"<>\\\1", s)
    return re.sub(r"\\deprecatedend(cresc|dim)\b", r"<>\\!", s)


def old_relative(s):
    """Remove the old-relative option, which convert-ly refuses"""
    return remove_spans(s, [m.span() for m in re.finditer(r"[#$]\(ly:set-option\s+'old-relative\s*\)", s)])


def q_variable(s):
    """q is the chord repetition since LilyPond 2.12.3"""
    s = re.sub(r"(?m)^(\s*)q(\s*=)", r"\1qq\2", s)
    return re.sub(r"\\q(?![A-Za-z])", r"\\qq", s)


def set_octavation(s):
    """convert-ly turns set-octavation into \\ottava only for files older
    than 2.11.55"""
    s = ottava_bar(s)
    return re.sub(r"#\(\s*set-octavation\s+(-?\d+)\s*\)", r"\\ottava #\1", s)


def markup_order(s):
    """Move each define-markup-command before the first top-level form that
    uses it as #:NAME, since Guile 2 expands the markup macro at once"""
    for _ in range(100):
        # Top-level forms, with the assignment that a form may be the value of
        forms = [(m.start(), sexp_end(s, m.end() - 1))
                 for m in re.finditer(r"(?m)^(?:[A-Za-z][\w-]*\s*=\s*)?#\(", s)]
        moved = False
        for a, b in forms:
            m = re.match(r"#\(define-markup-command\s+\(([\w-]+)", s[a:b])
            if not m:
                continue
            use = re.compile(rf"#:{re.escape(m.group(1))}(?![\w-])")
            first = next((fa for fa, fb in forms if fa < a and use.search(s, fa, fb)), None)
            if first is not None:
                body = s[a:b] + "\n"
                rest = s[:a] + s[b:].lstrip("\n")
                s = rest[:first] + body + rest[first:]
                moved = True
                break
        if not moved:
            return s
    raise RuntimeError("markup_order did not settle")


def guile_format(s):
    """format of Guile 2 takes a destination before the format string"""
    return re.sub(r'\(format\s+"', '(format #f "', s)


def script_symbols(s):
    """Script and articulation names are symbols since LilyPond 2.23.6"""
    s = re.sub(r"\(assoc\s+([\w-]+)\s+default-script-alist\)",
               r"(assoc (if (string? \1) (string->symbol \1) \1) default-script-alist)", s)
    s = re.sub(r'\(acons\s+"([\w-]+)"', r"(acons '\1", s)
    s = re.sub(r'\(assoc-ref\s+([\w-]+)\s+"([\w-]+)"\)', r"(assoc-ref \1 '\2)", s)
    s = re.sub(r'\(make-articulation\s+"([\w-]+)"\)', r"(make-articulation '\1)", s)
    s = re.sub(r"(#\(set-script-property\s+)\"([\w-]+)\"", r"\1'\2", s)
    s = re.sub(r"('articulation-type\s+)\"([\w-]+)\"", r"\1'\2", s)
    s = re.sub(r"('articulation-type\s+)([A-Za-z][\w-]*)(?=\s*\))",
               r"\1(if (string? \2) (string->symbol \2) \2)", s)
    # The entries of default-script-alist are constants in Guile 2
    return re.sub(r"#\(assoc-set!\s+\(assoc-ref\s+([\w-]*script-alist)\s+'([\w-]+)\)\s+'([\w-]+)\s+([^()\s]+)\)",
                  r"#(set! \1 (acons '\2 (acons '\3 \4 (assoc-ref \1 '\2)) \1))", s)


def make_moment_crash(s):
    """convert-ly 2.26.0 crashes on #(ly:make-moment 3 1) and N 0"""
    s = re.sub(r"(#\(\s*ly:make-moment\s+)3(\s+|/)1(\s*\))", r"\g<1>6\g<2>2\3", s)
    return re.sub(r"(?m)^[ \t]*%.*#\(\s*ly:make-moment\s+\d+(\s+|/)0\s*\).*\n", "", s)


def define_in_expression(s):
    """Guile 2 forbids define inside if: assign the values instead"""
    out, last = [], 0
    for m in re.finditer(r"#\(if\b", s):
        if m.start() < last:
            continue
        a = m.start() + 1
        b = sexp_end(s, a)
        kids = sexp_children(s, a)
        cond, branches = kids[1], kids[2:]
        defs = [re.fullmatch(r"\(define\s+([\w?!-]+)\s+(.*)\)", s[x:y], re.S) for x, y in branches]
        fun = [re.fullmatch(r"\(define\s+\(([\w?!-]+)\s+([^()]*)\)\s+(.*)\)", s[x:y], re.S)
               for x, y in branches]
        c = s[cond[0]:cond[1]]
        if branches and all(defs):
            lines = []
            for n, d in enumerate(defs):
                vals = ["#f"] * 2
                vals[n] = d.group(2).strip()
                lines.append(f"{d.group(1)} = #(if {c} {vals[0]} {vals[1]})")
            out += [s[last:m.start()], "\n".join(lines)]
            last = b
        elif len(branches) == 1 and fun[0]:
            f = fun[0]
            out += [s[last:m.start()],
                    f"#(if {c} (set! {f.group(1)} (lambda ({f.group(2)}) {f.group(3)})))"]
            last = b
    return "".join(out) + s[last:]


def relative_language(s):
    """convert-ly gives \\relative without a pitch c', which is no note in
    the language that italiano.ly and others select"""
    if not re.search(r'\\include\s*"(italiano|francais|espanol|portugues|catalan|vlaams)\.ly"', s):
        return s
    # From 2.17.15 on, \relative without a pitch has another meaning
    v = VERSION_RE.search(s)
    if not v or key(v.group(2)) >= (2, 17, 15):
        return s
    return re.sub(r"(\\relative)(\s+(\{|[\\<]))", r"\1 do'\2", s)


def lyricsto_lyricmode(s):
    """\\lyricsto "voice" must be followed by a braced block or a variable
    in LilyPond 2.26: put an \\include or \\includeLyrics in braces, drop
    a \\lyricmode, which \\lyricsto implies, and write \\lyricsto "voice"
    \\new Lyrics of LilyPond 2.10 as \\new Lyrics \\lyricsto "voice" before
    the music"""
    voice = r'(?:\$[\w-]+|#?"[^"]*"|[A-Za-z][\w-]*)'
    s = re.sub(rf'\\lyricsto(\s*{voice}\s*)(\\new\s+Lyrics(?:\s*=\s*"[^"]*")?)\s+',
               r"\2 \\lyricsto\1", s)
    s = re.sub(rf"(\\lyricsto\s*{voice}\s*)\\lyricmode\s*\{{", r"\1{", s)
    return re.sub(rf'(\\lyricsto\s*{voice}\s*)(\\include(?:Lyrics)?\s*"[^"]*")', r"\1{ \2 }", s)


PROP_VALUE = r'(?:"(?:[^"\\]|\\.)*"|##[tf]|#\'?\((?:[^()]|\([^()]*\))*\)|#\'?[^\s{}]+|-?[\d.]+|[A-Za-z]+)'
PROP_OP = (r"\\(?:set|override)\s+[\w.]+(?:\s*#'[\w-]+)*\s*=\s*" + PROP_VALUE
           + r"|\\(?:unset|revert)\s+[\w.]+(?:\s*#'[\w-]+)*")


def context_propop(s):
    """\\new and \\context take music, which in LilyPond 2.26 a lone \\set
    or \\override is not: put the property operation in braces"""
    # In \layout, \context Staff \override ... is a context definition
    s = re.sub(r"(\\layout\s*\{\s*)\\context\s+([A-Z][A-Za-z]*)\s+(" + PROP_OP + ")",
               r"\1\\context { \\\2 \3 }", s)
    head = (r'(\\(?:new|context)\s+[A-Za-z]+(?:\s*=\s*(?:"[^"]*"|[A-Za-z]+))?'
            r"(?:\s*\\with\s*\{(?:[^{}]|\{[^{}]*\})*\})?)(\s+)(" + PROP_OP + ")")
    return re.sub(head, r"\1\2{ \3 }", s)


def make_pango(s):
    """convert-ly converts make-pango-font-tree only with a factor of 1"""
    return re.sub(r'(make-pango-font-tree(?:\s+"[^"]*"){3}\s+)[\d.]+(\s*\))', r"\g<1>1\2", s)


def removed_callbacks(s):
    """Remove VerticalAlignment.max-stretch, whose callback 2.14 removed,
    and use the stencil width for accidental-interface::width"""
    s = re.sub(r"\\override\s+([\w.]*\.)?VerticalAlignment\s*(#'|\.)\s*max-stretch\s*=\s*#\s*ly:align-interface::calc-max-stretch",
               "", s)
    return s.replace("ly:accidental-interface::width", "ly:grob::stencil-width")


def ottava_bar(s):
    """Guile 2 reads #0| and #1<, which convert-ly makes of
    #(set-octavation 0)| and #(set-octavation 1)<, as symbols"""
    return re.sub(r"(\\ottava\s*#-?\d+|#\(\s*set-octavation\s+-?\d+\s*\))(?=[^\s\d.)])", r"\1 ", s)


def version(s):
    """Correct the \\version statements that convert-ly cannot read"""
    s = re.sub(r'(\\version\s*"\d+\.\d+\.\d+)\.\d+"', r'\1"', s)
    if re.search(r"(?m)^\s*\\version", s):
        return s
    return re.sub(r'(?m)^%+\s*(\\version\s*"[\d.]+")', r"\1", s)


def guile_underscore(s):
    """_ is a syntactic keyword in Guile 2; LilyPond 2.26 calls gettext G_"""
    return re.sub(r'\(_\s+"', '(G_ "', s)


def dotted_pair(s):
    """Guile 2 reads ($vert . $horiz) as a pattern, not a pair"""
    return re.sub(r"#\(\s*\$(\w+)\s*\.\s*\$(\w+)\s*\)", r"#(cons \1 \2)", s)


def crash_unset_timing(s):
    """Unsetting Timing.baseMoment and beatStructure crashes LilyPond 2.26"""
    return re.sub(r"(?m)^[ \t]*\\unset\s+(Timing\s*\.\s*|Score\s*\.\s*)?(baseMoment|beatStructure)\b[ \t]*\n", "", s)


def no_page_break(s):
    """Experiment: remove \\noPageBreak, for the page-breaking assertion"""
    return re.sub(r"(\\tag\s*#'\w+\s*)?\\noPageBreak\b", "", s)


def glyph_bullet(s):
    """U+0095 is the bullet of Windows-1252, 0x95, read as Latin-1"""
    return s.replace("\u0095", "•")


def scheme_escapes(s):
    """Double the backslash of an escape that Guile 2 rejects, such as the
    \\o of \\once, in the strings of the top-level #(define forms"""
    valid = set('abfnrtvxuU0"\\\n')

    def fix_string(m):
        return re.sub(r"\\(.)", lambda e: e.group(0) if e.group(1) in valid else "\\\\" + e.group(1),
                      m.group(0), flags=re.S)

    parts, pos = [], 0
    for m in re.finditer(r"(?m)^#\(define", s):
        if m.start() < pos:
            continue
        try:
            end = sexp_end(s, m.start() + 1)
        except ValueError:
            continue
        form = re.sub(r'"(?:[^"\\]|\\.)*"', fix_string, s[m.start():end], flags=re.S)
        parts += [s[pos:m.start()], form]
        pos = end
    return "".join(parts) + s[pos:]


def misc(s):
    """Single pieces: a missing = in a header, a stray y after the last },
    an unquoted () and a #' that Guile 2 reads otherwise, include names
    whose case differs from the files, a no-break space after a direction,
    bare words as text scripts, which LilyPond 2.26 reads as one word with
    the note before them, book-last-page?, which LilyPond 2.26 calls
    on-last-page, and the escapes of scheme_escapes"""
    s = scheme_escapes(s)
    s = re.sub(r'(?m)^(\s*maintainerWeb)\s+(")', r"\1 = \2", s)
    s = re.sub(r"\(book-last-page\?(?=\s)", "(on-last-page", s)
    s = re.sub(r"\}y(\s*)\Z", r"}\1", s)
    s = re.sub(r"(=\s*)#\(\)", r"\1#'()", s)
    s = re.sub(r"(\(set-global-staff-size\s+)#'", r"\1", s)
    s = re.sub(r"([_^-])\u00a0", r"\1", s)
    s = re.sub(r"(_)(tutti)\b|\b(s-)(smorzando)\b|\b(d-)(\u00ba)", lambda m: "".join(
        f'{a}"{b}"' for a, b in zip(m.groups()[::2], m.groups()[1::2]) if a), s)
    return s.replace('\\include "LVB_Sonate_111_1_', '\\include "lvb_sonate_111_1_')


GROUPS = {
    "layout-spacing": layout_spacing,
    "auto-beam": auto_beam,
    "unfold-repeats": unfold_repeats,
    "string-concat": string_concat,
    "deprecated-cresc": deprecated_cresc,
    "old-relative": old_relative,
    "q-variable": q_variable,
    "set-octavation": set_octavation,
    "markup-order": markup_order,
    "guile-format": guile_format,
    "context-propop": context_propop,
    "script-symbols": script_symbols,
    "make-moment-crash": make_moment_crash,
    "define-in-expression": define_in_expression,
    "relative-language": relative_language,
    "lyricsto-lyricmode": lyricsto_lyricmode,
    "make-pango": make_pango,
    "removed-callbacks": removed_callbacks,
    "ottava-bar": ottava_bar,
    "version": version,
    "guile-underscore": guile_underscore,
    "dotted-pair": dotted_pair,
    "crash-unset-timing": crash_unset_timing,
    "no-page-break": no_page_break,
    "glyph-bullet": glyph_bullet,
    "misc": misc,
}

# Pieces with no \version at all, and the version from their history
MISSING_VERSION = {"HandelGF/Aylesford/09-menueti": "2.16.0"}

# Groups whose edits apply to the sources after convert-ly, as piece
# upgrade of the piece-tools branch leaves them, rather than before
UPGRADE_FIRST = {"deprecated-cresc"}

# Text crescendos that convert-ly renames for LilyPond 2.13.20, or renamed
CRESC_RE = re.compile(r"\\(?:deprecated)?(?:end)?(?:cresc|dim)(?![A-Za-z])")

VERSION_RE = re.compile(r'^(﻿)?\s*\\version\s*"(\d+(\.\d+)*)"', re.M)


def series(v):
    return tuple(int(x) for x in v.split(".")[:2])


def key(v):
    return tuple(int(x) for x in v.split("."))


def upgrade(piece, target):
    """Convert every file of the piece with convert-ly in place, as
    engrave-piece.sh does in its scratch copy"""
    files = sources(piece)
    declared = {p: m.group(2) for p in files for m in [VERSION_RE.search(read(p))] if m}
    if not declared:
        return
    lowest = min(declared.values(), key=key)
    for path in files:
        v = declared.get(path)
        extra = [] if v else [f"--from={lowest}", "--no-version"]
        if series(v or lowest) != target:
            # convert-ly keeps what it converted up to a rule that fails
            done = subprocess.run(["convert-ly", "--loglevel=WARN", "--edit", *extra, str(path)],
                                  stdin=subprocess.DEVNULL)
            if done.returncode:
                print(f"convert-ly failed on {path}", file=sys.stderr)


def main():
    group, pieces = sys.argv[1], sys.argv[2:]
    fn = GROUPS[group]
    target = None
    if group in UPGRADE_FIRST:
        out = subprocess.run(["lilypond", "--version"], capture_output=True, text=True,
                             check=True).stdout
        target = series(re.search(r"(\d+\.\d+\.\d+)", out).group(1))
    for piece in pieces:
        if target and not any(CRESC_RE.search(read(p)) for p in sources(piece)):
            continue
        if target:
            upgrade(piece, target)
        for path in sources(piece):
            old = read(path)
            new = fn(old)
            if group == "version" and piece in MISSING_VERSION and "\\version" not in new:
                new = f'\\version "{MISSING_VERSION[piece]}"\n' + new
            if new != old:
                write(path, new)
                print(f"{group}: edited {path}")


main()
