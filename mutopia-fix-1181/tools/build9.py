# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Build the new series of #1181 on BASE from the old series BASE..OLDHEAD:
# keep each commit's author and committer lines, rebase each kept commit
# with git merge-tree, and make the new, changed, moved, and dropped
# commits of the ninth round; print the map of old to new hashes
# Usage: build9.py BASE OLDHEAD MSGDIR REGENDIR
import os
import subprocess
import sys
import time

base, oldhead, msgdir, regendir = sys.argv[1:5]
D = 'ftp/ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-lys'
IDENT = 'Yiyu Zhou <yiyu@yiyuzhou.io>'


def git(*a, inp=None, check=True, env=None):
    r = subprocess.run(['git', *a], input=inp, capture_output=True, env=env)
    if check and r.returncode:
        sys.exit(f'git {a}: {r.stderr.decode()} {r.stdout.decode()}')
    return r


def out(*a, **k):
    return git(*a, **k).stdout.decode().strip()


def show(rev, path):
    return git('show', f'{rev}:{path}').stdout.decode('utf-8')


def tree_with(parent, files):
    # Tree of commit parent with the files of dict path -> content
    idx = os.path.join(regendir, 'tmp-index')
    env = dict(os.environ, GIT_INDEX_FILE=idx)
    git('read-tree', f'{parent}^{{tree}}', env=env)
    for path, text in files.items():
        blob = out('hash-object', '-w', '--stdin', inp=text.encode('utf-8'))
        git('update-index', '--cacheinfo', f'100644,{blob},{path}', env=env)
    t = out('write-tree', env=env)
    os.remove(idx)
    return t


def merged(old, parent, mbase=None):
    # Tree of parent with the change of old over mbase (default its parent)
    mbase = mbase or f'{old}^'
    r = git('merge-tree', '--write-tree', '--merge-base', mbase, parent, old, check=False)
    if r.returncode:
        sys.exit(f'conflict at {old}: {r.stdout.decode()}')
    return r.stdout.decode().split('\n')[0].strip()


def commit(tree, parent, old=None, msg=None):
    if old:
        raw = git('cat-file', 'commit', old).stdout
        hdr, m = raw.split(b'\n\n', 1)
        lines = hdr.split(b'\n')
        assert lines[1].startswith(b'parent ') and not lines[2].startswith(b'parent ')
        assert not any(l.startswith(b'gpgsig') for l in lines)
        a, c = lines[2], lines[3]
    else:
        stamp = f'{int(time.time())} -0800'.encode()
        a = b'author ' + IDENT.encode() + b' ' + stamp
        c = b'committer ' + IDENT.encode() + b' ' + stamp
        m = None
    key = old[:9] if old else msg
    path = os.path.join(msgdir, key + '.raw')
    if os.path.exists(path):
        m = open(path, 'rb').read()
    elif m is None:
        m = (msg + '\n').encode()
    body = b'\n'.join([b'tree ' + tree.encode(), b'parent ' + parent.encode(), a, c]) + b'\n\n' + m
    return out('hash-object', '-t', 'commit', '-w', '--stdin', inp=body)


def drop_line(text, line, count=1):
    L = text.split('\n')
    hits = [i for i, l in enumerate(L) if l == line]
    assert len(hits) == count, (line, hits)
    return '\n'.join(l for i, l in enumerate(L) if i not in hits)


revs = out('rev-list', '--reverse', f'{base}..{oldhead}').split()
subj = {c: out('log', '-1', '--format=%s', c) for c in revs}
by = {c[:9]: c for c in revs}
parent = out('rev-parse', base)
mapping = []
POCO = '    #(Text 0 2.6 #t)'
TEMPO = '    #(Text -1 -.6 #t)'
AFTER = "    \\override DynamicTextSpanner #'extra-offset = #'(0 . -3.3)"
for c in revs:
    s = c[:9]
    if s == '269fce7c6':
        mapping.append((c, 'dropped'))
        continue
    if s == 'ebfc638ca':
        mapping.append((c, 'moved'))
        continue
    if s == '46870c2a6':
        # Keep the call before "poco a poco cresc." in letter-chopin-25-02-wfp.ly
        f = f'{D}/letter-chopin-25-02-wfp.ly'
        before, after = show(f'{c}^', f), show(c, f)
        L = after.split('\n')
        i = L.index("    %#'(Y-offset . 60)") + 1
        assert L[i].startswith('    s2^\\markup {')
        L.insert(i, POCO)
        new = '\n'.join(L)
        assert POCO in before and new.count(POCO) == 1
        t = tree_with(merged(c, parent), {f: new})
        parent = commit(t, parent, c)
        mapping.append((c, parent))
        # New: remove the override after "smorz." from the A4 files
        fs = [f'{D}/a4-chopin-25-02-wfp.ly', f'{D}/a4-PS-chopin-25-02-i.ly']
        t = tree_with(parent, {f: drop_line(show(parent, f), AFTER) for f in fs})
        parent = commit(t, parent, msg='new-after-smorz')
        mapping.append(('new-after-smorz', parent))
        continue
    if s == '4bd449f3d':
        t = merged(c, parent)
        parent = commit(t, parent, c)
        mapping.append((c, parent))
        continue
    if s == 'ef68062ef':
        parent = commit(merged(c, parent), parent, c)
        mapping.append((c, parent))
        # New: remove the call before "poco a poco cresc." of bar 36
        f = f'{D}/letter-chopin-25-02-wfp.ly'
        t = tree_with(parent, {f: drop_line(show(parent, f), POCO)})
        parent = commit(t, parent, msg='new-poco')
        mapping.append(('new-poco', parent))
        # New: remove the call before "a tempo" of bar 58
        fs = [f'{D}/a4-chopin-25-02-wfp.ly', f'{D}/letter-chopin-25-02-wfp.ly']
        t = tree_with(parent, {f: drop_line(show(parent, f), TEMPO) for f in fs})
        parent = commit(t, parent, msg='new-atempo')
        mapping.append(('new-atempo', parent))
        continue
    if s == '99d6f8314':
        # Moved: remove the \break before bar 17 after 354c7f68c
        e = by['ebfc638ca']
        parent = commit(merged(e, parent), parent, e)
        mapping.append((e + '-moved', parent))
        # Regenerated update
        rdir = os.path.join(regendir, 'r-new')
        subprocess.run([os.path.join(regendir, 'regen.sh'), parent, rdir], check=True)
        names = ['a4-chopin-25-02-wfp', 'letter-chopin-25-02-wfp', 'a4-PS-chopin-25-02-i', 'letter-PS-chopin-25-02-i']
        files = {f'{D}/{n}.ly': open(os.path.join(rdir, n + '.ly'), encoding='utf-8').read() for n in names}
        t = tree_with(parent, files)
        parent = commit(t, parent, c)
        mapping.append((c, parent))
        continue
    parent = commit(merged(c, parent), parent, c)
    mapping.append((c, parent))
for a, b in mapping:
    print(a, b)
