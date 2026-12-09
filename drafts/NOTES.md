# Notes for the user

Not part of the pull request text.

## Branch and base

- Fork branch `minimal-bootstrap-aarch64-riscv64`, head 61d2fd3bccb7 (32 commits)
  on upstream master 759e01e2.  The series evaluates at every commit.
- Target `staging`: the aarch64-linux and riscv64-linux `stdenv` derivations
  change, so every package of both platforms rebuilds.  The stdenv of
  x86_64-linux and i686-linux is identical to master.
- Open the pull request only after coordinating with Gskartwii (Aleksi
  Hannula): the aarch64 part follows his draft NixOS/nixpkgs#487398, and
  NixOS/nixpkgs#494106 conflicts in default.nix, gcc and stage0.  The commits
  carry his `Co-authored-by` trailer (see below); do not contact him from here.

## One pull request or two

Two pull requests read better, stacked: aarch64-linux first (commits 1 to 13,
fully built from scratch and verified), riscv64-linux second (commits 14 to
32) once the riscv64-linux stdenv is built natively.  Reasons: the aarch64
part is verified end to end and small to review; the riscv64 part is 19
commits of fixes for RISC-V quirks (assembler, GCC 4.6 backport, mtimes) that
need different reviewers and are not verified past `minimal-bootstrap.test`;
reverting one architecture stays easy.  The cost is that riscv64 commits
touch the same files as the aarch64 ones (gcc/4-source.nix, tinycc,
default.nix), so the second pull request depends on the first.  If one pull
request is preferred, `pr-title.txt` and `pr-body.md` are written for the
whole series.  For the split, cut the series at commit 13 (the
bootstrap-files README commit); the first pull request ends there.

## Credits (Co-authored-by: Aleksi Hannula <ahannula4+nixgit@gmail.com>)

Commits 1 to 12 carry the trailer.  Commit 13 (README) and the riscv64 commits
do not: they are not derived from his work.  To change the form of the
credit, edit `credited-subjects.txt`, and rewrite with

    git filter-branch -f --msg-filter 'drafts/add-credits.sh drafts/credited-subjects.txt "Co-authored-by: ..."' upstream/master..HEAD

after stripping the old trailer.  Nothing derives from the two commits of
Philip Taron in #487398 (gnutar-musl script permissions, gcc eval on
unsupported systems).  Other credits in the commit messages: Ekaitz Zarraga's
GCC 4.6 RISC-V backport (commit 22), janneke's mes-0.27 tinycc-bootstrappable
branch (commit 15).

## Left over

- `pkgs/stdenv/linux/bootstrap-files/riscv64-unknown-linux-gnu.nix` and its
  entries in `pkgs/stdenv/linux/default.nix` and `make-bootstrap-tools-cross.nix`
  stay until the riscv64-linux stdenv is verified; drop them in a follow-up as
  was done for aarch64-linux.
- `refresh-tarballs.bash` still lists the aarch64 targets in `NATIVE_TARGETS`,
  as upstream left the i686 and x86_64 ones when it dropped their files.
- `pkgs/top-level/release.nix` still builds `stdenvBootstrapTools` for
  aarch64-linux; unchanged on purpose.
