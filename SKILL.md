---
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
name: runner-sandbox
description: Test on GitHub-hosted runners (GNU/Linux, Windows, and Darwin, on amd64 and aarch64), RISE RISC-V runners, and FreeBSD virtual machines through a public sandbox repository, one branch per session.  Use it whenever work needs an operating system or architecture the local machine lacks, such as building or testing on Windows, Darwin, FreeBSD, aarch64, or riscv64, reproducing a bug reported on another platform, checking a release or package before publishing, or taking screenshots, videos, or sound recordings of a program on another desktop.  Use it also to show a website build at a temporary public URL, such as a preview of a site before a pull request that changes it is merged, when GitHub Pages cannot serve it.  Use it also, even if the user does not name the sandbox, when a long build or test run would slow a machine with little to spare, such as a laptop, or one already busy with other work, and when several tests should run at once, each in a clean environment of its own.  Skip it for work that finishes locally in a couple of minutes.
---

# runner-sandbox

This repository is a throwaway sandbox for testing on GitHub-hosted runners.
Its default branch holds these instructions, platform notes in `platforms/`,
helper scripts in `scripts/`, starting workflows in `templates/`, and two
workflows: one warms caches, the other reviews pull requests.  Each session
works on its own branch, which stays as the record of what was tested and as
an example for later sessions.

## When to use it

Use the sandbox when work needs a platform the local machine lacks, and also
when the local machine could do the work but should not:

- A laptop or another machine with little to spare slows down for everything
  else while a long build or test suite runs on it.
- A powerful machine may already be busy, and a build that takes every core
  leaves the user waiting on their own computer.
- Tests that must not affect each other, such as builds against different
  dependency versions or installs that change the system, each get a fresh
  runner.  Jobs run in parallel up to the account's limit on concurrent jobs,
  so a matrix of a dozen jobs takes about as long as its slowest job, and the
  agent waits once instead of a dozen times.

Skip the sandbox for work that finishes locally in a couple of minutes, such
as a short script or a small test run.  A session adds a clone, a push, a wait
for a runner, and often a cold cache, which together take longer than that
work.

## Rules

- The repository must stay public, which keeps standard runners free.
  Everything pushed, logged, uploaded, or served is public, so it must hold
  no secrets.
- Use standard runners or RISE's RISC-V runners.  Larger runners are billed
  even for public repositories.
- Never commit to the default branch, merge into it, or touch another
  session's branch.  Every user of the skill pulls the default branch, and
  other sessions' branches are their only record.
- License your files under `0BSD OR CC0-1.0`, with SPDX headers like this
  repository's.  Files taken from a project keep its license.

## Session

Run every `gh` command with `-R "$repo"`, where `repo` is the sandbox as
`owner/name`; in a clone of a fork, `gh` otherwise targets the parent.  Use
the sandbox your user names, else `RUNNER_SANDBOX_REPO`, else `runner-sandbox`
in your user's account, as the scripts do:

```sh
repo=${RUNNER_SANDBOX_REPO:-$(gh api user -q .login)/runner-sandbox}
gh repo view "$repo" --json visibility -q .visibility
export RUNNER_SANDBOX_REPO=$repo
```

If that does not print `PUBLIC`, stop and ask your user for a sandbox; do not
create or change one.  The export makes the scripts use the same sandbox,
including one your user named.

1. Clone the default branch into a fresh directory and create a branch named
   `<project>/<YYYY-MM-DD>-<topic>`, with the date in UTC:

   ```sh
   dir=$(mktemp -d)/runner-sandbox
   gh repo clone "$repo" "$dir" -- --depth 1
   cd "$dir" && git switch -c "myproject/$(date -u +%F)-darwin-build"
   ```

