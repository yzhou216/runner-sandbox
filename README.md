<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# A fresh branch restores a cache that warm-cache.yml saved on master

- `warm-cache.yml` on master (f054e07), dispatched with this branch as `ref`,
  saved `cachecheck-ubuntu-latest-2026-11-29` under `refs/heads/master`
  (run 46244407463).
- The first push run of this branch, which had saved no cache of its own,
  restored it by the prefix `cachecheck-ubuntu-latest-` and read the stamp
  written by the warming run (run 46244451531, `ubuntu-latest`).
- GitHub showed that run under the name `cinq checks`, which another branch's
  `.github/workflows/check.yml` declares: a workflow's displayed name follows
  its path, so give each session's workflow file a distinct name.
- `templates/session.yml` from the skill, copied as
  `.github/workflows/runner-sandbox-template.yml`, passed on `ubuntu-latest`,
  `macos-latest`, and `windows-latest` under its own name (run 46253024725).
