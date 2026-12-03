<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# direnv async loading: fish hook in tmux on fish 3.7.0, 4.2.1 and 4.9.3, patched hook passes all 85 checks, snapshot hook fails 11

This session tests the fish hook of an unreleased asynchronous loading mode
of direnv (`async = true` in `direnv.toml`, `direnv export fish --async`,
`direnv async-wait --signal`, SIGUSR1 handler that redraws the prompt).

- `direnv/` is a snapshot of the direnv tree with the async feature and a
  patched `internal/cmd/shell_fish.go`.  It keeps direnv's MIT license.
- `base/shell_fish.go` is the fish hook of the snapshot before the patch.
  The `base` jobs copy it over the patched file before building.
- `tests/fish-async.sh` drives an interactive fish in a 120x40 tmux pane,
  one fresh fish and tmux session per check, with a throwaway HOME and XDG
  directories, and saves a pane capture after every step.  Every check runs
  even after another one failed; the script exits 1 if any assertion failed.
- `.github/workflows/direnv-async-fish.yml` builds direnv, runs the script,
  the upstream `fish ./test/direnv-test.fish`, and `go test ./...`, and
  uploads everything as `out.tar.gz`.

## Runners and results

| runner | fish | tmux | patched hook | snapshot hook |
| --- | --- | --- | --- | --- |
| ubuntu-24.04 (apt) | 3.7.0 | 3.4 | 85 of 85 pass | 11 failures |
| ubuntu-latest, Ubuntu 26.04 (apt) | 4.2.1 | 3.6 | 85 of 85 pass | 11 failures |
| macos-latest, macOS 26 arm64 (Homebrew) | 4.9.3 | 3.8 | 85 of 85 pass | not run |

The upstream fish test and `go test ./...` pass in every job.

- Run 47010609096 (commit 57d2a74): the final result above.
- Run 47009557693 (commit 56871f3): the same, except that one assertion of
  the script itself was wrong on fish 3.7.0 (tmux turns the tabs of `jobs`
  into spaces); fixed in 57d2a74.
- Run 47009412484 (commit f39917d): cancelled by the next push.

The snapshot hook fails because a Ctrl-C at the prompt kills the waiter
(which shares the process group of fish), a Ctrl-C while direnv waits for
the load cancels the fish event handler before it sources the result, the
replayed messages are printed on the old prompt line (or over the command
line), a user's `fish_mode_prompt` loses `$status` behind the wrapper, and an
erased `fish_mode_prompt` comes back as an empty function.

## Final snapshot

The snapshot was then replaced by the final tree, which includes this
branch's hook patch, the zsh and bash fixes, and hooks that pass the shell's
PID (`--async=$fish_pid`), so that only the shell that started a load
cancels or removes it.  Run 47046194284 (commit `c055680`) passes.
