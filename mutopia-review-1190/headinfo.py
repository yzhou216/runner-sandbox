# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: headinfo.py REPORTDIR OUT
#
# Summarizes the problems of one engraved state measured by measure.py:
# contacts (distance 0 or shared area) by kind, those whose source lines
# hold appearance code (written to OUT.appearance.tsv), pages with ink
# outside the paper, systems whose ink runs past their staff lines, and
# negative gaps between staves.
import sys
import os
import csv
import re
import collections

APPEAR = re.compile(r"\\override|\\tweak|\\once|\\revert|extra-offset|X-offset|Y-offset|\\stem(Up|Down)|\\slur(Up|Down)|\\tie(Up|Down)|"
                    r"\\phrasingSlur(Up|Down)|\\dynamic(Up|Down)|\\tuplet(Up|Down)|\\shift(On|Off)|\\shiftOnn|force-hshift|padding|"
                    r"\\stemNeutral|positions|\\moveTie|\\tieHeadGap|\\blank|\\dynaShift|\\textShift|dynShiftY|staff-padding|"
                    r"\\set\s|\\hide|\\omit|transparent|direction|\\textLengthOn|\\fatText|\\noBeam|\[|\]|[_^]\s*\\|[_^]\"|[_^][-.>]")


def rows(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f, delimiter="\t"))


def main():
    d, out = sys.argv[1], sys.argv[2]
    C = [r for r in rows(os.path.join(d, "contacts.tsv")) if float(r["area"]) > 0 or float(r["dist"]) == 0]
    lines = []
    lines.append(f"contacts {len(C)}")
    for k, v in collections.Counter(f"{r['clsA']}x{r['clsB']}" for r in C).most_common():
        lines.append(f"  {v} {k}")
    ap = [r for r in C if APPEAR.search(r["textA"].split(" // ")[-1]) or APPEAR.search(r["textB"].split(" // ")[-1])]
    lines.append(f"appearance-line contacts {len(ap)}")
    if C:
        with open(out + ".appearance.tsv", "w") as f:
            w = csv.DictWriter(f, fieldnames=list(C[0].keys()), delimiter="\t")
            w.writeheader()
            for r in ap:
                w.writerow(r)
    for r in rows(os.path.join(d, "pages.tsv")):
        if r["outside"] == "1":
            lines.append(f"outside {r['key']} p{r['page']} ink {r['ink_x0']} {r['ink_y0']} {r['ink_x1']} {r['ink_y1']} of {r['width']}x{r['height']}")
    for r in rows(os.path.join(d, "systems.tsv")):
        if float(r["ink_x1"]) > float(r["x1"]) + 1.0:
            lines.append(f"ink-past-system {r['key']} p{r['page']} s{r['system']} staff_x1 {r['x1']} ink_x1 {r['ink_x1']}")
    for r in rows(os.path.join(d, "gaps.tsv")):
        if float(r["gap_ss"]) < 0:
            lines.append(f"negative-gap {r['key']} p{r['page']} s{r['system']} {r['kind']} {r['index']} {r['gap_ss']}")
    open(out + ".txt", "w").write("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
