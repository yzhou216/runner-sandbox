# Review of MutopiaProject#1218 (catalog-keys at 5fa3f06f7): commits, check edge cases, macOS awk, manual

Session of 2026-12-24.  Workflow `.github/workflows/mutopia-review-1218d.yml`,
files in `mutopia-review-1218d/`.  PR head 5fa3f06f7 on master d3de81b29
(origin/catalog-keys had not moved).

## Run 51591918329 (all jobs succeeded)

- engrave: MozartWA/KV299/Mozart-Concerto, ElgarE/there-is-sweet-music,
  WadeJF/adeste, and BachJS/BWV776/bach-invention-05 at d3de81b29,
  81ae0a181, 41ae3c15d, b8cb8e8c6, and 5fa3f06f7 with `make pieces`
  (LilyPond 2.26.0 of the flake, A4 and letter), then
  `make --keep-going check-pieces check-glyphs` (exit 0 at every state).
  `manifest.py` hashes every published file and zip member.  Every PDF,
  MIDI file, and preview is the same at all five states; the only change is
  `there-is-sweet-music-lys.zip!.../Elgar-A2.ly` at 41ae3c15d (and the source
  size in its metadata).  Mozart's and Wade's published sources do not
  change, since publish_headers drops the edited lines.  Status ok, warnings
  44 (Mozart), 0, 0, 4 (Bach) at every state; logs differ only in temporary
  paths.
- edge: `edge.sh` engraves scratch pieces through engrave-piece.sh at
  5fa3f06f7.  Fails with the new message: unknown key with composer set,
  taking the catalog name, after a block comment, `#"KEY"`, first of two on a
  line, spaces in key and file name, after a Scheme `;` comment, in a nested
  file under -lys, after an unclosed block comment in another file, CRLF,
  empty key, old \version (after convert-ly), after `{`, with tabs.  Passes:
  known key, known `#"KEY"`, line comment, comment after code, multi-line
  block comment, block comment before a known key, `%` in a string, value on
  the next line, catalog-taking known key, hidden file.  Known `#"KEY"`
  without composer fails on the "no line of this form" rule.  A catalog that
  does not load: exit 1, no metadata.  Stamps record `#"KEY"`.  With the
  build-aux of b8cb8e8c6: unknown key with composer set, `#"KEY"`, and empty
  key pass; catalog-taking unknown key fails, as the message says.
- macos: macOS 26.7.3, `/usr/bin/awk` version 20200816.  The awk program
  gives the gawk output on 38 test files, and over every file under ftp/: no
  line at 5fa3f06f7, the five lines of the three pieces at d3de81b29.
- doc: `make --directory=doc update-po` at 5fa3f06f7 changes nothing;
  `make --directory=doc all check` exits 0 with no message.
