# Usage: mkstates.py REPO PIECEDIR UPDATE ADDFILE OUTLIST K...
# For each commit K (old syntax, before UPDATE), builds the state "K with
# the update, upcase and add-file commits applied on top": the tree of
# ADDFILE in which each file of PIECEDIR that differs between K and UPDATE^
# is replaced by convert-ly and ly reformat of its version at K, with the
# hand edits and later changes of that file (diff from the converted
# UPDATE^ version to the ADDFILE version) applied by patch.  Commits each
# state with parent K and writes "K STATE" lines to OUTLIST.
import os, subprocess, sys, tempfile, hashlib

repo, piece, update, addfile, outlist, *ks = sys.argv[1:]
def git(*a, inp=None):
    return subprocess.run(["git", "-C", repo, *a], input=inp, capture_output=True, check=True).stdout
work = tempfile.mkdtemp(prefix="conv-")
cache = {}

def convert_many(blobs):
    # blobs: list of (key, bytes); returns key -> converted bytes
    todo = [(k, b) for k, b in blobs if hashlib.sha1(b).hexdigest() not in cache]
    if todo:
        d = tempfile.mkdtemp(dir=work)
        names = []
        for i, (k, b) in enumerate(todo):
            n = os.path.join(d, f"f{i}.ily")
            open(n, "wb").write(b)
            names.append(n)
        script = r'''
for f in "$@"; do
  if grep -q '\\version' "$f"; then convert-ly --edit --to=2.26.0 "$f" >/dev/null 2>&1 || echo "FAILED $f";
  else convert-ly --edit --to=2.26.0 --from=2.11.39 --no-version "$f" >/dev/null 2>&1 || echo "FAILED $f"; fi
  rm -f "$f~"
done'''
        r = subprocess.run(["nix", "develop", repo, "--command", "bash", "-c", script, "bash", *names], capture_output=True, text=True)
        if r.returncode != 0 or "FAILED" in r.stdout:
            sys.exit("convert failed: " + r.stdout)
        subprocess.run(["nix", "shell", "nixpkgs#python3Packages.python-ly", "--command", "ly", "-d", "backup-suffix=", "--in-place", "reformat", "--", *names], check=True, capture_output=True)
        for (k, b), n in zip(todo, names):
            cache[hashlib.sha1(b).hexdigest()] = open(n, "rb").read()
    return {k: cache[hashlib.sha1(b).hexdigest()] for k, b in blobs}

def show(c, f):
    try:
        return git("show", f"{c}:{f}")
    except subprocess.CalledProcessError:
        return None

up = update + "^"
out = open(outlist, "a")
for k in ks:
    files = git("diff", "--name-only", k, up, "--", piece).decode().split()
    blobs = []
    for f in files:
        bk, bu = show(k, f), show(up, f)
        if bk is not None:
            blobs.append((("k", f), bk))
        if bu is not None:
            blobs.append((("u", f), bu))
    conv = convert_many(blobs)
    # Index of ADDFILE, then replace files
    env = dict(os.environ, GIT_INDEX_FILE=os.path.join(work, "index"))
    subprocess.run(["git", "-C", repo, "read-tree", addfile], env=env, check=True)
    notes = []
    for f in files:
        bk, bu, ba = show(k, f), show(up, f), show(addfile, f)
        if bk is None:
            subprocess.run(["git", "-C", repo, "rm", "--cached", "--quiet", "--", f], env=env, check=True)
            notes.append(f"deleted {f}")
            continue
        ck = conv[("k", f)]
        if bu is None or ba is None:
            new = ck
            notes.append(f"converted only {f}")
        else:
            cu = conv[("u", f)]
            d = tempfile.mkdtemp(dir=work)
            open(os.path.join(d, "cu"), "wb").write(cu)
            open(os.path.join(d, "ba"), "wb").write(ba)
            open(os.path.join(d, "ck"), "wb").write(ck)
            r = subprocess.run(["git", "merge-file", "--diff3", os.path.join(d, "ck"), os.path.join(d, "cu"), os.path.join(d, "ba")], capture_output=True)
            if r.returncode != 0:
                # Resolve each conflict as theirs plus the lines only ours has
                import re
                txt = open(os.path.join(d, "ck"), encoding="utf-8").read()
                def res(m):
                    ours, base, theirs = m.group(1), m.group(2), m.group(3)
                    bl = base.splitlines(True)
                    extra = [l for l in ours.splitlines(True) if l not in bl]
                    if any(l not in ours.splitlines(True) for l in bl if l not in theirs.splitlines(True)) is False:
                        pass
                    notes.append(f"resolved {f}: kept {''.join(extra).strip()}")
                    return theirs + "".join(extra)
                txt = re.sub(r"<<<<<<< [^\n]*\n(.*?)\|\|\|\|\|\|\| [^\n]*\n(.*?)=======\n(.*?)>>>>>>> [^\n]*\n", res, txt, flags=re.S)
                if "<<<<<<<" in txt:
                    sys.exit(f"merge failed for {k} {f} in {d}")
                open(os.path.join(d, "ck"), "w", encoding="utf-8").write(txt)
            new = open(os.path.join(d, "ck"), "rb").read()
        sha = git("hash-object", "-w", "--stdin", inp=new).decode().strip()
        mode = "100644"
        subprocess.run(["git", "-C", repo, "update-index", "--add", "--cacheinfo", f"{mode},{sha},{f}"], env=env, check=True)
    tree = subprocess.run(["git", "-C", repo, "write-tree"], env=env, capture_output=True, check=True).stdout.decode().strip()
    msg = f"state of {k}\n\n" + "\n".join(notes)
    c = git("commit-tree", tree, "-p", k, "-m", msg).decode().strip()
    print(k, c, len(files), "files", *notes, flush=True)
    out.write(f"{k} {c}\n")
