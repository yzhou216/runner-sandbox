# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""collect.py SRC DST: A4 PDF and MIDI files of a piece under one name.

Copies from the directory SRC each A4 PDF file (NAME-a4.pdf, or the PDF
files of NAME-a4-pdfs.zip) and each MIDI file (NAME.mid, or those of
NAME-mids.zip) into DST, named without -a4 and with
pictures-at-an-exhibition-all renamed pictures-at-an-exhibition, the
name of the score of the whole cycle in pull request 1180.
"""
import os, re, sys, zipfile, shutil


def norm(name):
    name = re.sub(r'-a4\.pdf$', '.pdf', name)
    return name.replace('pictures-at-an-exhibition-all', 'pictures-at-an-exhibition')


src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
for f in sorted(os.listdir(src)):
    p = os.path.join(src, f)
    if f.endswith('-a4.pdf') or f.endswith('.mid'):
        shutil.copy(p, os.path.join(dst, norm(f)))
    elif f.endswith('-a4-pdfs.zip') or f.endswith('-mids.zip'):
        with zipfile.ZipFile(p) as z:
            for m in z.namelist():
                base = os.path.basename(m)
                if base.endswith('.pdf') or base.endswith('.mid'):
                    with z.open(m) as i, open(os.path.join(dst, norm(base)), 'wb') as o:
                        shutil.copyfileobj(i, o)
