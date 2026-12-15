# Mutopia VivaldiA/O8/winter: master fails and pull request 1085 engraves with LilyPond 2.26.0

The job builds the piece with `piece build`, as CI does, from the flake at
the tip of piece-tools (131699ccc), once as master has it and once with
`ftp/VivaldiA/O8/winter` taken from `pull/1085/head`.

Run 49569354249 on ubuntu-latest:
<https://github.com/yzhou216/runner-sandbox/actions/runs/49569354249>

- master: fails.  `winter3*.ly` call `override-auto-beam-setting`, which
  LilyPond 2.26 no longer defines, and `winter3c.ly` has syntax errors
  (unexpected MUSIC_IDENTIFIER).
- pull request 1085: succeeds and writes the score, the five parts, and
  three MIDI files.  It declares 2.24.3.  13 warnings: 4 for
  `tupletSpannerDuration`, set as a moment where 2.26 takes a rational, and
  the rest for page compression.

The artifacts `winter-master` and `winter-pr1085` hold the build logs and
the engraved files.
