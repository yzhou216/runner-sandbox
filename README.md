<!--
SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# direnv: zsh hook of asynchronous loading tested in tmux on Ubuntu and Darwin; redraw and Ctrl-C fixed

This session tests the zsh hook of direnv's asynchronous loading, an
unreleased feature, with an interactive zsh driven in tmux.  `direnv/` is a
snapshot of the feature with a changed `internal/cmd/shell_zsh.go`;
`zsh/base-shell_zsh.go` is the hook of the snapshot before the change.  The
workflow `.github/workflows/direnv-async-zsh.yml` runs a matrix over the
runner and the hook (`work` is the changed hook, `base` the original one):

- `go test ./...` with zsh installed, which includes `TestHookPreservesSIGINT`
  and `TestZshHookEvalContext`;
- the upstream `zsh ./test/direnv-test.zsh`;
- `zsh/zsh-async.sh`, 23 checks of the prompt, the redraw when a load
  finishes, Ctrl-C, cancelling, reloading, `DIRENV_LOADING_PROMPT`, `async =
  false`, the exit status, options and traps, yank-pop, a waiter that exits at
  once, non-interactive shells and subshells, a shell without zle, quiet
  logging, nested shells, PS2, incremental search, and open file
  descriptors, with a pane capture after every step;
- `zsh/zle-redraw.sh`, an experiment without direnv that compares ways for a
  `zle -F` handler to print and redraw.

The `base` jobs fail on purpose: they show the bugs that the change fixes.

## Runners and results

| Run | Commit | Jobs |
| --- | --- | --- |
| [47010189819](https://github.com/yzhou216/runner-sandbox/actions/runs/47010189819) | `4565840` | work: pass on ubuntu-latest and macos-latest; base: fail on both |
| [47011810648](https://github.com/yzhou216/runner-sandbox/actions/runs/47011810648) | `781da31` | work: pass on ubuntu-latest, macos-latest cancelled by the next push; base: fail on both |
| [47013720246](https://github.com/yzhou216/runner-sandbox/actions/runs/47013720246) | `e2e1d7a` | work: pass on ubuntu-latest (zsh 5.9), ubuntu-22.04 (zsh 5.8.1), and macos-latest (/bin/zsh 5.9); base: fail on ubuntu-latest and macos-latest |

`go test ./...` and the upstream zsh test passed in every job.  In the last
run, the changed hook passed 23 checks and recorded 4 observations on every
runner; the original hook failed 15 checks on both runners.

## Findings

- The original ready widget ran `zle -I`, the export, and `zle reset-prompt`.
  zle then drew the new prompt one line too high (it sends ESC M), over the
  last replayed message, so `direnv: export +SLOW` vanished from the screen.
  The changed hook collects the messages of direnv first: with messages, it
  prints them after `zle -I` and lets zle draw the prompt anew; without
  messages, it only calls `zle reset-prompt`.
- Ctrl-C in the wait window made zsh abandon the hook, so the exports that
  record the background load were dropped, the next prompt started a second
  load and waited again, and the first worker ran on unclaimed.  The changed
  hook notes the interrupt in a trap, applies the exports, and then passes the
  interrupt on, so the rest of the command line is still aborted.
- `zle -F -w` makes the handler count as the last widget, which breaks a
  yank-pop right after the redraw; the changed hook registers a plain
  handler, which redraws the same way.
- A nested interactive shell inherits `DIRENV_LOADING`, claims the job, and
  the outer shell then loads again from scratch; this needs a change in the Go
  core.

## Final snapshot

The snapshot was then replaced by the final tree: this branch's hook patch,
the bash and fish fixes, a prefix that is removed wherever it moved in PS1,
and hooks that pass the shell's PID (`--async=$$`), so that only the shell
that started a load cancels or removes it.  Run 47046190621 (commit
`e4f9ad1`): the `work` jobs pass on ubuntu-latest, ubuntu-22.04 and
macos-latest, including the `nested` check; the `base` jobs fail as before,
as intended.
