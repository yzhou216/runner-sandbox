<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# The fixes of the triage, on top of the integrated refactor series

`flake-check/base.patch` holds the integrated refactor series of
[yzhou216/flake](https://github.com/yzhou216/flake), 45 commits on 1dd2043
ending at 972d323, and both trees of every job start from it.
`flake-check/series` holds twelve commits that fix issues the triage of the
refactor agents verified, each written and reviewed on its own branch
(`flake/2026-11-28-fix-*`), then cherry-picked onto the series without
conflicts.

| Run | Outcome |
| --- | --- |
| 46191577236 | `base.patch` alone: base and candidate the same on GNU/Linux and macOS |
| 46193966705 | Each fix against the fixes before it: the unused emacs-unstable override, the facter message, `nixpkgs.hostPlatform`, the setup script, and the image builder's kernel option and comment change nothing; the t3code theme script, the polkit unit, the root prompt, the archived Homebrew tap, the shared package list, and `aggregateModules` change exactly the derivations they mean to |
