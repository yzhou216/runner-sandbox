#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Finds the onsets of the clicks in the recordings of record.sh in OUT and
# prints the offset between House and Booth for each GO and for the clicks of
# the late join.  An onset is the first sample above -35 dB after at least
# 0.4 s of silence, as ffmpeg's silencedetect puts it.
#
# Usage: analyze.sh OUT, with ffmpeg and gawk on PATH
set -euo pipefail
out=$1
# Prints the onsets in seconds of channel CH (0 or 1) of the recording FILE, one to a line
onsets() {
  ffmpeg -nostdin -hide_banner -nostats -i "$1" -af "pan=mono|c0=c$2,silencedetect=n=-35dB:d=0.4" -f null - 2>&1 |
    gawk '/silence_end/ { for (i = 1; i <= NF; i++) if ($i == "silence_end:") print $(i + 1) }'
}
# Prints the report for the onsets H and B (files of one number a line) of one mode
# CAL is the number of calibration clicks at the start of both files
report() {
  gawk -v mode="$1" -v ncal="$4" '
    function median(a, n,    i, j, t, c) {
      for (i = 1; i <= n; i++) c[i] = a[i]
      for (i = 2; i <= n; i++) { t = c[i]; for (j = i - 1; j >= 1 && c[j] > t; j--) c[j + 1] = c[j]; c[j + 1] = t }
      return n % 2 ? c[(n + 1) / 2] : (c[n / 2] + c[n / 2 + 1]) / 2
    }
    FNR == NR { h[++nh] = $1; next }
    { b[++nb] = $1 }
    END {
      printf "%s: %d onsets on House, %d on Booth\n", mode, nh, nb
      cal = 0
      if (ncal > 0) {
        for (i = 1; i <= ncal; i++) { d[i] = (b[i] - h[i]) * 1000 }
        cal = median(d, ncal)
        mx = 0; for (i = 1; i <= ncal; i++) { e = d[i] - cal; if (e < 0) e = -e; if (e > mx) mx = e }
        printf "  calibration clicks, Booth minus House (ms):"; for (i = 1; i <= ncal; i++) printf " %.2f", d[i]; printf "\n"
        printf "  recorder offset (median) %.2f ms, spread around it at most %.2f ms\n", cal, mx
      }
      n = 0
      for (i = 1; i <= 12; i++) {
        hi = ncal + i
        if (hi in h && hi in b) { g[++n] = (b[hi] - h[hi]) * 1000 - cal; printf "  GO %2d: Booth minus House %+.2f ms\n", i, g[n] }
      }
      if (n) {
        m = 0; for (i = 1; i <= n; i++) { e = g[i]; if (e < 0) e = -e; if (e > m) m = e }
        for (i = 1; i <= n; i++) s[i] = g[i]
        printf "  GOs: n=%d, median %+.2f ms, largest absolute %.2f ms\n", n, median(s, n), m
      }
      # Clicks of the train: House ones are the onsets from the 13th GO on that follow each other
      # one second apart; every Booth onset within half a second of one, in House time, is a join click
      nt = 0
      for (j = ncal + 13; j <= nh; j++) if (j == ncal + 13 || (h[j] - h[j - 1] > 0.95 && h[j] - h[j - 1] < 1.05)) tr[++nt] = h[j]; else break
      k = 0
      for (i = ncal + 13; i <= nb; i++) {
        bt = b[i] - cal / 1000
        best = ""
        for (j = 1; j <= nt; j++) { e = bt - tr[j]; if (best == "" || (e < 0 ? -e : e) < (best < 0 ? -best : best)) best = e }
        if (best != "" && best > -0.5 && best < 0.5) { t[++k] = best * 1000; printf "  train click %d on Booth at %.3f s: Booth minus House %+.2f ms\n", k, b[i], t[k] }
      }
      if (k) {
        m = 0; for (i = 1; i <= k; i++) { e = t[i]; if (e < 0) e = -e; if (e > m) m = e }
        printf "  late join: first click %+.2f ms, median of %d clicks %+.2f ms, largest absolute %.2f ms\n", t[1], k, median(t, k), m
      }
    }' "$2" "$3"
}
dir=$(mktemp -d)
onsets "$out/sinks-house.wav" 0 > "$dir/sh"
onsets "$out/sinks-booth.wav" 0 > "$dir/sb"
onsets "$out/channels-mix.wav" 0 > "$dir/ch"
onsets "$out/channels-mix.wav" 1 > "$dir/cb"
cp "$dir"/s? "$dir"/c? "$out/" 2> /dev/null || true
report "two sinks, two recorders" "$dir/sh" "$dir/sb" 8
report "one sink, House left and Booth right, through remap sinks" "$dir/ch" "$dir/cb" 0
