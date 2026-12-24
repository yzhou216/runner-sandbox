# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare.py BEFORE AFTER PIECE OUTDIR
#
# Compares the published files of PIECE in two extracted out.tar trees:
# each PDF page by its rendering at 100 dpi and its text, each MIDI file
# byte for byte, the sources in the archive, and the metadata without
# its seconds.  Writes crops of the pages that differ to OUTDIR and
# prints the report.
import difflib, os, re, sys, zipfile
import pymupdf

before, after, piece, outdir = sys.argv[1:5]
os.makedirs(outdir, exist_ok=True)
tag = piece.replace('/', '_')


def files(root):
    d = os.path.join(root, 'dist/ftp', piece)
    res = {}
    if not os.path.isdir(d):
        return res
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        data = open(p, 'rb').read()
        if f.endswith('.zip'):
            with zipfile.ZipFile(p) as z:
                for n in sorted(z.namelist()):
                    res[f + ':' + n] = z.read(n)
        else:
            res[f] = data
    return res


def meta(root):
    p = os.path.join(root, 'build/meta', piece + '.scm')
    if not os.path.exists(p):
        return '(missing)'
    return re.sub(r'\(seconds \. \d+\)', '(seconds . N)', open(p, encoding='utf-8').read())


b, a = files(before), files(after)
print(f'### {piece}')
for line in difflib.unified_diff(meta(before).splitlines(), meta(after).splitlines(), 'meta-before', 'meta-after', lineterm=''):
    print('  meta', line)
for k in sorted(set(b) | set(a)):
    if k not in b or k not in a:
        print(f'  {k}: only in {"after" if k in a else "before"}')
        continue
    if b[k] == a[k]:
        print(f'  {k}: identical bytes')
        continue
    if k.endswith('.pdf'):
        db, da = pymupdf.open(stream=b[k], filetype='pdf'), pymupdf.open(stream=a[k], filetype='pdf')
        print(f'  {k}: bytes differ; pages {db.page_count} -> {da.page_count}; metadata before {db.metadata} after {da.metadata}' if db.metadata != da.metadata else f'  {k}: bytes differ; pages {db.page_count} -> {da.page_count}; same PDF metadata')
        for i in range(min(db.page_count, da.page_count)):
            pb = db[i].get_pixmap(dpi=100, colorspace=pymupdf.csGRAY)
            pa = da[i].get_pixmap(dpi=100, colorspace=pymupdf.csGRAY)
            tb, ta = db[i].get_text(), da[i].get_text()
            if pb.samples == pa.samples and tb == ta:
                continue
            if (pb.width, pb.height) != (pa.width, pa.height):
                print(f'    page {i+1}: size differs')
                continue
            w = pb.width
            sb, sa = pb.samples, pa.samples
            diff = [j for j in range(len(sb)) if sb[j] != sa[j]]
            if diff:
                ys = [j // w for j in diff]
                xs = [j % w for j in diff]
                box = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
                print(f'    page {i+1}: {len(diff)} pixels differ in box {box} (100 dpi)')
                r = pymupdf.Rect(box[0] * 0.72 - 20, box[1] * 0.72 - 20, box[2] * 0.72 + 20, box[3] * 0.72 + 20)
                safe = re.sub(r'[^A-Za-z0-9.-]', '_', k)
                for name, doc in (('before', db), ('after', da)):
                    doc[i].get_pixmap(dpi=150, clip=r).save(os.path.join(outdir, f'{tag}-{safe}-p{i+1}-{name}.png'))
            else:
                print(f'    page {i+1}: same pixels')
            if tb != ta:
                for line in difflib.unified_diff(tb.splitlines(), ta.splitlines(), lineterm='', n=0):
                    if not line.startswith(('---', '+++', '@@')):
                        print('      text', line)
    elif k.endswith(('.ly', '.ily', '.lyi')):
        print(f'  {k}: source differs')
        for line in difflib.unified_diff(b[k].decode('utf-8', 'replace').splitlines(), a[k].decode('utf-8', 'replace').splitlines(), lineterm='', n=0):
            if not line.startswith(('---', '+++', '@@')):
                print('      src', line)
    else:
        print(f'  {k}: bytes differ ({len(b[k])} -> {len(a[k])})')
