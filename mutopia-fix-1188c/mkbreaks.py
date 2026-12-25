# Usage: mkbreaks.py REPO COMMIT PIECEDIR PREFIX OUTDIR
# Writes to OUTDIR one patch per break command (\break, \pageBreak,
# \noBreak, \noPageBreak) of the LilyPond files of PIECEDIR at COMMIT,
# outside comments, each removing that one command, named
# PREFIX<nnn>.patch, and OUTDIR/PREFIX-index.tsv with name, file, line,
# column, command, and the line.
import os, re, subprocess, sys

repo, commit, piece, prefix, outdir = sys.argv[1:]
os.makedirs(outdir, exist_ok=True)
files = subprocess.run(["git", "-C", repo, "ls-tree", "-r", "--name-only", commit, "--", piece],
                       capture_output=True, text=True, check=True).stdout.split()
pat = re.compile(r"\\(break|pageBreak|noBreak|noPageBreak)(?![A-Za-z])")
index = open(os.path.join(outdir, f"{prefix}-index.tsv"), "w")
n = 0
for f in files:
    if not f.endswith((".ly", ".ily")) or f.endswith("test-titling.ly"):
        continue
    text = subprocess.run(["git", "-C", repo, "show", f"{commit}:{f}"], capture_output=True, check=True).stdout.decode()
    lines = text.split("\n")
    inblock = False
    for i, line in enumerate(lines):
        # Strip block and line comments, outside strings
        code, j, instr = [], 0, False
        while j < len(line):
            ch = line[j]
            if inblock:
                if line.startswith("%}", j):
                    inblock = False; j += 2; code.append("  "); continue
                code.append(" "); j += 1; continue
            if ch == '"' and (j == 0 or line[j - 1] != "\\"):
                instr = not instr
            if not instr and line.startswith("%{", j):
                inblock = True; code.append("  "); j += 2; continue
            if not instr and ch == "%":
                break
            code.append(ch); j += 1
        code = "".join(code)
        for m in pat.finditer(code):
            n += 1
            name = f"{prefix}{n:03d}"
            a, b = m.start(), m.end()
            # Remove the command and one space next to it
            if b < len(line) and line[b] == " ":
                b += 1
            elif a > 0 and line[a - 1] == " ":
                a -= 1
            new = lines[:i] + [line[:a] + line[b:]] + lines[i + 1:]
            old_path = os.path.join(outdir, ".old"); new_path = os.path.join(outdir, ".new")
            open(old_path, "w").write(text); open(new_path, "w").write("\n".join(new))
            d = subprocess.run(["diff", "-u", "--label", f"a/{f}", "--label", f"b/{f}", old_path, new_path],
                               capture_output=True, text=True).stdout
            open(os.path.join(outdir, f"{name}.patch"), "w").write(d)
            index.write(f"{name}\t{f}\t{i + 1}\t{m.start() + 1}\t{m.group(0)}\t{line.strip()}\n")
for p in (".old", ".new"):
    if os.path.exists(os.path.join(outdir, p)):
        os.remove(os.path.join(outdir, p))
print(n, "patches")
