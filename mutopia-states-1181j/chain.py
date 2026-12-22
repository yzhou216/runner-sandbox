# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Check that consecutive exact states differ as the converted commits do
import sys, re
from collections import Counter
X = sys.argv[1]
F = ['a4-PS-chopin-25-02-i', 'a4-chopin-25-02-wfp', 'letter-PS-chopin-25-02-i', 'letter-chopin-25-02-wfp']
def norm(path):
    out = []
    for l in open(path, encoding='utf-8'):
        n = re.sub(r'\s+', '', l)
        n = n.replace('\\deprecatedcresc', '\\cresc').replace('\\deprecateddim', '\\dim')
        if n and n not in ('{', '}'):
            out.append(n)
    return Counter(out)
ok = True
for k in range(6, 23):
    for f in F:
        s0, s1 = norm(f'{X}/S{k-1:02d}/{f}.ly'), norm(f'{X}/S{k:02d}/{f}.ly')
        c0, c1 = norm(f'{X}/conv/C{k-1:02d}/{f}.ly'), norm(f'{X}/conv/C{k:02d}/{f}.ly')
        ds = (s0 - s1, s1 - s0)
        dc = (c0 - c1, c1 - c0)
        if ds != dc:
            ok = False
            print(f'S{k:02d} {f}: differs')
            print('  S removed-not-C', dict((ds[0] - dc[0])), 'C removed-not-S', dict(dc[0] - ds[0]))
            print('  S added-not-C', dict((ds[1] - dc[1])), 'C added-not-S', dict(dc[1] - ds[1]))
print('chain ok' if ok else 'chain differs')
