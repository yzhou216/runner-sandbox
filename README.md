# Darwin sandbox = true probe of 165 small Rust packages (nixpkgs a39616e2c1c5)

Master builds with `sandbox = true` on macos-latest (aarch64-darwin), one job at a time, each package
rebuilt through a `sandboxProbe` override.  Results of every package: `probe-rust/results.tsv`.

- Probe, shards p1-p3: run 48881809635 (cancelled while p4 was queued; p1-p3 finished).
- Run 48956606792: shard p4 (master, true), fix verification of 11 packages (fixed, true and false),
  rmatrix and stardust-xr-gravity (master, false).
- Run 49017521373: second batch of 4 fixes (fixed, true and false).
- Run 49068654178: wstunnel with the webtransport tests skipped (fixed, true).

165 probed, 17 failed under sandbox = true: 15 on local networking (14 fixed with
`__darwinAllowLocalNetworking`, wstunnel also needs two tests skipped; zerofs still fails 3
Darwin-errno tests with sandbox = false too), rmatrix (timing test, passes with sandbox = false) and
stardust-xr-gravity (compile error, not the sandbox).
