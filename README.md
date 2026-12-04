<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# cinq devamp tests looped on Darwin and Windows, idle and under load

Run 47356581238 on macos-latest and windows-latest, for the snapshot with
the devamp rig that waits on a counting decoder (cinq) and the one before
it (cinq-old).  The fixed tree: Darwin 0 failures in every loop; Windows 0
of 15 runs of back::audio and 0 of 50 of devamping idle, 0 of 50 of
devamping with three busy loops a core.  The old tree on Windows under that
load failed 50 of 50, with the drift of the reported failure (0.125 against
0.06).  Under that load other audio tests (voice::clock, cutting, late,
several, retry, lifecycle) fail in both trees, which this session leaves.
