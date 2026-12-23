# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""glyphdiff.py OLD.tsv NEW.tsv: differences of two glyphs.py censuses.

Each line of a census is "PDF<TAB>kind<TAB>name<TAB>count"; the PDF
column is ignored.  Prints each glyph or word whose count differs, as
"kind name old new".
"""
import sys
from collections import Counter


def load(path):
    c = Counter()
    for line in open(path, encoding='utf-8'):
        parts = line.rstrip('\n').split('\t')
        if len(parts) == 4:
            c[(parts[1], parts[2])] += int(parts[3])
    return c


a, b = load(sys.argv[1]), load(sys.argv[2])
for key in sorted(set(a) | set(b)):
    if a[key] != b[key]:
        print(f'{key[0]}\t{key[1]}\t{a[key]}\t{b[key]}')
