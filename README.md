# nixpkgs aarch64-darwin: qucs-s, c3c and libopenshot build failures on Hydra

Base: Nixpkgs a39616e2c1c51a6ce9c7476f98004d7c4723dc06, macos-latest runners.

| Run | What | Outcome |
| --- | --- | --- |
| 48881389963 | master with sandbox true and false; variants qa, qb (qucs-s) and pr (libopenshot, PR NixOS/nixpkgs#587660 adapted) with sandbox true | master: qucs-s fails (true, false), libopenshot fails (true, false), c3c fails only with true and passes with false; qa gets past qt3_compat then fails in healer.cpp (libc++ 22 std::set<QPoint>); qb fails as master; pr passes |
| 48954856592 | variants qc (qucs-s fix) and ca (c3c fix), sandbox true and false | all four builds pass |

Root causes:

- qucs-s: `qt3_compat` takes Qt include directories without linking `Qt6::Widgets`, so the framework headers are not found (`include_next`), and libc++ 22 compares `std::set<QPoint>` keys with `std::less<void>`, bypassing the `std::less<QPoint>` specialization.
- c3c: the test suite compiles scripts with a nested c3c that looks for the macOS SDK in Xcode or the Command Line Tools, hidden by the sandbox, then in `$XDG_CACHE_HOME/c3/MacOSX.sdk`.
- libopenshot: tests load `@rpath/libopenshot-audio.10.dylib` without an rpath; open PR NixOS/nixpkgs#587660 fixes it.
