<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# runner-sandbox: the recipes of the 2026-11-29 skill update, run as written

This branch carries a draft of the skill (platform notes in `platforms/`,
`scripts/follow.sh`, `scripts/sessions.sh`, and `warm-cache.yml`) and runs its
new recipes in `.github/workflows/recipes.yml`.  The test scripts in `tests/`
hold the blocks of `platforms/linux.md` verbatim.

| Job | Runner | Outcome |
| --- | --- | --- |
| Wayland block: headless sway, `swaymsg`, `grim`, `wf-recorder -D`, `wtype -s 300` | ubuntu-latest (Ubuntu 26.04) | pass |
| Sound block: private PulseAudio, null sink, ALSA `type pulse`, `parecord` | ubuntu-latest | pass, a 440 Hz tone recorded at -22 dB mean |
| FreeBSD `vmactions/freebsd-vm@v1` with `envs`, and the VNET jail | ubuntu-latest, FreeBSD 15.1 amd64 | pass: loopback up, then unreachable |
| FreeBSD `sync: no`, rsync to `freebsd:/tmp/`, `shell: freebsd {0}` | ubuntu-latest, FreeBSD 15.1 amd64 | pass |
| `warm-cache.yml` steps, then `actions/cache@v6` restore by prefix | ubuntu-latest | pass |
| `concurrency` with `cancel-in-progress` | | a push cancelled the stale run |

Runs:

- 46234923439: failed, which found three faults that the draft then fixed:
  `timeout` ends `wf-recorder` with status 124, `scripts/follow.sh` left
  timestamps behind a byte order mark, and the restore check read
  `cache-matched-key` from `actions/cache`, which has only `cache-hit`.
- 46235126581: cancelled by the next push, as the concurrency block asks.
- 46235138075: every job passed.

`scripts/follow.sh` waited for these runs and printed the failed logs;
`scripts/sessions.sh` listed the branches in about 4 seconds.

What was not run here: the warm cache restored from the default branch on a
fresh branch, which needs `warm-cache.yml` on the default branch first, and
the Darwin and Windows notes, which come from earlier sessions.
