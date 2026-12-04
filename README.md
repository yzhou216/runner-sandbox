<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# cinq audio tests looped on Darwin and Windows under CPU load, module by module

Run 47441893882 on macos-latest and windows-latest, three busy loops a
core, for the snapshot of r30-steady (ab777886c): 20 runs each of the clock
(voice), cutting, late, several, retry, joining, lifecycle, leaving, and
devamping tests, and 8 runs each of all the audio tests together in three
jobs.  Every job passed.  The tree before it failed the clock, cutting, late,
lifecycle, retry, and several tests on Windows in every run.  Branch
`cinq/2026-12-04-r30-steady-diag` holds the diagnostic run that found the
retried device in the several tests.
