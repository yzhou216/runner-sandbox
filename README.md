<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the 390 pieces that fail to engrave with LilyPond 2.26 and the 9 that lack characters, grouped by cause, with a fix tried for each group (344 of 390 engrave with all fixes)

Run 49257479421 of the Pages workflow of yzhou216/MutopiaProject
(`collection-pages` at 05f5ec1b7 with a deploy condition) engraved the 2123
pieces of the archive: 390 failed, listed in
`mutopia-failure-triage/failed.txt`, and 9 engraved with characters that no
font of the build has, in `glyphs.txt`.  The engraving runs
`build-aux/engrave-piece.sh`, which converts a piece of an older series
with convert-ly 2.26.0 in a scratch copy and engraves it with LilyPond
2.26.0.

## Method

- `first-error.py` reads the log of each failing piece and prints its
  first real error, with paths, locations, and names normalized.
- `group.py` assigns each piece to a group by rules on that error.
  `groups.tsv` holds piece, group, and first error.
- `fix.py GROUP PIECE...` edits the sources of the pieces in a checkout of
  MutopiaProject/MutopiaProject, as the proposed fix of a group.  Each
  function says what it changes.  `patches/` holds the fixes of the
  tooling, as diffs against `collection-pages` at 05f5ec1b7, and
  `patches-alt/` an alternative font.
- `apply-all.sh` applies every fix; `summarize.sh` counts what engraved.
- `pieces.tsv` maps each of the 390 pieces to its group, its first error,
  its status after all fixes, and the error that remains.
- `lists/` holds the pieces of each group.

The workflow has three jobs: `logs` downloads the 16 shard archives of run
49257479421, regroups the failures, and checks the result against
`groups.tsv`; `fix` applies the fix of one group to the pieces of that
group with the tooling of 05f5ec1b7 and engraves them; `all` applies every
fix and engraves the 390 pieces in four shards.

## Runners

`ubuntu-latest` for every job, with Nix from `cachix/install-nix-action`
and the development shell of the flake.

## Runs

- 49263856670: logs and grouping.
- 49267885808: first fixes; 301 of 390 engraved with all of them.  Its
  jobs show success although pieces failed, since the job defaults lacked
  `shell: bash` and with it `pipefail`; the counts come from the metadata
  of the build and stand.
- 49272068965: second fixes; 331 of 390.
- 49275090438: final; 344 of 390 with all fixes, and `logs` reproduces
  `groups.tsv`.  The counts below are from this run.

## Groups

"Alone" is the fix of the group alone on the pieces of the group (job
`fix`); markup-order adds the fixes of guile-format and lyricsto-lyricmode,
and guile-format and crash-unset-timing add misc, for the error that comes
next.  "All" counts the pieces of the group that engrave with every fix
(job `all`).  A failure under "alone" is mostly the error of another group
that comes next.

