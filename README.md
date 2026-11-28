<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: root bash prompt fix

This branch tests one commit of
[yzhou216/flake](https://github.com/yzhou216/flake) on top of the
integrated refactor series, which `flake-check/base.patch` applies to both
trees and which ends at 972d3236c9822c0762872e54625dc0a4cf03b36e
(`flake-check/patch-from`).  The base commit is the flake's master at
1dd2043.

## Change under test

`9bb64e6 shell: show # in the root bash prompt` changes one line of
`systems/shell.nix`.  The prompt that bash shows outside Emacs is in single
quotes and ended in `\\$`, copied from the double-quoted NixOS default.
Bash does no backslash processing inside single quotes, so PS1 held `\\$`,
which the prompt decodes to a backslash and a plain `$` that quote removal
then reduces to `$`, for root as well.  The commit writes `\$`, which shows
`#` for root.  The double-quoted Emacs prompt was already right and stays
as it is.

Before the commit, the exact lines were checked locally with bash 5.3 and
`${PS1@P}` as uid 1000 and as uid 0 in a user namespace: the old
single-quoted prompt gave `$` for both, `\$` gave `$` for the user and `#`
for root, and the Emacs prompt gave the same as `\$`.

## Harness change

`flake-check/run.sh` ran `nix-diff` only in the GNU/Linux job, so a change
to the Darwin configurations showed only that their derivations changed.
This branch moves the `nix-diff` step out of the lint block, so the macOS
job diffs its changed targets too.

## Runs

| Run | Outcome |
| --- | --- |
| 46191889341 | The fix alone.  On GNU/Linux the toplevels of galago and router change, and both disko scripts, the bcachefs ISO, and its toplevel stay the same; `packages.x86_64-linux.openwrt` fails in both trees at a hash mismatch in the OpenWrt package index, as on the integrated base.  `nix-diff` traces both changes to `etc-bashrc` alone, where only `\\$` became `\$`.  On macOS iris and lexi change, without a `nix-diff`.  nixfmt and deadnix are clean, statix prints 21 lines in both trees |
| 46192612744 | Final run: the same `flake.patch`, with `nix-diff` on macOS as well.  Every changed derivation, on GNU/Linux and on macOS, differs only through `etc` and `etc-bashrc`, whose only difference is the `\\$` to `\$` change in the prompt.  The GNU/Linux evaluation messages are identical in both trees, and on macOS only the candidate prints a transient "SQLite database is busy" warning |
