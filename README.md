<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: Clippy beyond the defaults, rustdoc, complexity, and dependency health

`milestone-2/` is the snapshot from `milestone-2/2026-12-10-server`: the
server and client implementations of the block-dropping game, with
`client/src/board.rs` equal to the `client` branch.  It keeps the license of
its project.  `milestone-2-lint/` holds the scripts and
`.github/workflows/milestone-2-lint-deps.yml` runs them on three
`ubuntu-24.04` jobs.  Every check only reports: it logs its exit status in
`status.txt` and the evidence is in the job's artifact and summary.

- `lints`: Clippy with `-W clippy::pedantic`, `-W clippy::nursery`, and
  selected restriction lints, for the workspace natively and for `client` and
  `common` on `wasm32-unknown-unknown`; Clippy with floor thresholds for
  function length and cognitive complexity (`milestone-2-lint/floor/`);
  `cargo doc --no-deps`, also with `-W rustdoc::all` and private items;
  rust-code-analysis 0.0.25; and a grep for panics and `unsafe`.
  `summarise.py` splits every diagnostic into student or starter code with
  `student-lines.tsv`, the lines that `git diff -U0 origin/main` adds on the
  `server` and `client` branches.
- `deps`: cargo-audit, cargo-deny with the permissive `deny.toml`,
  cargo-outdated, `cargo upgrade --dry-run`, cargo-machete, `cargo tree -d`,
  dependency paths of each crate with an advisory, and `versions.py`, which
  compares Cargo.lock with the sparse index of crates.io.
- `udeps`: cargo-udeps on nightly, and cargo-geiger for the server.  A commit
  message with `[no-udeps]` skips this job.

## Runs

- 48676932950: the native Clippy, rustdoc, and udeps runs failed on the
  missing `wayland-client` library, rust-code-analysis needed an existing
  output directory, and cargo-deny 0.22 rejected `check --config`.
- 48678425812: with the native libraries of Bevy installed, every Clippy and
  rustdoc run produced output; the client binary does not compile natively
  (`E0423` at `client/src/main.rs:70`, a wasm-only API), and udeps failed on
  it.
- 48680048051: final.  udeps excludes the client binary, cargo-deny reads
  `deny.toml` from the workspace, and the advisories are traced to their
  dependents.

## Outcome

- Clippy: the default set and rustdoc report nothing, `missing_docs`
  included.  Pedantic, nursery, and restriction add 48 unique student
  diagnostics against 177 starter ones, mostly `needless_pass_by_value` on
  Bevy system parameters, `as` conversions, and `must_use_candidate`.
- Functions: `swap_hold` has 50 code lines, the only student function over
  40; the highest student cognitive complexity is 7.
- Advisories: cargo-audit lists 24 vulnerabilities in Cargo.lock;
  cargo-deny finds 13 in the resolved graph (rustls, rustls-webpki,
  serde_json, and quick-xml at build time), and quinn-proto, steamworks, url,
  and crossbeam-epoch are in Cargo.lock only.
- Unused dependencies: machete flags `getrandom`, `serde`, and `serde_json` in
  `client`; udeps flags only `getrandom`, which enables `wasm_js`.
- Duplicates: 12 crates with more than one version natively, 6 on wasm32, and
  48 over all targets.
