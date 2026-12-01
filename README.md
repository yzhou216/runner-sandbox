<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# cinq r27: loops of the hang test before and after waiting on the gate

Run 46730704507 on ubuntu-latest and macos-latest, debug and release, with
`before` (d3810b9cc) and `after` (5cf2946a6).  The hang test failed in the
`before` tree on every job: 59 to 67 of 200 with every core busy on GNU/Linux,
2 to 3 of 200 on Darwin, 0 of 200 on idle GNU/Linux.  The `after` tree failed
none of the loops of the hang test, of lifecycle and late, serial or parallel.
Failures left in `after`: one parallel run of the whole suite on GNU/Linux
(routing, `a_run_whose_only_device_reopens_keeps_the_sound_made_ready_for_its_next_go`),
and the file chooser test on Darwin in both trees.