| Group | Pieces | Examples | Cause | Fix | Alone | All |
|---|---|---|---|---|---|---|
| auto-beam | 72 | BachJS/BWV1004/bwv-1004_3_sarabanda, BachJS/BWV1030/bwv1030 | `override-auto-beam-setting`, `revert-auto-beam-setting`, and `autoBeamSettings` were removed in 2.13/2.14 and convert-ly does not convert them | pieces: remove them, so the 2.26 defaults of the time signature apply | 55/72 | 72/72 |
| layout-spacing | 71 | Anonymous/dundee, PeaseAH/amaryllis | the convert-ly rule of 2.13.10 writes `staff-space`, which is unbound in `\layout`, for `between-system-space` and `-padding` in `\layout` | pieces: remove those settings from `\layout` (69 hymns are PR 1177) | 71/71 | 71/71 |
| unfold-repeats | 47 | BeethovenLv/O129/beethoven_rondo_op129, BrahmsJ/O39/brahms-vals3 | `unfold-repeats` takes the repeat types first since 2.23, with no convert-ly rule | pieces: `\applyMusic #unfold-repeats` to `\unfoldRepeats`, `(unfold-repeats x)` to `(unfold-repeats '() x)` | 46/47 | 47/47 |
| other | 27 | AdamA/minuit_chretiens, BachJS/BWV1041/bach-bwv1041-part-violin-solo | single causes, below | some in misc | | 3/27 |
| string-concat | 25 | BachJS/BWV1002/partita-1, ElveyGJ/Diademata | `+` between strings is gone; 22 are the LaTeX taglines of 2.4 pieces | pieces: remove those taglines, write the rest with `string-append` | 24/25 | 25/25 |
| deprecated-cresc | 20 | AlbenizIMF/O71/Rumores_de_la-caleta, BeethovenLv/O81b/beethoven_sextet | the convert-ly rule of 2.13.20 renames `\cresc` and kin to `\deprecatedcresc`, which LilyPond later removed | pieces, after convert-ly: `-\cresc`, `<>\cresc`, `\!` | 16/20 | 19/20 |
| markup-order | 12 | CouperinF/SalveRegina, LullyJB/LWV71/lwv71 | Guile 2 expands the `markup` macro at once, so `#:name` before its `define-markup-command` fails | pieces: move the definition before the first use | 8/12 | 8/12 |
| q-variable | 11 | BachJS/BWV549/BWV549prelude, BachJS/BWV599/bwv599 | a variable `q` clashes with chord repetition | pieces: rename it `qq` | 8/11 | 11/11 |
| old-relative | 11 | BachJS/BWV775/bach-invention-04, VivaldiA/O8/spring | convert-ly refuses `#(ly:set-option 'old-relative)`, even in a comment | pieces: remove the option | 5/11 | 11/11 |
| script-symbols | 11 | BachJS/BWV542/bwv542, RachmaninoffS/O23/rach-prelude23-01 | script names are symbols since 2.23.6, and Guile 2 literals are immutable | pieces: symbols for the names, `acons` in place of `assoc-set!` | 6/11 | 11/11 |
| set-octavation | 10 | ChopinFF/O9/chopin_nocturne_op9_n2, SchubertF/D717/SchubertF-D717-Suleika-2 | `#(set-octavation n)` in files declaring 2.11.55 or later, past the convert-ly rule | pieces: `\ottava #n` | 9/10 | 9/10 |
| entries | 10 | CharpentierMA/H490/DavidEtJonathas, TelemannGP/Concerto_a_4_D | 6 Sceaux editions whose main files sit deep in the tree behind their own Makefiles, vivaldi-o3 with its scores in numbered directories, and 3 with an `X-lys/X.ly` that other files include | tooling (build-system, PR 1172): `patches/entries.diff` for the 3; the 7 need a decision | 3/10 | 3/10 |
| define-in-expression | 9 | BachJS/BWV847/bwv847a, BachJS/BWV848/bwv848a | Guile 2 rejects `define` inside `if` | pieces: assign the value instead | 7/9 | 9/9 |
| make-moment-crash | 8 | MonteverdiC/Laudate_Dominum, HandelGF/HWV56/Messiah | convert-ly 2.26.0, rule 2.25.3, crashes with "negative shift count" on `(ly:make-moment 3 1)` and `(ly:make-moment n 0)`, even in comments | pieces: `6 2`, drop the commented lines; report upstream | 4/8 | 5/8 |
| version | 6 | BachJS/BWV721/bwv721, DandrieuJ/Dandrieu_Offertoire | `\version "2.6.4.3"`, a commented `%\version`, and a version lost in a7e6c5930 | pieces: correct the statements | 6/6 | 6/6 |
| relative-language | 6 | SchubertF/D706/SchubertF-D706-Psalm23, SchubertF/D962/SchubertF-D962-TantumErgo | the convert-ly rule of 2.17.15 adds `c'` to `\relative`, which is no note with `\include "italiano.ly"` | pieces: write `do'` | 6/6 | 6/6 |
| lyricsto-lyricmode | 6 | AmendolaA/Ernando, ManciniF/Arianna | `\lyricsto` takes only a braced block or a variable in 2.26 | pieces: brace the `\include`, drop `\lyricmode`, write the 2.10 `\lyricsto x \new Lyrics` as `\new Lyrics \lyricsto x` | 5/6 | 6/6 |
| context-propop | 4 | BachJS/BWV1056/arioso, ChopinFF/O10/10-02-i | `\new` or `\context` directly before `\set` or `\override`, which 2.26 does not take as music | pieces: brace the property operation | 3/4 | 4/4 |
| make-pango | 4 | AlyabyevA/alyabyev-cherubic, ArchangelskyA/archangelsky-let-us-hasten | convert-ly converts `make-pango-font-tree` only with a factor of 1 | pieces: factor 1 | 4/4 | 4/4 |
| removed-callbacks | 4 | BachJS/BWV814/french-suite-3, MehulEN/Symphonie-1 | `ly:align-interface::calc-max-stretch` and `ly:accidental-interface::width` were removed | pieces: drop the max-stretch override, `ly:grob::stencil-width` | 4/4 | 4/4 |
| page-break-abort | 3 | HandelGF/HWV361/hwv361, SchubertF/D328/Erlkoenig_alt | LilyPond 2.26 aborts on the assertion `my_index == 0` in `line_divisions_rec`, page-breaking.cc:1125 | none; removing `\noPageBreak` did not help (0/3, run 49267885808); report upstream | | 0/3 |
| ottava-bar | 3 | GottschalkLM/O100/TheDyingSwan, Mendelssohn-BartholdyF/O16/mendelssohn-scherzo-eminor | Guile 2 reads `#0\|` and `#1<`, which convert-ly makes of `#(set-octavation 1)<`, as symbols | pieces: a space after the number | 3/3 | 3/3 |
| dotted-pair | 3 | RegerM/O42/sonate, RegerM/O42/sonate2 | Guile 2 reads `($vert . $horiz)` as a pattern | pieces: `(cons vert horiz)` | 3/3 | 3/3 |
| misc | 2 | Mendelssohn-BartholdyF/O23/Mendelssohn-BartholdyF_op_23_No_1, Mendelssohn-BartholdyF/O69/MWV60/Nunc-dimittis | `maintainerWeb "..."` without `=` | pieces | 2/2 | 2/2 |
| guile-underscore | 2 | BeethovenLv/O2/LVB_Sonate_02no1_2, DebussyC/L117/debussy-L117-prels | `(_ "...")` for gettext, a keyword in Guile 2 | pieces: `G_`; the `shapeII` function then needs rewriting by hand | 0/2 | 0/2 |
| crash-unset-timing | 2 | DvorakA/O70/DvorakSYMPH7, RachmaninoffS/O23/rach-prelude23-03 | `\unset` of `baseMoment` or `beatStructure` crashes LilyPond 2.26 | pieces: remove those lines | 0/2 | 1/2 |
| guile-format | 1 | BachJS/BWV36b/bwv0036b | `(format "..." ...)` without a destination | pieces: `(format #f "..."`; misc then drops a `#'` | 1/1 | 1/1 |

