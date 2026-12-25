# Usage: mkline.py REPO COMMIT OUT.patch FILE REGEX [FILE REGEX]...
# Writes a patch that deletes from each FILE at COMMIT every line matching
# REGEX (Python re.search); fails if a REGEX matches no line.
import re, subprocess, sys

repo, commit, out, *pairs = sys.argv[1:]
patch = []
for f, rx in zip(pairs[::2], pairs[1::2]):
    text = subprocess.run(["git", "-C", repo, "show", f"{commit}:{f}"], capture_output=True, check=True).stdout.decode()
    lines = text.split("\n")
    keep = [l for l in lines if not re.search(rx, l)]
    if len(keep) == len(lines):
        sys.exit(f"no match: {f} {rx}")
    import tempfile, os
    d = tempfile.mkdtemp()
    open(os.path.join(d, "a"), "w").write(text)
    open(os.path.join(d, "b"), "w").write("\n".join(keep))
    patch.append(subprocess.run(["diff", "-u", "--label", f"a/{f}", "--label", f"b/{f}", os.path.join(d, "a"), os.path.join(d, "b")],
                                capture_output=True, text=True).stdout)
open(out, "w").write("".join(patch))
