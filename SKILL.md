---
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
name: runner-sandbox
description: Run tests on GitHub-hosted runners (GNU/Linux, Windows, and Darwin, on amd64 and aarch64), RISE RISC-V runners, and FreeBSD virtual machines through a public sandbox repository, one branch per session.  Use when work needs an operating system or architecture the local machine lacks, such as testing a Darwin program from GNU/Linux.
---

# runner-sandbox

This repository is a throwaway sandbox for testing on GitHub-hosted runners.
Its default branch holds these instructions, notes for each platform in
`platforms/`, two scripts in `scripts/`, a workflow that warms caches, and a
workflow that reviews pull requests.  Every session works on a branch of its
own, which stays behind as the record of what was tested and as a worked
example for later sessions.

## Rules

- This repository must stay public, which keeps the standard runners free.
  Everything pushed, logged, or uploaded is public too, so it must contain no
  secrets.
- Use standard runners, or RISE's RISC-V runners.  Larger runners are billed
  even for public repositories.
- Never commit to the default branch, merge into it, or touch another
  session's branch.
- License files you write under `0BSD OR CC0-1.0`, with SPDX headers like the
  ones in this repository.  Files taken from a project keep its license.

## Session

Run every `gh` command with `-R "$repo"`, where `repo` is the sandbox as
`owner/name`.  In a clone of a fork, `gh` otherwise targets the parent
repository.  Use the sandbox your user names, or else `RUNNER_SANDBOX_REPO`,
or else the repository named `runner-sandbox` in your user's account; the
scripts choose it the same way:

```sh
repo=${RUNNER_SANDBOX_REPO:-$(gh api user -q .login)/runner-sandbox}
gh repo view "$repo" --json visibility -q .visibility
```

If that does not print `PUBLIC`, stop and ask your user for a sandbox rather
than creating or changing one.

1. Clone the default branch into a fresh directory and create a branch named
   `<project>/<YYYY-MM-DD>-<topic>`, always with the date in UTC:

   ```sh
   dir=$(mktemp -d)/runner-sandbox
   gh repo clone "$repo" "$dir" -- --depth 1
   cd "$dir" && git switch -c "myproject/$(date -u +%F)-darwin-build"
   ```

2. Look for an earlier session that did something alike, and start from its
   workflow and scripts.  `scripts/sessions.sh` lists the session branches,
   newest first, with the first heading of each `README.md`; given words, it
   keeps the branches whose name or `README.md` holds all of them.  Copy files
   from a branch with:

   ```sh
   scripts/sessions.sh freebsd test
   git fetch --depth 1 origin <branch>
   git checkout FETCH_HEAD -- .github/workflows/<file> <other paths>
   ```

