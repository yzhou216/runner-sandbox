<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# direnv asynchronous loading: complete test suite of a snapshot against upstream 3d0b4ae, with Nix on x86_64-linux and aarch64-darwin, cross builds, go test -race, forced --async suites, and probes

`direnv/` holds a snapshot of direnv with opt-in asynchronous loading
(`direnv export --async`, `direnv async-load`, `direnv async-wait`, and new
bash, zsh, and fish hooks).  It keeps direnv's MIT license.  The workflow
[direnv-async-suite.yml](.github/workflows/direnv-async-suite.yml) tests it
side by side with the upstream commit it is based on, so that each failure
is either new or pre-existing:

| job | runners | what |
| --- | --- | --- |
| base | ubuntu-latest | finds the upstream base by comparing trees ([suite/find-base.sh](suite/find-base.sh)) |
| nix | ubuntu-latest, macos-latest | every `checks.<system>` of the flake, `--keep-going`, one log per check ([suite/nix-checks.sh](suite/nix-checks.sh)) |
| cross | ubuntu-latest | `go vet` and `go build` with CGO_ENABLED=0 for solaris, illumos, aix, dragonfly, windows, plan9, darwin, freebsd, netbsd, and openbsd ([suite/go-cross.sh](suite/go-cross.sh)) |
| race | ubuntu-latest | `go vet` and `go test -race ./...` with zsh and fish from apt |
| forced | ubuntu-latest, macos-latest | the bash, zsh, and fish suites with every export forced to `--async` and `async_timeout = "60s"` ([suite/forced-async.sh](suite/forced-async.sh)) |
| probes | ubuntu-latest, macos-latest | background loads without a terminal, snapshot only ([suite/probes.sh](suite/probes.sh)) |

[direnv-async-stress.yml](.github/workflows/direnv-async-stress.yml) runs
only when its own files change.  It runs the plain bash and zsh suites 40
times each next to `make dist` ([suite/stress.sh](suite/stress.sh)).

## Outcome

| run | commit | result |
| --- | --- | --- |
| [47006114889](https://github.com/yzhou216/runner-sandbox/actions/runs/47006114889) | 23bc6f8 | all of nix, cross, and race pass for both sources |
| [47008983284](https://github.com/yzhou216/runner-sandbox/actions/runs/47008983284) | 3cd2cd7 | forced suites pass; on Darwin, fish reached only 9 workers (fixed in the harness); last job cancelled by the next push |
| [47010781958](https://github.com/yzhou216/runner-sandbox/actions/runs/47010781958) | 4efdad6 | test-zsh of the snapshot on x86_64-linux failed in process-fork (flaky, see below); probes fail; Darwin jobs cancelled by the next push |
| [47013668147](https://github.com/yzhou216/runner-sandbox/actions/runs/47013668147) | 3cd37fd | everything passes except the nested-shell probes |
| [47013668497](https://github.com/yzhou216/runner-sandbox/actions/runs/47013668497) | 3cd37fd | stress with busy loops: no failure in 26 runs per source |
| [47043094641](https://github.com/yzhou216/runner-sandbox/actions/runs/47043094641) | cc48932 | stress next to `make dist`: process-fork failed in 12 of 40 runs for upstream and 1 of 40 for the snapshot, all in zsh |
| [47044384594](https://github.com/yzhou216/runner-sandbox/actions/runs/47044384594) | e94768c | final: everything passes except the nested-shell probes |

- Nix: all 12 checks on x86_64-linux and all 11 on aarch64-darwin pass for
  both sources, golangci-lint with 0 issues.
- Cross: vet and build pass on all 10 targets for both sources.  solaris,
  illumos, aix, windows, and plan9 compile `async_other.go`; the others
  compile `async_unix.go`.
- go test -race: 64 tests pass for both sources, with no data race.  No
  test covers the new code.
- Forced --async: all suites pass on both runners.  The snapshot ran 42, 39,
  and 19 workers in the bash, zsh, and fish suites, left no job directory
  or worker behind, and upstream ran none, as it ignores the flag.
- Probes: 27 checks pass and 5 fail on both runners.  A shell started while
  its parent loads inherits `DIRENV_LOADING` and takes over the parent's
  job: it either applies and removes it, or, in another directory, cancels
  it and kills the parent's worker.  The parent then loads again.
- The process-fork test fails when `direnv export` takes over a second,
  which a busy runner causes for upstream as well, so its failure in
  47010781958 is pre-existing.

## Testing a newer snapshot

```sh
suite/update-snapshot.sh /path/to/snapshot "direnv: snapshot <what changed>"
git push
scripts/follow.sh
```

`update-snapshot.sh` replaces `direnv/` and adds
`test/config/direnv/direnvrc`, which direnv's own `.gitignore` would leave
out.  The base job finds the upstream commit again, also after a rebase;
set `UPSTREAM_SHA` in the workflow to pin one.

## Final snapshot

The snapshot was then replaced by the final tree, which adds async tests to
the bash, zsh and fish suites and makes the hooks pass the shell's PID
(`--async=$$`, `--async=$fish_pid`), so that only the shell that started a
load cancels or removes it.  The probes now pass owners the same way.

- Run 47047676199 (commit `b5123e0`): every Nix check, `go test -race`, the
  extra cross builds, and the probes (including both inherited-shell cases)
  pass for the snapshot on ubuntu-latest and macos-latest.
- The forced `--async` job now fails for the snapshot, as expected: the new
  async test checks that an export without `--async` loads in the
  foreground, which the harness turns into `--async`.  The failed bash run
  then leaves `test/config/direnv/direnv.toml` with `async_timeout = "0s"`,
  which the fish run on ubuntu picks up.  The suites test async natively now,
  so this job has served its purpose.
- Run 47046186553 (commit `0989cf5`): same, except that the probes still
  called `--async` without an owner.
