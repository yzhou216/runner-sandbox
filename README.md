<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# cinq edit lists: tests on Darwin and Windows, and picture and sound against ffmpeg

Snapshot of cinq commit 49d5167cb under `cinq/`, with sandbox-only proof tests
(`proof.rs` of the video track and of the audio module) and `proof.sh`.

Run 46915221812: macos-latest 2007 passed, windows-latest 1990 passed, 0
failed, 12 ignored each; ubuntu-latest made files with ffmpeg and compared.

| file | picture error before / after | sound error before / after |
| --- | --- | --- |
| plain encode (B-frames, AAC) | 0 / 0 | -23.220 ms / 0 |
| `-ss 2.5 -c copy` trim | -500 ms / 0 | -572.744 ms / 0 |

Errors are cinq's first picture or sound against ffmpeg's: the byte offset of
ffmpeg's first output picture, and the frame at which ffmpeg's decode, bit for
bit, starts within the whole decode of the sound.
