# Which Python packages with local test servers fail on aarch64-darwin with sandbox = true

Probed 217 Python packages (python3Packages plus a few Python applications) whose check inputs include a
test-server library (pytest-aiohttp, aiohttp, pytest-httpserver, uvicorn, websockets, trustme, werkzeug,
pytest-socket, tornado, twisted and others).  Each was rebuilt on aarch64-darwin from Nixpkgs master
`a39616e2c1c51a6ce9c7476f98004d7c4723dc06` with `sandbox = true` (the package itself rebuilt via a dummy
attribute, dependencies substituted).

- Probe, master x `sandbox = true`: run 48882422134 (shards s0 to s5).  217 probed, 140 ok, 77 failed,
  59 of them local networking (`bind`/`connect` EPERM, `nodename nor servname`), 18 other.
  Results: `probe-python/probe-results.tsv`.
- Verification round 1, fix x true (fa, fb) and fix x false: run 49042514416 (cancelled before its false job finished).
- Verification round 2: run 49073255050.  fixed x true (ra, with master probes of aiointercept,
  pytest-scim2-server, django), fixed x false (rb), master x false (mf, for the non-obvious failures).
- Verification round 3: run 49095004871.  fixed x true and x false for asdf and pyemoncms (and humanbound x false).
- `probe-python/fix.patch` is the final patch (61 files); `probe-python/fixed-attrs.txt` lists attributes of
  round 2.
- Findings: django fails 9 timezone tests under `sandbox = true` and passes with `false` (master, run 49073255050);
  pyreqwest TLS tests fail under `true` (OSStatus -26276, Security.framework trust evaluation) and pass with `false`;
  asdf hangs under `true` until the 1800 s timeout and passes in 61 s with `false`.
