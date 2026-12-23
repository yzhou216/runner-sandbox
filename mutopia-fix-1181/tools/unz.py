# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Unpack the PDF and MIDI archives of PS-chopin-25-02 of each variant
# directory given into ps/a4, ps/let, and mid under it
import os
import sys
import zipfile

Z = 'dist/ftp/ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-'
for d in sys.argv[1:]:
    for kind, sub in (('a4-pdfs', 'ps/a4'), ('let-pdfs', 'ps/let'), ('mids', 'mid')):
        z = os.path.join(d, Z + kind + '.zip')
        if not os.path.exists(z):
            print('missing', z)
            continue
        out = os.path.join(d, sub)
        os.makedirs(out, exist_ok=True)
        with zipfile.ZipFile(z) as f:
            for n in f.namelist():
                if n.endswith('/'):
                    continue
                open(os.path.join(out, os.path.basename(n)), 'wb').write(f.read(n))