2. Find an earlier session that did something similar, and start from its
   workflow and scripts.  `scripts/sessions.sh` lists session branches,
   newest first, with the first heading of each `README.md`; given words, it
   keeps the branches whose name or `README.md` holds all of them.  Copy files
   from a branch with:

   ```sh
   scripts/sessions.sh freebsd test
   git fetch --depth 1 origin <branch>
   git checkout FETCH_HEAD -- .github/workflows/<file> <other paths>
   ```

3. Add what to test (see [Getting the project in](#getting-the-project-in))
   and one workflow that runs `on: push`; `workflow_dispatch` and `schedule`
   trigger only on the default branch.  Start from an earlier session's
   workflow or from `templates/session.yml`, which already follows
   [Workflows](#workflows), and give the file and its `name` your project and
   topic, as in `.github/workflows/myproject-darwin-build.yml`: GitHub can show
   a run under the name another branch gave a workflow at the same path, so a
   common name such as `check.yml` shows another session's.  Check the
   workflow with `actionlint` (`nix run nixpkgs#actionlint` on Nix) before
   pushing.  A run that fails at once with a workflow file issue has a syntax
   error, such as an unquoted colon and space in a one-line `run`.

4. Commit, push, and follow the commit's runs:

   ```sh
   git push -u origin HEAD
   scripts/follow.sh
   ```

   GitHub refuses a push over HTTPS that adds or changes a workflow unless the
   token has the `workflow` scope; `gh auth refresh --scopes workflow` adds
   it, and a push over SSH needs none.

   `scripts/follow.sh [commit]` checks every `EVERY` seconds (default 60) for
   up to `WAIT` seconds (default 540, under a ten-minute command limit).  It
   exits 0 when every run succeeded, 1 after printing the end of each failed
   log, or 3 while runs are still going; run it again to keep waiting.
   `gh run download <run> -R "$repo" -D <dir>` fetches the artifacts.  Wait
   in the foreground: a background watcher can outlive the agent's turn, which
   then ends with nothing reported.  Avoid `gh run watch` without `-i 30` or
   more: it polls every 3 seconds, and all sessions of one account share 5000
   API requests an hour.  `gh api rate_limit` shows what is left, for free.

5. Fix and push to the same branch until the results are clear.  Runners
   sometimes fail on their own, such as an installer whose service will not
   start or a damaged copy into a virtual machine, so rerun a failed job once
   with `gh run rerun <run> -R "$repo" --failed` before blaming the project.

6. Finish with a `README.md` whose first heading says in one line what was
   tested, which `scripts/sessions.sh` shows, and that records the runners and
   the outcome with run IDs.  Commit it with `[skip ci]` in the message so the
   push starts no runs, then push and leave the branch.

If commits land on the default branch by mistake, push them to the session
branch and reset the default branch to the last commit before them:

```sh
git push origin HEAD:refs/heads/<session-branch>
git push --force-with-lease origin <last-clean-commit>:<default-branch>
```

## Getting the project in

- Commits pushed to a public repository need no copy: clone the project at
  the full SHA in the job, or build a flake with
  `nix build github:<owner>/<repo>/<sha>#<package>`.
- Unpushed commits go in as a snapshot of their tree in a directory of the
  session branch.  Only the root's `.github/workflows` runs, so the project's
  workflows stay idle, and a flake there builds with `nix build ./<name>`:

  ```sh
  git rm -rq --ignore-unmatch <name> && mkdir <name>
  git -C <project> archive HEAD | tar -x -C <name>
  git add -A <name>
  git commit -m "<name>: $(git -C <project> log -1 --format='%h %s')"
  ```

- To reuse what an earlier run built, `actions/download-artifact` with
  `run-id: <run>` and `github-token: ${{ secrets.GITHUB_TOKEN }}` fetches its
  artifacts, given `permissions: actions: read`.  Adding
  `repository: <owner>/<name>` fetches them from a run of another public
  repository, such as the project's own CI.

## Workflows

- Set `defaults.run.shell: bash` so every step runs Bash with `pipefail`, Git
  Bash on Windows included.  Otherwise Windows steps run PowerShell, and the
  rest run `bash -e` without `pipefail`, so `cmd | tail` reports the status of
  `tail`.
- Use `strategy.fail-fast: false` in matrices so one failing job does not
  cancel the rest.
- Let a push cancel the branch's stale runs, which frees runners for every
  session of the account:

  ```yaml
  concurrency:
    group: ${{ github.workflow }}-${{ github.ref }}
    cancel-in-progress: true
  ```

- Make each check fail its step when it finds a problem, and keep the
  evidence: write logs to files, run long scripts with `bash -x`, and upload
  them in a step with `if: always()`.  A step ending in `|| true` is green
  whatever happened, so its run proves nothing until someone reads the
  artifacts.
- To learn what a change broke, test the versions before and after it in one
  run, such as a matrix over the commit.  Runner images change weekly, so a
  result that differs from an earlier session's but matches for both
  versions comes from the runner.
- Tar directories before uploading them with `actions/upload-artifact`, which
  drops file modes.  Artifacts uploaded with `archive: false` cannot be
  fetched with `gh run download`; use
  `gh api "repos/$repo/actions/artifacts/<id>/zip" > <file>`.
- `cachix/install-nix-action` installs Nix on GNU/Linux and Darwin runners;
  give it `github_access_token: ${{ secrets.GITHUB_TOKEN }}` so that fetching
  flakes from GitHub does not hit the limit for anonymous API requests.  If a
  build needs more disk than a GNU/Linux runner has free, run
  `wimpysworld/nothing-but-nix` first; otherwise skip it to save time.

## Caches

A run restores only caches saved on its own branch or the default branch, so
each session branch's first run starts cold: 12 to 16 minutes for one Rust
project, against about 2 once warm.  `warm-cache.yml` runs on the default
branch, so its caches warm the first run of every later branch.  It checks
out a session branch, runs commands from it, and saves the given paths:

```sh
gh workflow run warm-cache.yml -R "$repo" -f ref=<session-branch> \
  -f runner=ubuntu-latest -f key=myproject-ubuntu-latest-$(date -u +%F) \
  -f path=$'~/.cargo/registry\n~/.cargo/git\nmyproject/target' \
  -f run='cd myproject && cargo test --no-run'
```

Session workflows then restore the newest cache with that prefix and save
their own for the branch's later runs:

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
  date, and restore by prefix.  Put the runner label in the key: a cache's
  version comes from its paths, not the runner's architecture, so a restore
  by prefix can take a cache made on either.
- The sandbox holds 10 GB of caches in all and drops those unused for a week,
  then the oldest beyond that size, so cache what is slow to make, such as
  compiled dependencies, rather than whole build trees.

## Improving this skill

If a session finds a trick that later sessions would need, such as a runner
quirk and its workaround, propose it for this skill.  With your user's
approval, open a pull request against
[yzhou216/runner-sandbox](https://github.com/yzhou216/runner-sandbox) that
changes only the skill's files (`SKILL.md`, `platforms/`, `scripts/`, and
`templates/`)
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
its copy of the list as unknown.  The
[runner-images](https://github.com/actions/runner-images) repository says
what each label runs, such as the release behind a `-latest` label.

All sessions of one account share its limit on concurrent jobs, so a session
that queues hundreds of runs delays the others for hours.  Cancel your own
superseded runs with `gh run cancel`, never another session's.  Darwin jobs
have waited about half an hour for a runner; allow for that in any timeout.

For riscv64, the [RISE RISC-V runners](https://riscv-runners.riseproject.dev/)
are free once their GitHub App is installed on the sandbox.  Choose a label
marked generally available in their
[list of labels](https://riscv-runners.riseproject.dev/docs/getting-started/labels#labels).
A runner takes about two minutes to start a job; one still queued after
several minutes likely means the app is missing or the label is wrong, so
cancel the run and tell your user.  List the label in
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
video into one image per second.  On Windows and Darwin, a covered window
shows black or stale in captures, so place windows side by side.  Each
platform's notes show how to capture its desktop.

## Web previews

A job can serve a static website at a temporary public URL, so that your
user can look at a build before it is published and you can fetch its pages.
Start from `templates/web-preview.yml` rather than an earlier session's
workflow; earlier preview sessions show what to put in its first steps.  It
serves `site/` with static-web-server, a Rust program that comes as one
binary in its GitHub releases, and opens a Cloudflare quick tunnel to it,
which needs no account and gets a random `https://<words>.trycloudflare.com`
host.  The job uploads the URL, with the logs so far, as the artifact
`preview-url`, then stays up for `MINUTES` minutes.  After pushing, print the
URL with:

```sh
scripts/preview-url.sh
```

Like `scripts/follow.sh`, it checks every `EVERY` seconds (default 20) for up
to `WAIT` seconds (default 540) and exits 3 while the preview is still
starting.  In two sessions the URL worked about 30 seconds and 2 minutes
after the job started.

- Put the site in `site/` under the base path it was built for, with an
  `index.html` at the top, which the job checks.  A site built for
  `https://<owner>.github.io/<repo>/` links to `/<repo>/`, so it goes in
  `site/<repo>/`, and `site/index.html` redirects there.  A site whose first
  page has another name gets a redirect to it the same way.
- While the job runs, the URL comes only as an artifact: the API answers 404
  for the job's log until the job ends, and a `::notice` annotation with the
  URL was still missing 12 minutes after its step ended.
- A push to the branch without `[skip ci]` cancels the preview, through the
  workflow's `concurrency`.  Finish the session while the preview is up:
  record the URL in `README.md` with the time it stops working, and give your
  user the URL and `gh run cancel <run> --repo "$repo"` to stop it sooner.
- Cloudflare refuses some quick tunnels with 429 "Tunnelstore request
  failed", and cloudflared then exits.  Run 49328791845 got its tunnel on the
  third attempt, so the template tries up to five times.
- Quick tunnels are meant for testing, and GitHub's terms allow Actions for
  testing a project, not for hosting it, so keep a preview up only as long as
  someone needs it.
- Session `runner-sandbox/2026-12-14-rust-servers` measured nine Rust static
  servers on `ubuntu-latest`.  static-web-server passed every check and was
  the fastest of those that did, at 45,000 to 117,000 requests a second for a
  small page, depending on the runner's CPU.  miniserve, dufs, and
  simple-http-server answer each request on a kept-alive connection about
  41 ms late.  Through the quick tunnel every server delivered about
  100 MB/s, so the server makes no difference there.  miniserve lists
  directories without an `index.html`, which suits build outputs that are
  not a website.
- Session `runner-sandbox/2026-12-14-static-servers` tried other languages.
  Python's `http.server` needs no download.  Hunchentoot (Common Lisp) and
  the `warp` of wai-app-static (Haskell) come from Nixpkgs, took 19 and 62
  seconds to set up, and each needed a workaround.
- GitHub Pages in a repository of your user's account may be unreachable.
  When the account's own site, `<user>.github.io`, has a custom domain, GitHub
  redirects every Pages site of the account to that domain, and the server
  behind it may not have them.  Pages in an organization's repository keep
  their `<org>.github.io` address.

## Platforms

Read the notes for each platform a session uses:

- [GNU/Linux](platforms/linux.md): X11, Wayland, sound, and containers
- [Darwin](platforms/darwin.md): SIP, Bash 3.2, privacy permissions,
  prompts, driving the GUI, desktops and shortcuts, and recording
- [Windows](platforms/windows.md): line endings, Git Bash, prompts, drawing
  without a GPU, and recording
- [FreeBSD](platforms/freebsd.md): virtual machines, damaged copies, and jails
  without a network
- [RISC-V](platforms/riscv.md): what RISE runners have and lack
