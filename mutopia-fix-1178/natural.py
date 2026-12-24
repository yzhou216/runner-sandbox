# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Natural gaps of a piece, in staff spaces, from the spacing settings of
# its source files (old or converted syntax): the basic-distance of the
# spacing, or its minimum-distance where that is larger, less the 4 staff
# spaces of a staff.  Defaults are those of LilyPond 2.26:
# StaffGrouper staff-staff-spacing 9/7, staffgroup-staff-spacing 10.5/8,
# system-system-spacing 12/8, score-system-spacing 14/8.
import os
import re


def texts(root):
    for d, _, fs in os.walk(root):
        for f in sorted(fs):
            if f.endswith((".ly", ".ily")):
                t = open(os.path.join(d, f), encoding="utf-8", errors="replace").read()
                # Drop block and line comments
                t = re.sub(r"%\{.*?%\}", "", t, flags=re.S)
                t = re.sub(r"%[^\n]*", "", t)
                yield t


NUM = r"#?\s*(-?[0-9.]+)"


def natural(root):
    sg = {"basic-distance": 9.0, "minimum-distance": 7.0}
    sys_ = {"basic-distance": 12.0, "minimum-distance": 8.0}
    for t in texts(root):
        for key in sg:
            # \override StaffGrouper #'staff-staff-spacing #'basic-distance = #20
            # \override StaffGrouper.staff-staff-spacing.basic-distance = #20
            # \override PianoStaff.StaffGrouper ... ; staff-staff-spacing.minimum-distance = #12 in \layout
            for m in re.finditer(r"StaffGrouper\s*[.#' ]+\s*staff-staff-spacing\s*[.#' ]+\s*" + key + r"\s*=\s*" + NUM, t):
                sg[key] = float(m.group(1))
            for m in re.finditer(r"(?<![-\w])staff-staff-spacing\.\s*" + key + r"\s*=\s*" + NUM, t):
                sg[key] = float(m.group(1))
        for key in sys_:
            for m in re.finditer(r"system-system-spacing\s*[.#' ]+\s*" + key + r"\s*=\s*" + NUM, t):
                sys_[key] = float(m.group(1))
            for m in re.finditer(r"system-system-spacing\s*=\s*#'\s*\(([^;]*?)\)\s*\)", t, flags=re.S):
                mm = re.search(r"\(\s*" + key + r"\s*\.\s*(-?[0-9.]+)\s*\)", m.group(1) + ")")
                if mm:
                    sys_[key] = float(mm.group(1))
    return dict(staff=max(sg.values()) - 4, system=max(sys_.values()) - 4, sg=sg, sys=sys_)


if __name__ == "__main__":
    import sys
    for r in sys.argv[1:]:
        print(r, natural(r))
