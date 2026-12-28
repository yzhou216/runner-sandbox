# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# gaps2.py GEOMDIR OUT.tsv PDF...: gaps.tsv rows, as measure.py writes them,
# for the pages of each PDF, turned so that the staves run across where the
# page is printed sideways (no staff found unturned)
import sys, os
sys.path.insert(0, sys.argv[1])
import pymupdf
import geom

out = open(sys.argv[2], "w")
print("key\tpage\tsystem\tkind\tindex\tgap_ss\tss\ty_upper\ty_lower\tobjects_between", file=out)


def gaps(key, pno, staves, objs):
    systs = geom.systems(staves, objs)
    prev_last = None
    for si, sy in enumerate(systs):
        if prev_last is not None:
            a, b = prev_last, sy[0]
            print(key, pno, si, "system", 0, f"{(b['top'] - a['bottom']) / a['ss']:.3f}", f"{a['ss']:.3f}",
                  f"{a['bottom']:.2f}", f"{b['top']:.2f}", 0, sep="\t", file=out)
        for ti in range(1, len(sy)):
            a, b = sy[ti - 1], sy[ti]
            print(key, pno, si, "staff", ti, f"{(b['top'] - a['bottom']) / a['ss']:.3f}", f"{a['ss']:.3f}",
                  f"{a['bottom']:.2f}", f"{b['top']:.2f}", 0, sep="\t", file=out)
        prev_last = sy[-1]


for path in sys.argv[3:]:
    src = pymupdf.open(path)
    key = os.path.basename(path)
    fonts0 = geom.FontCache(src)
    for page in src:
        objs, staves, ss, _ = geom.page_objects(src, page, fonts0.page_fonts(page.number))
        turned = 0
        if not staves:
            W, H = page.rect.width, page.rect.height
            best = None
            for rot in (90, 270):
                dst = pymupdf.open()
                np_ = dst.new_page(width=H, height=W)
                np_.show_pdf_page(np_.rect, src, page.number, rotate=rot)
                fonts = geom.FontCache(dst)
                res = geom.page_objects(dst, dst[0], fonts.page_fonts(0))
                if best is None or len(res[1]) > len(best[1]):
                    best = res
            objs, staves, ss, _ = best
            turned = 1
        gaps(key, page.number + 1, staves, objs)
        print(path, page.number + 1, "turned", turned, "staves", len(staves), file=sys.stderr)
out.close()
