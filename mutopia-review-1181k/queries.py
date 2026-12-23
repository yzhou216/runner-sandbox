# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Run the queries of a file on the PDFs of each variant.

Each line is VARIANTS FILES COMMAND ARGS..., where VARIANTS and FILES are
comma-separated lists, FILES are PDF names without .pdf, and the PDF
argument of COMMAND is the PDF of the variant; kinddiff takes a second
variant as its last argument.  The PDFs are in ROOT/VARIANT/NAME.pdf.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ink  # noqa: E402

root, qfile = sys.argv[1], sys.argv[2]
for line in open(qfile):
    line = line.strip()
    if not line or line.startswith('#'):
        continue
    variants, files, cmd, *args = line.split()
    for v in variants.split(','):
        for f in files.split(','):
            pdf = f'{root}/{v}/{f}.pdf'
            if not os.path.exists(pdf):
                print(f'== {v} {f}: no PDF')
                continue
            print(f'== {v} {f}: {cmd} {" ".join(args)}')
            try:
                if cmd == 'kinddiff':
                    ink.run([cmd, pdf, f'{root}/{args[-1]}/{f}.pdf', *args[:-1]])
                else:
                    ink.run([cmd, pdf, *args])
            except Exception as e:  # keep going
                print(f'error: {e!r}')
            sys.stdout.flush()
