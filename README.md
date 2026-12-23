# Mutopia Project: fresh review of pull request 1180 (treewide/other-2) at 9aa1d9321, engraved with LilyPond 2.26.0 before and after each update commit, MIDI events and PDF glyphs against the published files

Session branch of the review of
<https://github.com/MutopiaProject/MutopiaProject/pull/1180>, head
9aa1d9321571318560955ce365f2950d062ed7ce.  The workflow
`.github/workflows/mutopia-review-1180b.yml` engraves the 12 pieces at the
head and the four pieces with an update commit at the commit before the
update, with the build of each commit, and compares MIDI events and PDF
glyphs and words (`mutopia-review-1180b/`).

Runs and results are added below when the runs finish.
## Results

Run 51345649697
<https://github.com/yzhou216/runner-sandbox/actions/runs/51345649697>,
commit ed8365a1bce5e562e6a2a1c80d3fd77eee506df7: success.

- Status at the head: all 12 pieces engrave.  Every piece has no
  warnings except Fantasia, with 12 (6 per paper size: "already have
  slur" 5 times and one beam slope warning).
- Before the update commits:
  - horetzky56 (dbfa19a63) fails with "wrong type for argument 1.
    Expecting index or markup" at `\mark \fermata`, as 4b3ef34de says.
  - Erlkoenig_alt (cab8398c6) has 14 "unknown crescendo style:
    dashed-line" (7 sites, 2 paper sizes).
  - pictures-at-an-exhibition (6619e8683) and Traviata_13 (8570c431f)
    engrave without warnings.
- Before against head:
  - pictures-at-an-exhibition: all 33 MIDI files have the same events,
    and all PDF glyph censuses are the same.
  - Erlkoenig_alt: MIDI events are the same.  PDF words differ only in
    "cresc." (0 to 3) and "decresc." (11 to 3).
  - Traviata_13: MIDI events are the same.  PDF words "con" and "8ª"
    go from 0 to 11, "ad" and "libitum" from 0 to 6.  The texts repeat
    after line breaks.
- Published against head:
  - Noteheads, rests, dots, scripts and dynamics glyphs are equal in
    every piece.  Exceptions: two `scripts.dfermata` fewer in
    pictures-at-an-exhibition (bydlo, great-gate).  Glyphs that depend
    on the layout also differ: key signatures, clefs, braces, time
    signatures, trill lengths and multi-measure rests.
  - HWV370-violin prints about 120 more tuplet numbers "3" at the head.
    The published files print the 3 only in bar 1 of the Allegro,
    because `\noTupletNum` hid the rest.