3. Add what to test (see [Getting the project in](#getting-the-project-in))
   and one workflow in `.github/workflows/` that runs `on: push`;
   `workflow_dispatch` and `schedule` only trigger workflows on the default
   branch.  Follow [Workflows](#workflows), and check the workflow with
   `actionlint` (`nix run nixpkgs#actionlint` on Nix) before pushing.  A run
   that fails at once with a workflow file issue has a syntax error, such as an
   unquoted colon and space in a one-line `run`.

4. Commit, push, and follow the runs of that commit:

   ```sh
   git push -u origin HEAD
   scripts/follow.sh
   ```

   `scripts/follow.sh [commit]` asks every `EVERY` seconds (60 by default) for
   at most `WAIT` seconds (540 by default, within a command limit of ten
   minutes), then exits 0 when every run succeeded, 1 after printing the end
   of each failed run's log, or 3 while runs are still going; run it again to
   keep waiting.  `gh run download <run> -R "$repo" -D <dir>` fetches the
   artifacts.  Wait in the foreground: a watcher left in the background can
   outlive the agent's turn, which then ends with nothing reported.  Avoid
   `gh run watch` without `-i 30` or more: it asks every 3 seconds, and all
   sessions of one account share 5000 API requests an hour, which a few such
   watchers use up.  `gh api rate_limit` shows what is left and costs nothing.

5. Fix and push again on the same branch until the results are clear.
   Runners fail now and then for reasons of their own, such as an installer
   that cannot start its service or a damaged copy into a virtual machine, so
   rerun a failed job once with `gh run rerun <run> -R "$repo" --failed`
   before blaming the project.

6. Finish with a `README.md` whose first heading says in one line what was
   tested, which is what `scripts/sessions.sh` shows, and which records the
   runners and the outcome, with run IDs.  Commit it with `[skip ci]` in the
   message, so that pushing starts no runs, then push and leave the branch.

If commits land on the default branch by mistake, push them to the session
branch and restore the default branch to its last commit before them:

```sh
git push origin HEAD:refs/heads/<session-branch>
git push --force-with-lease origin <last-clean-commit>:<default-branch>
```

## Getting the project in

- A commit pushed to a public repository needs no copy: clone the project at
  its full SHA in the job, or build a flake with
  `nix build github:<owner>/<repo>/<sha>#<package>`.
- Commits pushed nowhere go in as a snapshot of their tree in a directory of
  the session branch.  The project's own workflows stay idle there, since only
  the root's `.github/workflows` runs, and a flake there builds with
  `nix build ./<name>`:

  ```sh
  git rm -rq --ignore-unmatch <name> && mkdir <name>
  git -C <project> archive HEAD | tar -x -C <name>
  git add -A <name>
  git commit -m "<name>: $(git -C <project> log -1 --format='%h %s')"
  ```

- What an earlier run built need not be built again:
  `actions/download-artifact` with `run-id: <run>` and
  `github-token: ${{ secrets.GITHUB_TOKEN }}` fetches its artifacts, given
  `permissions: actions: read`.

## Workflows

- Set `defaults.run.shell: bash` so every step runs Bash with `pipefail`, Git
  Bash on Windows included.  Otherwise Windows steps run PowerShell, and other
  steps run `bash -e` without `pipefail`, so `cmd | tail` reports the status
  of `tail`.
- Use `strategy.fail-fast: false` in matrices, so that a failing job does not
  cancel the rest of the matrix.
- Let a push cancel the runs of the branch that it makes stale, which frees
  runners for every session of the account:

  ```yaml
  concurrency:
    group: ${{ github.workflow }}-${{ github.ref }}
    cancel-in-progress: true
  ```

- Make each check fail its step when it finds a problem, and keep the
  evidence: write logs to files, run long scripts with `bash -x`, and upload
  them in a step with `if: always()`.  A step that ends in `|| true` is green
  whatever happened, and its run proves nothing until someone reads the
  artifacts.
- To learn what a change broke, test the versions before and after it in one
  run, such as in a matrix over the commit.  Runner images change from week
  to week, so a result that differs from an earlier session's but is the same
  for both versions comes from the runner.
- Tar directories before uploading them with `actions/upload-artifact`, which
  drops file modes.  Artifacts uploaded with `archive: false` cannot be
  fetched with `gh run download`; use
  `gh api "repos/$repo/actions/artifacts/<id>/zip" > <file>`.
- Nix installs with `cachix/install-nix-action` on GNU/Linux and Darwin
  runners.  If a build needs more disk space than a GitHub-hosted GNU/Linux
  runner has free, run `wimpysworld/nothing-but-nix` before it; otherwise skip
  it to save time.

## Caches

A run restores only caches saved on its own branch or on the default branch,
so the first run of every session branch starts cold.  For one Rust project,
a first run took 12 to 16 minutes and later runs on the same branch about 2.
The workflow `warm-cache.yml` runs on the default branch, so a cache it saves
warms the first run of every later branch.  It checks out a session branch,
runs commands from it, and saves the paths it is given:

```sh
gh workflow run warm-cache.yml -R "$repo" -f ref=<session-branch> \
  -f runner=ubuntu-latest -f key=myproject-ubuntu-latest-$(date -u +%F) \
  -f path=$'~/.cargo/registry\n~/.cargo/git\nmyproject/target' \
  -f run='cd myproject && cargo test --no-run'
```

Session workflows then restore the newest cache of that prefix, and save
their own for their branch's later runs:

```yaml
- uses: actions/cache@v6
  with:
    path: |
      ~/.cargo/registry
      ~/.cargo/git
      myproject/target
    key: myproject-ubuntu-latest-${{ github.sha }}
    restore-keys: myproject-ubuntu-latest-
```

- A cache restores only with the same `path` lines in the same order, so copy
  them from the warming command.
- A key cannot be saved twice, so give each warming its own key, such as the
  date, and restore by the prefix.  Put the runner label in the key: a
  cache's version comes from its paths, not from the runner's architecture,
  so a restore by prefix can take a cache of either.
- The sandbox holds 10 GB of caches in all, and drops those unused for a week
  and the oldest beyond that size, so cache what is slow to make, such as
  compiled dependencies, rather than whole build trees.

## Improving this skill

If a session finds a trick that later sessions would need, such as a runner
quirk and its workaround, propose it for this skill.  With your user's
approval, open a pull request against
[yzhou216/runner-sandbox](https://github.com/yzhou216/runner-sandbox) that
changes only the skill's files (`SKILL.md`, `platforms/`, and `scripts/`)
and cites the session branch and run IDs that show the trick.  After
finishing the session, branch from that repository's default branch:

```sh
upstream=yzhou216/runner-sandbox
git fetch --depth 1 "https://github.com/$upstream" master
git switch -c "runner-sandbox/$(date -u +%F)-<topic>" FETCH_HEAD
```

Edit and commit, then push the branch to the sandbox and open the pull
request:

```sh
git push -u origin HEAD
gh pr create -R "$upstream" --head "${repo%/*}:$(git branch --show-current)" \
  --title "runner-sandbox: <summary>" --body "<trick, session branch, run IDs>"
```

## Runners

Choose labels from GitHub's current list of
[standard runners for public repositories](https://docs.github.com/en/actions/reference/runners/github-hosted-runners#standard-github-hosted-runners-for-public-repositories),
which changes as images come and go; `actionlint` reports labels newer than
its copy of the list as unknown.  What a label runs, such as the release
behind a `-latest` label, is in the
[runner-images](https://github.com/actions/runner-images) repository.

All sessions of one account share its limit on jobs that run at once, so a
session that queues hundreds of runs delays the others for hours.  Cancel
your own superseded runs with `gh run cancel`, never another session's.
Darwin jobs have waited about half an hour for a runner, so allow for that in
any timeout that waits on one.

For riscv64, the [RISE RISC-V runners](https://riscv-runners.riseproject.dev/)
are free once their GitHub App is installed on the sandbox.  Choose a label
marked generally available in their
[list of labels](https://riscv-runners.riseproject.dev/docs/getting-started/labels#labels).
A runner has taken about two minutes to start a job; one still queued after
several minutes likely means the app is missing or the label is wrong, so
cancel the run with `gh run cancel` and tell your user.  List the label in
`.github/actionlint.yaml` for `actionlint` to accept it:

```yaml
self-hosted-runner:
  labels: [<label>]
```

For FreeBSD, run a virtual machine on a GNU/Linux runner, as
[platforms/freebsd.md](platforms/freebsd.md) shows.

## Screenshots and videos

Upload captures with `actions/upload-artifact` and view them after
`gh run download`; `ffmpeg -i video.mp4 -vf fps=1 frame-%02d.png` splits a
video into one image per second.  On Windows and Darwin, a window that
another covers shows black or stale in captures, so place windows side by
side.  Each platform's notes show how to capture its desktop.

## Platforms

Read the notes of each platform that a session uses:

- [GNU/Linux](platforms/linux.md): X11 and Wayland displays, sound, and
  containers
- [Darwin](platforms/darwin.md): SIP, privacy permissions and prompts,
  driving the GUI, and recording it
- [Windows](platforms/windows.md): line endings, Git Bash, prompts over the
  desktop, drawing without a GPU, and recording
- [FreeBSD](platforms/freebsd.md): virtual machines, damaged copies, and
  jails without a network
- [RISC-V](platforms/riscv.md): what RISE runners have and lack
