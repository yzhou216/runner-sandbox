# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Summarise the lint output of the workflow as Markdown.

Usage: summarise.py OUT_DIR STUDENT_LINES

Reads the Clippy and rustdoc JSON, the rust-code-analysis metrics, and the
grep hits in OUT_DIR, splits each diagnostic into student or starter code by
the line ranges in STUDENT_LINES, prints the summary, and writes every
student diagnostic in full to OUT_DIR/student-diagnostics.txt.
"""

import collections
import json
import pathlib
import re
import sys

GROUPS = ["default", "pedantic", "nursery", "restriction"]
PLATFORMS = ["native", "wasm"]
ROOTS = ("common/", "server/", "client/")
LONG = 40
COMPLEX = 10


def load_ranges(path):
    ranges = collections.defaultdict(list)
    for line in open(path):
        if line.startswith("#") or not line.strip():
            continue
        name, first, last = line.split()
        ranges[name].append((int(first), int(last)))
    return ranges


class Classifier:
    def __init__(self, ranges):
        self.ranges = ranges

    def share(self, name, first, last):
        """Fraction of the lines first..last that the student added"""
        ranges = self.ranges.get(name, ())
        lines = range(first, last + 1)
        hits = sum(1 for n in lines if any(a <= n <= b for a, b in ranges))
        return hits / len(lines)

    def side(self, name, first, last=None):
        return "student" if self.share(name, first, last or first) >= 0.5 else "starter"


def local_span(span):
    """Follow macro expansions back to a span in the workspace"""
    while span is not None:
        if span["file_name"].startswith(ROOTS):
            return span
        expansion = span.get("expansion")
        span = expansion["span"] if expansion else None
    return None


Diagnostic = collections.namedtuple(
    "Diagnostic", "lint file first last column text message rendered"
)


def diagnostics(path):
    if not path.exists():
        return
    for line in open(path, errors="replace"):
        if not line.startswith("{"):
            continue
        try:
            record = json.loads(line)
        except json.JSONDecodeError:
            continue
        if record.get("reason") != "compiler-message":
            continue
        message = record["message"]
        if message["level"] not in ("warning", "error") or not message["spans"]:
            continue
        code = (message.get("code") or {}).get("code") or message["level"]
        primary = [s for s in message["spans"] if s["is_primary"]] or message["spans"]
        span = next((s for s in map(local_span, primary) if s), None)
        if span is None:
            continue
        text = span["text"][0]["text"] if span["text"] else ""
        yield Diagnostic(
            code,
            span["file_name"],
            span["line_start"],
            span["line_end"],
            span["column_start"],
            text,
            message["message"],
            message.get("rendered") or message["message"],
        )


def table(header, rows):
    lines = ["| " + " | ".join(header) + " |", "|" + " --- |" * len(header)]
    lines += ["| " + " | ".join(str(c) for c in row) + " |" for row in rows]
    return "\n".join(lines)


def lint_section(out, classify, student_log):
    print("## Clippy\n")
    status = []
    seen = {}
    for platform in PLATFORMS:
        for group in GROUPS:
            path = out / f"clippy-{group}-{platform}.json"
            found = list(diagnostics(path))
            errors = sum(1 for d in found if d.lint == "error")
            status.append((f"{group} {platform}", len(found), len(set(found)), errors))
            for d in found:
                key = (d.lint, d.file, d.first, d.column, d.message)
                if key in seen:
                    seen[key][2].add(platform)
                else:
                    seen[key] = (group, d, {platform})
    print(table(["Run", "Messages", "Unique", "Errors"], status), "\n")

    for group in GROUPS:
        counts = collections.Counter()
        for g, d, _ in seen.values():
            if g == group:
                counts[(d.lint, classify.side(d.file, d.first, d.last))] += 1
        lints = sorted({lint for lint, _ in counts}, key=lambda l: -sum(
            counts[(l, s)] for s in ("student", "starter")))
        rows = [(f"`{l}`", counts[(l, "student")], counts[(l, "starter")]) for l in lints]
        print(f"### New in the {group} run, unique over both platforms\n")
        print(table(["Lint", "Student", "Starter"], rows) if rows else "None.", "\n")

    per_file = collections.Counter()
    for _, d, _ in seen.values():
        per_file[(d.file, d.lint, classify.side(d.file, d.first, d.last))] += 1
    rows = sorted({(f, l) for f, l, _ in per_file})
    print("### Per file\n")
    print(table(["File", "Lint", "Student", "Starter"], [
        (f, f"`{l}`", per_file[(f, l, "student")], per_file[(f, l, "starter")])
        for f, l in rows]), "\n")

    print("### Student diagnostics\n")
    student = sorted(
        ((g, d, p) for g, d, p in seen.values()
         if classify.side(d.file, d.first, d.last) == "student"),
        key=lambda x: (x[1].file, x[1].first, x[1].lint))
    for group, d, platforms in student:
        print(f"- `{d.file}:{d.first}` {group} `{d.lint}` ({'/'.join(sorted(platforms))}): "
              f"{d.message}")
        student_log.write(f"== {group} {'/'.join(sorted(platforms))}\n{d.rendered}\n")
    print()


def rca_functions(space):
    if space.get("kind") == "function":
        yield space
    for child in space.get("spaces", []):
        yield from rca_functions(child)


def rca_rows(out):
    """Functions and closures measured by rust-code-analysis"""
    files = sorted((out / "rca").rglob("*.json")) if (out / "rca").exists() else []
    for path in files:
        try:
            unit = json.load(open(path))
        except (json.JSONDecodeError, UnicodeDecodeError):
            continue
        name = unit.get("name") or str(path)
        for root in ROOTS:
            if root in name:
                name = name[name.index(root):]
        for space in rca_functions(unit):
            yield name, space


def function_section(out, classify):
    print("## Function size and cognitive complexity (Clippy floor thresholds)\n")
    print("Lines count code lines without comments or blank lines; extents come "
          "from rust-code-analysis.\n")
    extents = {(name, s["start_line"]): s["end_line"] for name, s in rca_rows(out)}
    functions = {}
    cognitive = {}
    for platform in PLATFORMS:
        for d in diagnostics(out / f"clippy-complexity-{platform}.json"):
            value = re.search(r"\((\d+)/\d+\)", d.message)
            if not value:
                continue
            if d.lint == "clippy::too_many_lines":
                name = re.search(r"fn\s+(\w+)", d.text)
                functions[(d.file, d.first)] = {
                    "name": name.group(1) if name else "?", "file": d.file,
                    "first": d.first, "last": extents.get((d.file, d.first), d.last),
                    "lines": int(value.group(1)), "cognitive": 1,
                }
            elif d.lint == "clippy::cognitive_complexity":
                cognitive[(d.file, d.first)] = int(value.group(1))
    for key, function in functions.items():
        function["cognitive"] = cognitive.pop(key, 1)
    # What remains belongs to closures or to functions of a single line
    for (name, line), score in cognitive.items():
        enclosing = [f for f in functions.values()
                     if f["file"] == name and f["first"] <= line <= f["last"]]
        owner = min(enclosing, key=lambda f: f["last"] - f["first"])["name"] if enclosing else "?"
        functions[(name, line)] = {"name": f"closure in {owner}", "file": name,
                                   "first": line, "last": line, "lines": 0, "cognitive": score}
    if not functions:
        print("No data.\n")
        return
    for side in ("student", "starter"):
        rows = sorted(
            (f for f in functions.values()
             if classify.side(f["file"], f["first"], f["last"]) == side),
            key=lambda f: (-f["lines"], -f["cognitive"]))
        if side == "starter":
            rows = [f for f in rows if f["lines"] > LONG or f["cognitive"] > COMPLEX]
        print(f"### {side.capitalize()} functions"
              + (f" over {LONG} lines or complexity {COMPLEX}" if side == "starter" else "")
              + "\n")
        print(table(["Function", "Location", "Lines", "Cognitive", "Student share", "Flag"], [
            (f["name"], f"`{f['file']}:{f['first']}-{f['last']}`", f["lines"], f["cognitive"],
             f"{classify.share(f['file'], f['first'], f['last']):.0%}",
             "LONG " * (f["lines"] > LONG) + "COMPLEX" * (f["cognitive"] > COMPLEX))
            for f in rows]) if rows else "None.", "\n")


def rca_section(out, classify):
    print("## rust-code-analysis\n")
    rows = []
    for name, space in rca_rows(out):
        m = space["metrics"]
        first, last = space["start_line"], space["end_line"]
        rows.append((
            classify.side(name, first, last), space["name"], f"`{name}:{first}-{last}`",
            int(m["loc"]["sloc"]), int(m["loc"]["lloc"]), int(m["cyclomatic"]["sum"]),
            int(m["cognitive"]["sum"])))
    if not rows:
        print("No data.\n")
        return
    header = ["Function", "Location", "SLOC", "LLOC", "Cyclomatic", "Cognitive"]
    student = sorted((r for r in rows if r[0] == "student" and r[1] != "<anonymous>"),
                     key=lambda r: -r[3])
    print("### Student functions, without closures\n")
    print(table(header, [r[1:] for r in student]), "\n")
    starter = sorted((r for r in rows if r[0] == "starter" and (r[3] > LONG or r[6] > COMPLEX)),
                     key=lambda r: -r[3])
    print(f"### Starter functions over {LONG} lines or complexity {COMPLEX}\n")
    print(table(header, [r[1:] for r in starter]) if starter else "None.", "\n")


def doc_section(out, classify):
    print("## rustdoc\n")
    for path in sorted(out.glob("doc-*.json")):
        counts = collections.Counter(
            (d.lint, classify.side(d.file, d.first, d.last)) for d in set(diagnostics(path)))
        rows = [(f"`{l}`", counts[(l, "student")], counts[(l, "starter")])
                for l in sorted({l for l, _ in counts})]
        print(f"### {path.stem}\n")
        print(table(["Lint", "Student", "Starter"], rows) if rows else "No warnings.", "\n")


def grep_section(out, classify):
    path = out / "grep.txt"
    if not path.exists():
        return
    print("## Panics and unsafe code (grep)\n")
    pattern = re.compile(r"(unsafe|\.unwrap\(\)|\.expect\(|panic!|assert!|assert_eq!|"
                         r"assert_ne!|todo!|unimplemented!|unreachable!)")
    counts = collections.Counter()
    hits = []
    for line in open(path, errors="replace"):
        parts = line.rstrip("\n").split(":", 2)
        if len(parts) < 3 or not parts[1].isdigit():
            continue
        name, number, text = parts[0], int(parts[1]), parts[2]
        side = classify.side(name, number)
        found = set(pattern.findall(text))
        for match in found:
            counts[(match, side)] += 1
        if found and side == "student":
            hits.append(f"- `{name}:{number}` `{text.strip()}`")
    print(table(["Pattern", "Student", "Starter"], [
        (f"`{p}`", counts[(p, "student")], counts[(p, "starter")])
        for p in sorted({p for p, _ in counts})]), "\n")
    print("\n".join(hits) if hits else "No student hits.", "\n")


def main(out, ranges):
    out = pathlib.Path(out)
    classify = Classifier(load_ranges(ranges))
    with open(out / "student-diagnostics.txt", "w") as student_log:
        lint_section(out, classify, student_log)
    function_section(out, classify)
    rca_section(out, classify)
    doc_section(out, classify)
    grep_section(out, classify)


if __name__ == "__main__":
    main(*sys.argv[1:3])
