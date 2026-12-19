# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# defs.py DIR...: names of variables defined in .ly/.ily files whose
# definition (up to the next top-level definition) holds appearance code
import sys, re, os
APP = re.compile(r"\\override|\\tweak|\\shape|offset|\\once|\\revert|\\set |\\stem|\\slur|\\tie|\\tuplet(Up|Down)|\\voice|\\shift|\\dynamic(Up|Down)|direction|transparent|Stem\.|extra-")
names = set()
for d in sys.argv[1:]:
    for root, _, fs in os.walk(d):
        for f in fs:
            if not f.endswith(('.ly', '.ily', '.lyi')): continue
            txt = open(os.path.join(root, f), encoding='utf-8', errors='replace').read()
            parts = re.split(r'(?m)^([A-Za-z][A-Za-z-]*)\s*=', txt)
            for i in range(1, len(parts) - 1, 2):
                body = parts[i + 1]
                body = re.split(r'(?m)^\S', body)[0] if '\n' in body else body
                first = parts[i + 1].split('\n')[0]
                full = re.split(r'(?m)^[A-Za-z%]', parts[i + 1][1:] if parts[i + 1].startswith('\n') else parts[i + 1])[0]
                if full.count('\n') <= 10 and (APP.search(first) or APP.search(full)):
                    names.add(parts[i])
print('|'.join(sorted(names)))
