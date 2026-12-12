# nixpkgs aarch64-darwin: hydra-python failures (temporalio, fast-hdbscan, google-cloud-aiplatform)

Nixpkgs a39616e2c1c51a6ce9c7476f98004d7c4723dc06, `python313Packages.<x>`
rebuilt with `sandbox = true` on macos-latest (macOS 14 arm64 image).

- Run 48880744849 (master): temporalio ok (721 s); fast-hdbscan fails 2 tests
  (test_cannot_link_knn_graph_path[plscan_matrix-euclidean-31] and
  [plscan_matrix-cosine-2]); google-cloud-aiplatform fails only
  tests/unit/vertexai/test_evaluation.py::TestEvaluationUtils::test_admit
  (0.379 vs 0.4, real-time sleep).  Same failures as on Hydra, not sandbox
  specific.
- Run 48968751790 (fixed with test_admit disabled on Darwin, sandbox true):
  google-cloud-aiplatform ok.
- Run 48955793717 cancelled (superseded).