The misc fix also corrects single pieces whose first error belongs to
another group: a stray `y` after the last brace of bwv680, an unquoted
`()` in bach-invention-03, the case of two include names in
lvb_sonate_111_1, a no-break space after `fa_` in Ich_ruf_zu_dir2, the bare
words `_tutti`, `-smorzando`, and `-º` as text scripts, `book-last-page?`,
which 2.26 calls `on-last-page`, and backslashes in a Scheme docstring of
minuit_chretiens.

## Without a fix

46 pieces fail with every fix; `pieces.tsv` gives the remaining error of
each.

- Entries, 12: 9 Sceaux editions with their own Makefiles (the 6 of the
  entries group, HandelGF/HWV56/Messiah, LullyJB/LWV61/LWV61Phaeton, and
  RoyerJNP/PremierLivre) and VivaldiA/O3/vivaldi-o3 have no file that
  engrave-piece.sh finds to engrave.  MozartWA/KV130/k130 and
  HandelGF/hallelujah fail on files left over from parts, `basso.ly` and
  `Trombone.ly`, engraved as entries.
- LilyPond 2.26 aborts, 3: hwv361, hwv370, Erlkoenig_alt.
- Removed interfaces in library code, 4: LullyJB/LWV43/lwv43 and
  CouperinF/ArtDeToucherLeClavecin use the module `(scm paper-system)`,
  ClementiM/O42/clementi-op42 `ly:make-simple-closure`, DvorakSYMPH7
  `laissez-vibrer::print`.  LullyJB/LWV71/lwv71 next fails in
  `ly:music-property`.
