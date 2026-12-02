#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Prints from the output of record.sh in OUT the latency from each OSC /go to
# the onset of its sound on both sinks, and the memory, threads, and file
# descriptors of cinq.  An onset is the first sample above -35 dB after at
# least 0.4 s of silence, as ffmpeg's silencedetect puts it.  The wall time of
# a recording's start is that of its end less its length, which is exact to a
# constant that is the same for every GO and every tree (the recorder stops a
# few ms to tens of ms after the time written); the differences between trees
# are what to read, and the absolute figure holds that constant.
#
# Usage: analyze.sh OUT, with ffmpeg, ffprobe, and gawk on PATH
set -euo pipefail
out=$1
onsets() {
  ffmpeg -nostdin -hide_banner -nostats -i "$1" -af "pan=mono|c0=c0,silencedetect=n=-35dB:d=0.4" -f null - 2>&1 |
    gawk '/silence_end/ { for (i = 1; i <= NF; i++) if ($i == "silence_end:") print $(i + 1) }'
}
length() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1"; }
dir=$(mktemp -d)
onsets "$out/house.wav" > "$dir/h"
onsets "$out/booth.wav" > "$dir/b"
lh=$(length "$out/house.wav") lb=$(length "$out/booth.wav")
cp "$dir/h" "$out/onsets-house.txt"
cp "$dir/b" "$out/onsets-booth.txt"
echo "recordings: House $lh s, Booth $lb s"
gawk -v lh="$lh" -v lb="$lb" -v stopfile="$out/stop.txt" -v gofile="$out/go.txt" -v startfile="$out/start.txt" '
  function median(a, n,    i, j, t, c) {
    for (i = 1; i <= n; i++) c[i] = a[i]
    for (i = 2; i <= n; i++) { t = c[i]; for (j = i - 1; j >= 1 && c[j] > t; j--) c[j + 1] = c[j]; c[j + 1] = t }
    return n % 2 ? c[(n + 1) / 2] : (c[n / 2] + c[n / 2 + 1]) / 2
  }
  function worst(a, n,    i, m) { m = a[1]; for (i = 2; i <= n; i++) if (a[i] > m) m = a[i]; return m }
  function best(a, n,    i, m) { m = a[1]; for (i = 2; i <= n; i++) if (a[i] < m) m = a[i]; return m }
  FILENAME == ARGV[1] { h[++nh] = $1; next }
  { b[++nb] = $1 }
  END {
    while ((getline line < stopfile) > 0) { split(line, f, "\t"); stops[++ns] = f[2] }
    while ((getline line < gofile) > 0) { split(line, f, "\t"); if (f[1] ~ /^[0-9]+$/) go[f[1]] = f[2] }
    while ((getline line < startfile) > 0) { split(line, f, /[ \t]/); st[f[1]] = f[2] }
    printf "onsets: %d on House, %d on Booth\n", nh, nb
    ncal = 8
    for (i = 1; i <= ncal; i++) d[i] = (b[i] - h[i]) * 1000
    cal = median(d, ncal)
    printf "calibration, Booth minus House: median %.2f ms\n", cal
    hs = stops[1] - lh; bs = stops[2] - lb
    printf "start of House recording, end anchored %.3f, launch anchored %.3f\n", hs, st["rec"]
    n = 0
    for (i = 1; i <= 50; i++) {
      hi = ncal + i
      if (!(hi in h) || !(hi in b)) { missing++; continue }
      n++
      lat_h[n] = (hs + h[hi] - go[i]) * 1000
      lat_b[n] = (hs + b[hi] - cal / 1000 - go[i]) * 1000
      diff[n] = (b[hi] - h[hi]) * 1000 - cal
      printf "GO %2d: House %.1f ms, Booth %.1f ms, Booth minus House %+.2f ms\n", i, lat_h[n], lat_b[n], diff[n]
    }
    printf "GOs heard: %d of 50\n", n
    if (n) {
      printf "latency House: median %.1f, best %.1f, worst %.1f ms\n", median(lat_h, n), best(lat_h, n), worst(lat_h, n)
      printf "latency Booth: median %.1f, best %.1f, worst %.1f ms\n", median(lat_b, n), best(lat_b, n), worst(lat_b, n)
      for (i = 1; i <= n; i++) ad[i] = diff[i] < 0 ? -diff[i] : diff[i]
      printf "Booth minus House: median %+.2f ms, largest absolute %.2f ms\n", median(diff, n), worst(ad, n)
    }
  }' "$dir/h" "$dir/b"
echo "---- cinq process"
gawk -F'\t' -v startfile="$out/start.txt" '
  function median(a, n,    i, j, t, c) {
    for (i = 1; i <= n; i++) c[i] = a[i]
    for (i = 2; i <= n; i++) { t = c[i]; for (j = i - 1; j >= 1 && c[j] > t; j--) c[j + 1] = c[j]; c[j + 1] = t }
    return n % 2 ? c[(n + 1) / 2] : (c[n / 2] + c[n / 2 + 1]) / 2
  }
  function maxof(a, n,    i, m) { m = a[1]; for (i = 2; i <= n; i++) if (a[i] > m) m = a[i]; return m }
  { k = $1; n[k]++; r[k, n[k]] = $3; t[k, n[k]] = $5; f[k, n[k]] = $6; hwm[k] = $4 }
  END {
    split("idle go play", kinds, " ")
    for (q = 1; q <= 3; q++) {
      k = kinds[q]
      if (!n[k]) continue
      for (i = 1; i <= n[k]; i++) { rr[i] = r[k, i]; tt[i] = t[k, i]; ff[i] = f[k, i] }
      printf "%s (%d samples): RSS median %.0f max %.0f MB, threads median %.0f max %.0f, fds median %.0f max %.0f, peak RSS so far %.0f MB\n", k, n[k], median(rr, n[k]) / 1024, maxof(rr, n[k]) / 1024, median(tt, n[k]), maxof(tt, n[k]), median(ff, n[k]), maxof(ff, n[k]), hwm[k] / 1024
    }
    while ((getline line < startfile) > 0) { split(line, p, /[ \t]/); s[p[1]] = p[2] }
    printf "start of cinq to its window: %.2f s\n", s["window"] - s["start"]
  }' "$out/samples.tsv"
