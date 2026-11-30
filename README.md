# cinq Save As and Open panels on Darwin, rfd 0.17 against 0.18

Run 46398659836 on macos-26 and macos-15 (aarch64): cinq v0.1.8 (rfd 0.17) and r23-clean (rfd 0.18), built
with `nix build ./old` and `./new`, driven with System Events and `ui.swift`.  Same on macos-15.  On macos-26
rfd 0.17 always raised a ".cfg" extension dialog and wrote NAME.cfg.cinq.toml, and rfd 0.18 writes NAME.cinq.toml
for a bare name but doubles `.toml` when the typed name has it.  Run 46395558760 was the first try (macos-26).
Evidence in the artifacts of the runs.
