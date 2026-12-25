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

Round C (run.txt): parents zD2 = zD1 with the break after bar 57 of
AABsaul/score-basse-continue.ily removed (cD003) and zH2 = zH1 with the
break of EFEmenuet/global.ily removed (cH054); one break command removed
from them (dD*, dH*) and the other page settings (rD*, rH*).

Round C was cancelled: by the rules of 2026-12-25 18:20Z the system
spacing is tested after the break and page-breaker removals.

Round E (run.txt): break procedure from the state before the forced-break
removals (sD08/pD08, sH08).  Parents eD0s/eD0p (colored) = that state with
BDCdavidAchis/score.ily:7 (bD018) and AABsaul/score-basse-continue.ily:5
after bar 61 (bD004) removed; eH0 (colored) = that state with
CGHchoeur/score.ily:31 after bar 79 (bH032) removed.  eD*, eH*: one more
break command removed.

Round F (run.txt): parents fD0s/fD0p/fH0 (colored) = those of round E with
FFCchoeur/score.ily:19 after bar 23 (eD083), DBAsaul/score-basse-continue.ily:5
after bar 84 (eD043) and CGHchoeur/score.ily:31 after bar 87 (eH031) removed;
fD*, fH*: one more break command removed.

Round G (run.txt): parents = round F's with DCBjonathasDavidSaulJoadab/score-basse-continue.ily:5
after bar 34 (FD049) and EFEmenuet/global.ily:2 (FH052) removed; GD* (parts only;
no break of the score qualifies at round F), GH*: one more break removed.

Round S (run.txt): the David score after its break procedure (no break of the score qualifies
at round F), parent SD0s = round G's parent, colored: one page setting (20:10Z list) or page-breaking
setting removed (SD*, SD-index.tsv); SDm3 removes both margins and the line width.

Rounds G and S run together (run.txt), since a push cancels the running build.

Rounds I, P and T (run.txt):
- I: Hippolyte, parent IH0 (colored) = round G's with EFIariette/score.ily:44 (GH053)
  removed; IH*: one more break removed.
- P: David parts after their break procedure (no break qualifies at round G), parent
  GD0p of round G: PD* remove one page setting or page-breaking setting (SD-index.tsv
  numbers), PDvb the page-breaking choice for voix in part.ly, PDm3 both margins and
  the line width.
- T: David score, parent TD0s (colored) = round G's with the system spacing
  (common/layout.ily:37, SD092) removed; TD* (TD-index.tsv) one more setting removed.
