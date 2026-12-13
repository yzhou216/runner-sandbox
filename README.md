<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs django time zone tests on aarch64-darwin with sandbox = true

Nixpkgs `a39616e2c1c51a6ce9c7476f98004d7c4723dc06`, `macos-latest` runners.

- Master, `sandbox = true`: `python3Packages.django` (5.2.19) fails 8 tests
  (run 49073255050, artifact `results-fixed-true-ra`, file `master-m.tsv`);
  `python3Packages.django_6` (6.1.4) fails 7 (run 49104396851).
- Master, `sandbox = false`: `python3Packages.django` passes (run
  49073255050, shard `mf`).
- Probe (run 49103829109, `django/probe.py`): under the sandbox,
  `/usr/share/zoneinfo`, `/var/db/timezone`, `/etc/localtime` all give EPERM
  (`/usr/share/zoneinfo` is a symlink into `/var/db/timezone/zoneinfo`).
  `TZ=Europe/Vienna` gives UTC offset 0, also with `TZDIR` set; an absolute
  path or a POSIX TZ string gives 7200.  `__impureHostDeps` of
  `/var/db/timezone` is refused with `sandbox = true`.
- Fix (`django/fix.patch`): skip the tests that read libc local time, on Darwin
  only.  Run 49104396851: `django` fixed passes with `sandbox = true`
  (job 151049653358) and `sandbox = false` (job 151049653172).  Run
  49110248172: `django_6` fixed passes in both modes (jobs 151068095638 and 151068095427).  Master `django_6` with `sandbox = true` failed in run 49104396851 (7 tests).
