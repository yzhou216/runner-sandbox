<!--
SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# direnv async loading, bash hook in tmux on ubuntu bash 5.3 and macOS bash 3.2 and 5.3: patched hook passes

This session tested the bash hook of a snapshot of direnv's opt-in
asynchronous loading (`async = true` in `direnv.toml`, which prints
`(direnv: loading)` in front of the prompt while an `.envrc` loads in the
background).

- `direnv/` holds the snapshot with the changed hook
  (`direnv/internal/cmd/shell_bash.go`).  `bash/base-shell_bash.go` is the hook
  of the unchanged snapshot.  Both come from direnv and keep its MIT license.
- `bash/bash-async-test.sh` drives an interactive bash in a 120x40 tmux pane,
  saves a capture after every step, and checks the scenario: background load
  and prompt prefix, commands while loading, the end of a load (applied at the
  next prompt), a line typed at a stale prompt, cancel by `cd`, reload, Ctrl-C
  in the `async_timeout` window (default, custom, and ignored SIGINT traps),
  `DIRENV_LOADING_PROMPT`, `async = false` and no `direnv.toml`, PS1 and `$?`
  restored, `PROMPT_COMMAND` as a string and as an array, a PS1 with `\[\e[..m\]`,
  `\u@\h \w` and `$(...)`, prompt frameworks that rewrite PS1 before or after the
  hook, a virtual-environment style prefix, `set -u`, Ctrl-C of a synchronous
  load, and a nested shell.  `SECTIONS` picks groups of checks.
- `.github/workflows/direnv-async-bash.yml` runs it on `ubuntu-latest`
  (`/bin/bash` 5.3.9), `macos-latest` with `/bin/bash` 3.2.57, and
  `macos-latest` with Homebrew bash 5.3.20.  Each job also repeats the affected
  checks with the unchanged hook (allowed to fail), then runs
  `bash ./test/direnv-test.bash`, `./test/stdlib.bash`, and `go test ./...`
  with the bash under test first on `PATH`.

## Runs

| Run | Commit | Result |
| --- | --- | --- |
| [47011862456](https://github.com/yzhou216/runner-sandbox/actions/runs/47011862456) | first patch | ubuntu passed; macOS bash 3.2 failed the custom SIGINT trap case, Homebrew bash failed a long-line redraw check |
| [47043597171](https://github.com/yzhou216/runner-sandbox/actions/runs/47043597171) | no-op trap in place of any trap | ubuntu and bash 3.2 passed; Homebrew bash failed the long-line check |
| [47044619556](https://github.com/yzhou216/runner-sandbox/actions/runs/47044619556) | long-line check compared with the same PS1 set by hand | all three jobs passed |

## Outcome

With the unchanged hook, on every runner:

- Ctrl-C while `direnv export` waits for `async_timeout` makes bash abandon
  `PROMPT_COMMAND` and run it again, which starts a second background job,
  waits the whole timeout again, and leaves the first job behind.  Bash 3.2
  does the same with a SIGINT trap that runs `echo`.
- Ctrl-C of a synchronous load restarts the load instead of giving up.
- A command that puts text in front of PS1 while loading, such as a virtual
  environment's `activate`, makes the prefix stack and stay after the load.
- Evaluating the hook again with `PROMPT_COMMAND` as an array adds
  `_direnv_hook` once more each time.

The changed hook fixes all four.  Left as they are: bash applies a finished
load only at the next prompt, so a command typed at a stale prompt runs
without the new environment; a nested shell inherits `DIRENV_LOADING`, takes
the result, and the outer shell then loads again; on the macOS runner,
Homebrew bash garbles the redraw of a line that wraps onto a third row with a
long PS1, with or without direnv's prefix.

## Final snapshot

The snapshot was then replaced by the final tree: this branch's fixes for
Ctrl-C and the stacked prefix, and hooks that pass the shell's PID
(`--async=$$`), so that only the shell that started a load cancels or removes
it.  The fix for re-adding `_direnv_hook` to an array PROMPT_COMMAND was left
out, as it is an upstream bug for a change of its own.  Run 47046198609
(commit `d41492b`): bash 3.2 on macOS passes everything; on bash 5 (ubuntu,
macOS Homebrew) only `pcarr: hook added once after re-eval` fails, which is
that upstream bug.  The `nested` check shows the outer shell keeping its load.
