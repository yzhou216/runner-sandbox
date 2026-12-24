<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Contacts caused by the appearance code of DvorakSYMPH7 at 8a7c9b3 with LilyPond 2.26.0

Removal variants of the extra-offset, direction, X-offset, Y-offset,
and other placement code of DvorakA/O70/DvorakSYMPH7 at
DvorakSYMPH7-22-8a7c9b3 (MutopiaProject 8a7c9b3d1, same piece files as
853506d6c), engraved with the mutopia-fix-1186 workflow (LilyPond 2.26.0,
GNU/Linux amd64) and compared by nearest-head source with ncompare.py.
The patches are in `mutopia-fix-1186/patches/dv-*.patch`; variants.tsv
names each variant's state and parent.  The two horn \ff marks of the
fourth movement rest bar (M4 Corno_I_II.ly:336 and :703, M4
Corno_G_I_II.ly:241 and :510) are in no variant.

## Runs

- 51538360629 <https://github.com/yzhou216/runner-sandbox/actions/runs/51538360629>
  (branch mutopia/2026-12-24-fix-1186-dvorak, e0462360d): success.
  DvorakSYMPH7-0-3541cb1 (base) fails with a segmentation fault in the
  Pocket score; head 15635 contacts.  dv-eo (every extra-offset) ends
  731, adds 81; dv-dir (every direction command) ends 81, adds 156 and
  reflows; dv-xoff (every X-offset) ends 779, adds 1053 and reflows;
  dv-yoff (every Y-offset) ends 11, adds 34.
- 51544980518 <https://github.com/yzhou216/runner-sandbox/actions/runs/51544980518>
  (same branch, 3ebe4508a): success.  DvorakSYMPH7-6-5b064f3, the first
  state that builds in full, has 16037 contacts; head against it ends
  417 text contacts and adds 15 hairpin rows.  dv-eoP (99 extra-offset
  lines) ends 701, adds 28; dv-d1 to dv-d6, dv-x1 to dv-x4, and dv-y1
  to dv-y4 on dv-eoP: d1 2/0, d2 4/0, d3 4/4, d4 0/0, d5 4/0, d6 6/0,
  x1 71/76 (letter conductor 226 to 227 pages), x2 4/0, x3 0/0, x4
  2/14, y1 4/4, y2 to y4 0/0.
- 51551065874 <https://github.com/yzhou216/runner-sandbox/actions/runs/51551065874>
  (same branch, 5d8e99259): success.  Exploratory variants from head:
  dv-hs (force-hshift and stem direction tweaks) 133/128, dv-spos
  (staff-position) 158/232, dv-pos (positions) 204/86, dv-rot
  (rotation) 20/25, dv-osp (outside-staff-priority) 224/456, dv-minlen
  (minimum-length) 1925 ended, reflows every score; dv-spad
  (staff-padding) and dv-misc (avoid-slur, script-priority,
  self-alignment-X, padding) fail to build because the stripping broke
  Common/Declarations.ly.  dv-d7 (M3 Flauto_G_I_II 476 and 482) 16/8,
  dv-hs7 (the hand-made chord of M3 Flauto_G_I_II) 0/16, dv-hsd7 16/20.
- 51587716526 <https://github.com/yzhou216/runner-sandbox/actions/runs/51587716526>
  (branch mutopia/2026-12-24-fix-1186-dvorak-r4, c141add1a): success.
  dv-eoQ (corrected extra-offset set, 104 lines) ends 731, adds 38;
  on it: dv-eoQt (three more trill offsets) 12/0, dv-eoQs (M2
  Flauto_G_I_II:81) 0/8, dv-eoQf (on dv-eoQs, the rest of that slur and
  hairpin placement) 12/0, dv-x1a 1/0, dv-x1b 70/76 (letter conductor
  226 to 227 pages), dv-d8 3/2, dv-d9 1/1 (same contact), dv-d10 10/4,
  dv-x7 0/6, dv-x8 0/3, dv-x9 0/0, dv-x10 683/877 (reflows), dv-hsP
  114/93 (a4 conductor 232 to 230 pages, 12 more NaN warnings), dv-posP
  190/52, dv-sposP 121/134, dv-ospP 22/12.
