<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# cinq: start offset of two audio devices of one cue, master f514b673e against 08db1ad98

Runner `ubuntu-latest`, final run 46715612890 (success; 2 runs per tree).
Earlier runs on this branch: 46624307260, 46627778556, 46630315321,
46657255505, 46664602240 (same method, older script bugs; 46664602240 is also
valid for the two-sink numbers).  `routetest` run 46663055406 checked the ALSA
route devices.

Trees: `old` is `github:yzhou216/cinq/f514b673e`, `new` is the snapshot
`cinq-new/` of 08db1ad98.  Each job builds one tree with Nix and plays it
headless (sway, `iced` tiny-skia) against a PulseAudio server of its own with
null sinks, 48 kHz.  The show (`audiosync/make-show.sh`) has outputs House
(`alsa:house`) and Booth (`alsa:booth`), 20 cues that play a 20 ms 3 kHz
burst on both, and a 21st cue, a one-second click train, on House alone.
GO is the OSC `/go` over UDP (`osc_listen`), 20 times 3 s apart.  Then the
send to Booth of the train cue is typed into the Levels tab while it plays,
which makes Booth join late.

Mode `sinks` (the result): House and Booth are two null sinks recorded at
once by two `parecord`; eight calibration clicks sent to both sinks first
give the offset between the two recordings, and its spread (0.1 to 0.5 ms,
once 3.4 ms) is the noise of the method.  Onsets are the first sample above
-35 dB (`ffmpeg silencedetect`), found by `audiosync/analyze.sh`.

Mode `channels` (a cross-check, not calibrated): both devices are ALSA
`route` PCMs onto the left and right channel of one null sink, recorded by one
`parecord`.  Its calibration clicks failed (`aplay` on a pulse device drains
for 30 s), so only raw offsets count.

## Result

| | old (f514b673e) | new (08db1ad98) |
|---|---|---|
| GO, 40 GOs of 2 runs, Booth minus House, median | -0.02 ms | +0.27 ms |
| GO, largest | 10.65 ms (2 GOs over 5 ms) | 10.23 ms (1 GO over 5 ms) |
| late join, first and every later click | +18.9, +34.5 ms (run 46664602240: +29.5) | +10.9, +11.1 ms (46664602240: +10.8) |

- Offsets come in steps of one sink block, 10.56 ms; the GO outliers are one
  block and equal in both trees.
- The channel mode shows House 10.56 ms behind Booth in all 20 GOs of every
  run of both trees (a property of the chain), and the late join 6.4 and
  21.5 ms (old) against 0.1 and 0.1 ms (new) on top of that, which is
  +17 and +32 ms against +10.6 ms, as the sink mode says.
