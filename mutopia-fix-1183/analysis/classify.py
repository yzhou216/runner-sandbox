# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Classify the contacts of a report directory: drop artifacts of the
# classifier and normal contacts, keep the rest.
import sys, csv, os, collections, json

DIGITS = {"zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"}


def bb(s):
    return tuple(float(v) for v in s.split(","))


def staves(d):
    st = collections.defaultdict(list)
    sysrows = list(csv.DictReader(open(os.path.join(d, "systems.tsv")), delimiter="\t"))
    gaps = list(csv.DictReader(open(os.path.join(d, "gaps.tsv")), delimiter="\t"))
    g = collections.defaultdict(list)
    for r in gaps:
        if r["kind"] == "staff":
            g[(r["key"], r["page"], r["system"])].append(r)
    for r in sysrows:
        k = (r["key"], r["page"], r["system"])
        tops = [float(r["top"])] + [float(x["y_lower"]) for x in sorted(g[k], key=lambda x: int(x["index"]))]
        bots = [float(x["y_upper"]) for x in sorted(g[k], key=lambda x: int(x["index"]))] + [float(r["bottom"])]
        for t, b in zip(tops, bots):
            st[(r["key"], r["page"])].append((t, b, float(r["ss"]), float(r["x0"]), float(r["x1"])))
    return st


def classify(r, ST):
    a, b = r["clsA"], r["clsB"]
    A, B = bb(r["bboxA"]), bb(r["bboxB"])
    pair = {a, b}
    S = ST.get((r["key"], r["page"]), [])
    # Strokes of a markup such as \bracket { \dynamic "f" }, which share the
    # source location, line and column, of its text: one object
    if r["srcA"] == r["srcB"] != "-" and pair & {"dyn", "text"} and pair & {"beam", "stem"}:
        return "art:markup"

    ss = S[0][2] if S else 5.0
    if pair == {"head"}:
        # Heads of a chord, which a stem touches both of, and heads a third
        # apart in one note column, whatever their stems, share ink by the
        # design of the font; heads side by side that touch count
        if r["nameB"].endswith("+stem") or r["nameA"].endswith("+stem"):
            return "ok:chord"
        if abs(A[0] - B[0]) < 0.3 or abs(A[2] - B[2]) < 0.3:
            return "ok:column"
        # Heads a second apart set side by side, on the two sides of a stem
        # or, stemless, next to each other, overlap slightly by design
        dy = abs((A[1] + A[3]) / 2 - (B[1] + B[3]) / 2)
        ox = min(A[2], B[2]) - max(A[0], B[0])
        if abs(dy - ss / 2) < 0.1 * ss and ox < 0.3 * min(A[2] - A[0], B[2] - B[0]):
            return "ok:second"
    if pair == {"curve", "stem"}:
        # A slur that LilyPond attaches at the end of a stem, such as a
        # grace slur at the stem of its main note
        s = A if a == "stem" else B
        cy0, cy1 = float(r["y0"]), float(r["y1"])
        if min(abs(cy0 - s[1]), abs(cy1 - s[3]), abs(cy1 - s[1]), abs(cy0 - s[3])) < 0.1:
            return "ok:slur-stem-end"
    if pair == {"brtip", "stem"}:
        t, s = (A, B) if a == "brtip" else (B, A)
        if abs(t[0] - s[0]) < 0.3:
            return "art:bracket"
    if "diag" in pair:
        dg = A if a == "diag" else B
        other = b if a == "diag" else a
        w, h = dg[2] - dg[0], dg[3] - dg[1]
        if w > 3 * ss and h < 0.9 * ss and other in ("staff", "stem"):
            return "art:mmrest"
        if other == "fing":
            return "art:figure-slash"
    if pair == {"staff", "text"}:
        t = B if b == "text" else A
        name = r["nameB"] if b == "text" else r["nameA"]
        cy = (t[1] + t[3]) / 2
        for top, bot, sss, x0, x1 in S:
            if top - 0.6 <= (A if a == "staff" else B)[1] + 0.25 <= bot + 0.6:
                inside = top < cy < bot
                if name in DIGITS:
                    # A digit that touches the top or bottom line of its staff
                    # counts wherever its centre lies; one that touches only
                    # inner lines is inside the staff
                    ly = (A if a == "staff" else B)[1] + 0.25
                    outer = abs(ly - top) < 0.6 or abs(ly - bot) < 0.6
                    return "ok:digit-inside" if inside and not outer else "tuplet-on-staff"
                return "text-in-staff" if inside else "text-on-staff"
        return "text-staff?"
    return "x:" + "x".join(sorted(pair))


def main():
    d = sys.argv[1]
    ST = staves(d)
    rows = [r for r in csv.DictReader(open(os.path.join(d, "contacts.tsv")), delimiter="\t")
            if float(r["area"]) > 0 or float(r["dist"]) == 0]
    out = []
    for r in rows:
        r["cat"] = classify(r, ST)
        out.append(r)
    # A digit that touches an outer staff line counts for every line it
    # touches; only a digit that touches inner lines alone is exempt
    outer = {(r["key"], r["page"], r["bboxA"], r["bboxB"]) for r in out if r["cat"] == "tuplet-on-staff"}
    glyph = lambda r: (r["key"], r["page"], r["bboxB"] if r["clsA"] == "staff" else r["bboxA"])
    outer_glyphs = {glyph(r) for r in out if r["cat"] == "tuplet-on-staff"}
    for r in out:
        if r["cat"] == "ok:digit-inside" and glyph(r) in outer_glyphs:
            r["cat"] = "tuplet-on-staff"
    c = collections.Counter(r["cat"] for r in out)
    kept = [r for r in out if not r["cat"].startswith(("art:", "ok:"))]
    print(f"{os.path.basename(d)}: {len(rows)} contacts, {len(kept)} kept; " + ", ".join(f"{k} {v}" for k, v in sorted(c.items())))
    if len(sys.argv) > 2:
        w = csv.DictWriter(open(sys.argv[2], "w"), fieldnames=list(out[0].keys()), delimiter="\t", lineterminator="\n")
        w.writeheader()
        w.writerows(kept)


main()
