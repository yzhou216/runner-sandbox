<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: website preview of site-rust (MutopiaProject#1233) at d58185f03 with the MIDI player, built on master's shards and served through a Cloudflare quick tunnel

Run 51180764840 of
[mutopia-midi-preview.yml](.github/workflows/mutopia-midi-preview.yml)
served the whole Mutopia Project website from an `ubuntu-latest` runner
at
<https://jewel-refurbished-accent-replies.trycloudflare.com/piece/BachJS/BWV776/bach-invention-05/>
from 22:02 UTC on 2026-12-22 to about 02:02 UTC on 2026-12-23.

The job checks out site-rust of MutopiaProject/MutopiaProject at
d58185f03 and applies `mutopia-midi.patch`, the unpushed commit that adds
the play buttons of the MIDI files (GPL-3.0-or-later, as the project).
It downloads the 16 `shard-*` artifacts of run 51040308238, the Pages run
of master e47a25fe0, the base of site-rust, and runs `make unpack`.  The
branch changes no piece, so `make site` engraved nothing.

## Results

- From the start of the job to the preview: 2 minutes 24 seconds.
  `make unpack` took 35 seconds and `make site` 1 minute 23 seconds,
  including the build of the WebAssembly module.
- 1618 English piece pages have a play button.
- Through the tunnel, `/`, the English and Chinese pages of
  `BachJS/BWV776/bach-invention-05`, its MIDI file (as `audio/mid`),
  `js/mutopia_bg.wasm` (234161 bytes, as `application/wasm`), and
  `audio/GeneralUser-GS.sf2` (32319396 bytes) returned 200.
- LibreWolf 162 under geckodriver pressed the play button of
  `piece/BachJS/BWV776/bach-invention-05/` and of
  `zh-cn/piece/MozartWA/KV183/Symphony25_1/` through the tunnel.  The
  SoundFont loaded in about 2.5 seconds with its progress bar, the player
  scheduled buffers 4096 frames apart about 1.45 seconds ahead of the
  audio context, each synthesized in 1 to 4 milliseconds, and Stop
  scheduled no further buffer.
