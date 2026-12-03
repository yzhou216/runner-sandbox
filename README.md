# direnv: bash hook re-eval with an array PROMPT_COMMAND, and the process-fork test under load, before and after the fixes

Two fixes for direnv, each one commit on top of master `3d0b4ae` in
`yzhou216/direnv`:

- `a1a8ea9` (branch `bash-hook-prompt-command-array`, direnv/direnv#1683):
  the bash hook added `_direnv_hook` to an array PROMPT_COMMAND again every
  time it was evaluated.
- `1052aea` (branch `test-process-fork-flake`, direnv/direnv#1682): the
  process-fork test failed when `direnv export` took more than a second.

Workflow `.github/workflows/direnv-hook-and-fork-fixes.yml`, scripts in
`fixes/`.  `fixes/stress.sh` comes from the session branch
`direnv/2026-12-02-async-suite`.

## Results, run 47086822405

| job | runner | result |
| --- | --- | --- |
| bash hook | ubuntu-latest, bash 5.3.9 | new test fails with master's hook (array, after a space, after a newline) and passes with the fix; `go test ./...` and `test/direnv-test.bash` pass |
| bash hook | macos-latest, /bin/bash 3.2.57 | same |
| bash hook | macos-latest, Homebrew bash 5.3.20 | same |
| process-fork next to `make dist`, master | ubuntu-latest | 1 of 20 busy zsh runs failed, in process-fork; 0 of 20 busy bash runs; 0 of 6 idle |
| process-fork next to `make dist`, fix | ubuntu-latest | 0 of 40 busy runs and 0 of 6 idle failed |
| process-fork suites, fix | ubuntu-latest, macos-latest | bash and zsh suites pass, no forked `sleep 60` left |
| process-fork mutant, fix | ubuntu-latest | with `rc.go` reading the `.envrc` output until EOF, the bash suite fails in process-fork with "direnv export waited for the process that the .envrc forked" |

The master step of the stress job has `continue-on-error`, so the job shows
green; its `summary.tsv` artifact holds the failure.  An earlier session
(`direnv/2026-12-02-async-suite`, run 47043094641) saw 12 of 40 zsh runs fail
in process-fork on master under the same load.
