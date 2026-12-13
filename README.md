# Probe of 380 Go packages on aarch64-darwin with sandbox = true

Nixpkgs master a39616e2c1c51a6ce9c7476f98004d7c4723dc06, aarch64-darwin
`macos-latest`, one job at a time.  Each package was rebuilt with
`overrideAttrs { sandboxProbe = ...; }` so only dependencies were substituted.

- Run 48881990248: master x `sandbox = true`, 10 shards of 38 attributes
  (`probe/shard-s*.txt`).  261 ok, 119 fail: 87 local network
  (bind/listen/sendmsg not permitted), 19 evaluation problems (not available on
  Darwin or broken), the rest build errors or tests unrelated to the sandbox.
- Run 49069377271: fixed x true and false for 91 attributes
  (`__darwinAllowLocalNetworking`), plus master x false for non-obvious failures
  (birdwatcher, goatcounter, dnss and grpc-client-cli pass without the sandbox).
  Failures under `sandbox = false` too: cocoon, ghostunnel, mieru.
- Run 49103732442 (true job): centrifugo, doggo, ncps, matcha-rss-digest fixed
  with one skipped test each (QUIC over loopback, dial timeout) or libredirect
  for /etc/protocols (modernc.org/libc).
- Run 49111681807: lazysql fixed (flag + preBuild patch of modernc netdb), true
  and false ok.

`probe/results.tsv` lists every probed attribute with its result and category.
`probe/fix.patch` is the final fix (85 packages, one commit each).
