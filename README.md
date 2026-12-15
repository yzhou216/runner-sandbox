# Mutopia Project: make site builds the Texinfo manual and publishes it at manual/, on build-system and the top of the stack, Linux and Darwin

The manual in `doc/` of MutopiaProject/MutopiaProject was built only by
`doc/Makefile` and `nix build .#manual`, so the website lacked it.
Three commits on `build-system` (7e010791a) have `make site` run
`doc/Makefile`, copy `doc/mutopia.html` to `manual/index.html`, and link it
from the navigation bar, with texinfo and `doc/` in the website package of
the flake:

- `flake: give the website build makeinfo and the manual`
- `site: publish the manual at manual/`
- `doc: say that the website includes the manual`

`manual-site.patch` holds them against `build-system` 7e010791a, and
`manual-site-top.patch` the same commits rebased onto `piece-tools`
17d1025a2, the top of the stack, with one conflict in `site/site.mk`
resolved by keeping both sides.

Each job applies a patch, builds `checks.<system>.website` and checks that
it has `manual/index.html` and the link, runs `nix flake check`, and runs
`make site` in the shell on one piece.

| Run | Base | Runners | Outcome |
| --- | --- | --- | --- |
| 49654161911 | build-system c45f1cc82, first version with doc/doc.mk | macos-latest, ubuntu-latest | flake checks pass; the last step failed on `info ... Top`, a mistake in the test |
| 49656055907 | the same | macos-latest, ubuntu-latest | pass |
| 49658062306 | build-system 7e010791a, doc/Makefile | macos-latest, ubuntu-latest | pass |
| 49659382821 | build-system 7e010791a and piece-tools 17d1025a2 | macos-latest, ubuntu-latest | pass, 4 of 4 |

The manual page is byte-identical on both systems for each base.
`makeinfo --html` does not check menus, which only `--info` does, so
`make site` runs the default target of `doc/Makefile`, which builds both;
locally, a node missing from a menu fails `make site`.
