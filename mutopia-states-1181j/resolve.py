# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Resolve diff3 conflicts whose base is empty by keeping ours then theirs;
# print the others and exit 1
import sys
path = sys.argv[1]
lines = open(path, encoding='utf-8').read().split('\n')
out, i, bad = [], 0, 0
while i < len(lines):
    l = lines[i]
    if l.startswith('<<<<<<< '):
        j = i + 1
        ours, base, theirs = [], [], []
        while not lines[j].startswith('||||||| '):
            ours.append(lines[j]); j += 1
        j += 1
        while lines[j] != '=======':
            base.append(lines[j]); j += 1
        j += 1
        while not lines[j].startswith('>>>>>>> '):
            theirs.append(lines[j]); j += 1
        def mapped():
            # Theirs changes base line for line; apply each changed line to
            # the same line in ours, which must hold it unchanged, in order
            if len(theirs) != len(base):
                return None
            res, pos = list(ours), 0
            for b, t in zip(base, theirs):
                if b == t:
                    continue
                try:
                    k = res.index(b, pos)
                except ValueError:
                    return None
                res[k] = t
                pos = k + 1
            return res
        if not [b for b in base if b.strip()]:
            out += ours + theirs
        elif mapped() is not None:
            out += mapped()
        else:
            bad += 1
            print(f'{path}:{i+1}: unresolved', file=sys.stderr)
            print('  ours:', *ours, sep='\n    ', file=sys.stderr)
            print('  base:', *base, sep='\n    ', file=sys.stderr)
            print('  theirs:', *theirs, sep='\n    ', file=sys.stderr)
            out += lines[i:j+1]
        i = j + 1
    else:
        out.append(l); i += 1
open(path, 'w', encoding='utf-8').write('\n'.join(out))
sys.exit(1 if bad else 0)
