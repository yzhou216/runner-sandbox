# Sandbox branch mutopia/2026-12-25-fix-1188c

Fix round of MutopiaProject/MutopiaProject#1188 (treewide/sceaux-2.26),
reordered series fix-1188-r14 in mutopia-fix-1188c/series.bundle, with
LilyPond 2.26.0.

- States sDnn/pDnn (David score and parts) and sHnn (Hippolyte): each commit
  of the series before the update, with the update, upcase, and add-file
  commits applied on top (mkstates.py), engraved and scanned in color.
  nn = 00 is the base, nn = k the k-th commit of the piece.
- bDnnn and bHnnn: one break command removed from the state before the
  forced-break removals (bD-index.tsv, bH-index.tsv); plain.
- pD* and pH*: one page setting removed from that state: system spacing
  (ss, sp, sb), margins (m), ragged-last-bottom (rl), ragged-bottom (rb),
  staff size (zs, zp, z), minimal page breaker (mb); plain.
- vDclef*, vDcus*, vDvb: variants of the David head.
- gaps3.py counts compressed pages by the definition of 2026-12-25 15:00Z.

Round B (run.txt): the state before the forced-break removals with the
system spacing (between-system-space) removed, zD1 and zH1, which lowers
the count of compressed pages of every file in round A (pDss, pHss); one
break command removed from it (cD*, cH*) and the other page settings (qD*,
qH*).
