# Sandbox branch mutopia/2026-12-26-fix-1188d

Fix round of MutopiaProject/MutopiaProject#1188 (treewide/sceaux-2.26),
continuing branch mutopia/2026-12-25-fix-1188c, with LilyPond 2.26.0 and
the scripts of that branch in mutopia-fix-1188d/.  Unpushed commits are in
mutopia-fix-1188d/series.bundle.  gaps3.py counts compressed pages by the
definition of 2026-12-25 15:00Z.

Round J: break procedure under the rules of 2026-12-26 01:40Z (a removal
that lowers the count of any output file qualifies, even if it raises
another's), continued from rounds F, G and I of fix-1188c.  Pages break
per bookpart (David) and per act (Hippolyte), so a removal changes only its
own act; only the acts that changed are tested again.

- J1Ds/J1Dp (colored): round G's parent with DAAsymphonie/score.ily:15
  (FD039), FFCchoeur/score.ily:22 (FD083), BADguerriers/score.ily:10
  (FD016) and FFCchoeur/score-basse.ily:16 after bar 110 (GD077) removed:
  eaff2207986bbc4e549a0fcee65d401e3ccb0a68.
- J1H (colored): round I's parent with the \noBreak of
  CGCthesee/score.ily:5 (IH029) removed: 00358ea314f50c7c4f5c99d192af4f5dee0bc168.
- JD*, JH*: one more break removed (acts B, D and F of the David score,
  act F of the basse part, act C of Hippolyte).
- K1Ds/K1Dp: J1D with the system spacing (common/layout.ily:37) removed:
  6e4df56ca096eb7b48d0104bba7e31a173d334ce.  KD*: one more page setting removed from K1D (acts B, D, F of
  the score, every part setting, every shared setting).
- KH*: one page setting or page-breaking setting removed from J1H.
