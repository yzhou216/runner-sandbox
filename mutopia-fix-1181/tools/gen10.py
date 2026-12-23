# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Write the variant directories of the exact states of PS-chopin-25-02 at
# the commits of the new series of #1181, and of partial variants
# Usage: gen9.py STATES SESSION HEADDIR OLDX24DIR
import difflib
import os
import sys

X, S, HEAD, X23 = sys.argv[1:5]
PIECE = 'ChopinFF/O25/PS-chopin-25-02'
LYS = f'ftp/{PIECE}/PS-chopin-25-02-lys'
F = ['a4-chopin-25-02-wfp', 'letter-chopin-25-02-wfp', 'a4-PS-chopin-25-02-i', 'letter-PS-chopin-25-02-i']


def read(d, f):
    return open(f'{d}/{f}.ly', encoding='utf-8').read().split('\n')


def state(k, f):
    return read(f'{X}/S{k}', f)


def hunks(A, B):
    return [o for o in difflib.SequenceMatcher(None, A, B, autojunk=False).get_opcodes() if o[0] != 'equal']


def apply(A, B, pick):
    # Apply to A the hunks of A -> B that pick(A, i1, i2) accepts
    out, pos = [], 0
    for tag, i1, i2, j1, j2 in hunks(A, B):
        out += A[pos:i1]
        out += B[j1:j2] if pick(A, i1, i2) else A[i1:i2]
        pos = i2
    return out + A[pos:]


def write(name, files):
    d = f'{S}/variants/{name}'
    for f, lines in files.items():
        p = f'{d}/{LYS}/{f}.ly'
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, 'w', encoding='utf-8').write('\n'.join(lines))
    open(f'{d}/pieces.txt', 'w').write(PIECE + '\n')


for k in range(10, 25):
    write(f'S{k}', {f: state(k, f) for f in F})
write('head', {f: read(HEAD, f) for f in F})


# x11: S10 without the calls of Text of commit 11 except those before the
# \cresc of bar 18 and the \dim of bar 19
def not1819(A, i1, i2):
    return '\\cresc' not in A[i2] and '\\dim' not in A[i2]


write('x11', {f: apply(state(10, f), state(11, f), not1819) for f in F})


# x13: S12 without the overrides of commit 13 except the one before
# "smorz." in a4-PS-chopin-25-02-i.ly
def x13(f):
    def pick(A, i1, i2):
        return not (f == 'a4-PS-chopin-25-02-i' and any('smorz.' in l for l in A[i2:i2 + 3]))
    return pick


write('x13', {f: apply(state(12, f), state(13, f), x13(f)) for f in F})


# x14: S13 without the call of Dynamik before the \p of bar 45 alone
def x14(A, i1, i2):
    return A[i1 - 1].rstrip().endswith('% Takt 44')


write('x14', {f: apply(state(13, f), state(14, f), x14) for f in F})

# x25: S24 with the alternative fingerings of the i files in KlammerPaar
# and the calls of Text before them, as before the \parenthesize edit of
# the update
write('x25', {f: (read(X23, f) if '-i' in f else state(24, f)) for f in F})


# x26: S24 without the call of Dynamik before the chord of bar 68 with the
# pp, in all four files
def nodyn68(f):
    A = state(24, f)
    out, dropped = [], 0
    for i, l in enumerate(A):
        nxt = ' '.join(A[i + 1:i + 6])
        if l.strip().startswith('#(Dynamik') and '\\pp' in nxt and 'Takt 68' not in l and '\\arpeggio' in nxt:
            dropped += 1
            continue
        out.append(l)
    print('x26', f, 'dropped', dropped)
    return out


write('x26', {f: nodyn68(f) for f in F})
