# nixpkgs aarch64-darwin: hydra-python failures (temporalio, fast-hdbscan, google-cloud-aiplatform)

Nixpkgs a39616e2c1c51a6ce9c7476f98004d7c4723dc06, `python313Packages.<x>`
rebuilt with `sandbox = true` on macos-latest.

- Run 48880744849 (master, sandbox true): temporalio ok, fast-hdbscan ok,
  google-cloud-aiplatform ok.  None reproduces the Hydra failure, so they are
  not sandbox or plain deterministic Darwin failures.
- Hydra: fast-hdbscan fails 2 of 269 tests (test_cannot_link_knn_graph_path,
  pynndescent approximate neighbours); google-cloud-aiplatform fails only the
  timing test test_admit (0.3797 vs 0.4); temporalio log stops silently after
  pythonMetadataCheckPhase (12m39s, machine-level failure).