- Music functions with old signatures, 5: `shapeII` of LVB_Sonate_02no1_2
  and debussy-L117-prels, `\mark` with a bar check or `\fermata` in
  bach-bwv1041-part-violin-solo and horetzky56, `trCueWhile` in
  DvorakA/O95/Sym9.
- MozartWA/KV525/eine-kleine-nachtmusik-mvt1 writes no PDF: its `istop`
  compares the file of the location, an absolute path in 2.26, with the
  output name.  Taking `basename` of the file name in `functions.ly`
  engraved it with LilyPond 2.26.0 on a local machine, not in this
  sandbox.
- Others, one each: undefined commands in BWV854_Praeludium_IX_rh
  (`\maintainer`), vanduyse6 (`\ondertekst`), magicflute-17-aria
  (`\hinst`), JPSFotF (`\saxSoprano`, in a part that the entries patch
  makes an entry), Veni_Creator (`\ae`), and Titelouze-Conditor
  (`BogenKurve`); syntax errors in Bach-Duet3, Coriolan, quart18,
  vanduyse1, horetzky3, and minuit_chretiens; Scheme errors in Chop-28-17,
  rach-prelude23-05, claro-de-luna, Czerny_Op_821_No_019 (`#:text`),
  pictures-at-an-exhibition (`MarkEvent`), and op76-n1.  PR 1149 updates
  giulio-cesare and L117-prel-4 by hand.

None of the 390 fails in the header fields that LilyPond writes with
`--header`.  27 of the 344 that now engrave have a header field written as
`(#<procedure ...> ...)` in their metadata: subtitle 21, lyricist 4,
license 3, composer 2, arranger 1.

## Characters

- 6 pieces, BrahmsJ/O49/Wiegenlied, KnjzeF/SixStudiesB, D, and E, and the
  two Traditional/JPM096-Echigo-Jishi, have kanji, kana, or a fullwidth
  colon, which neither TeX Gyre nor DejaVu draws.  Tooling (build-system,
  PR 1172): `patches/cjk-font.diff` adds the IPA fonts to
  `flake/lilypond.nix`, 6/6 engraved with no character missing;
  `patches-alt/cjk-font-noto.diff` with Noto Serif CJK static, 6/6 too.
  The variable Noto Serif CJK failed, 0/6, as LilyPond could not embed it
  (run 49267885808).  Sandbox run 49220249922 of another session gave the
  same missing-glyph warnings as the old build, so the old build likely
  lacks these characters too.
- 3 pieces, SousaJP/TheGladiator, TheInvincibleEagle, and TheLibertyBell,
  have U+0095, the bullet of Windows-1252 read as Latin-1.  Pieces: U+2022,
  3/3 engraved with no character missing.

## Decisions for a person

- auto-beam: the beaming becomes the 2.26 default; PR 1149 translates the
  settings to `beamExceptions` where the beaming differs.
- old-relative: removing the option can move the octave of notes after a
  chord in caromioben, k581, HSpre13, TrustAndObey, and
  bach-invention-08.
- string-concat: the 22 LaTeX taglines are removed.
- make-pango and removed-callbacks: the text scale of 0.9 and the
  max-stretch overrides are dropped.
- context-propop keeps the 2.12 meaning, where the property operation is
  the whole music of the new context, as in ChristlagMut's
  `\new Voice { \set Staff.midiInstrument = "oboe" } \choral`.
- crash-unset-timing: removing an `\unset` leaves the setting before it in
  force.
- misc reads `_tutti`, `-smorzando`, and `-º` as text scripts.
- entries: how to engrave the Sceaux operas and the pieces with leftover
  part files.
- The CJK font: IPA or Noto Serif CJK.
- Upstream reports: the convert-ly crash of rule 2.25.3 and the
  page-breaking assertion.
- PR 1177 covers the 69 hymns of layout-spacing; PR 1149 updates 8 of the
  390 by hand (giulio-cesare, BWV582/Passacaglia, BuxWV4_AllesWasIhrTut,
  MehulEN/Symphonie-1, JoplinS/sugar-cane, L117-prel-4,
  rach-prelude23-02, and rach-prelude23-03), and these edits would
  conflict with it.
