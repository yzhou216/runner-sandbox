<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Meta Lisp (tml) built and tested with Nix on GNU/Linux and Darwin, and with cargo on Windows

Each commit of this branch holds a snapshot of the Meta Lisp compiler (the `tml` repository) in
`tml/`, made with `git archive`. The workflow `tml-mvp.yml` runs `nix flake check -L ./tml` on
`ubuntu-latest` (x86_64-linux), `ubuntu-24.04-arm` (aarch64-linux) and `macos-latest`
(aarch64-darwin), and `cargo test --workspace` on `windows-latest`. The flake check builds the
`mlisp` tool, runs every test (the interpreter, the formatter and converter, native code
through LLVM and clang, and the programs under `tests/`), runs clippy and the REUSE lint, and
from snapshot 80f263b on builds the Lean model with Lake and compares it with the interpreter
(and, from e4dfa9b on, with native code; from 16052e8 on, it also checks certificates).

## Runs

| Run | Snapshot | What it added | Outcome |
|---|---|---|---|
| 46720669364 | 82f2f2a | Type inference and patterns | all four succeeded |
| 46771894813 | ae848a3 | Surface conversion and formatting | all four succeeded |
| 46778013261 | e82ccb6 | The Lisp surface and procedural macros | all four succeeded |
| 46787398455 | b1a6504 | Native code through LLVM | all four succeeded |
| 46790901229 | f10d1ae | Reference counting in the runtime | all four succeeded |
| 46793769166 | 52e4485 | Decision trees | all four succeeded |
| 46797053028 | 7654c40 | Direct calls and inline arithmetic | all four succeeded |
| 46812184392 | c38014a | The test programs of the milestones | cancelled while queued, superseded |
| 46813581485 | 938c2a9 | The Lean model of the untyped kernel | all four succeeded |
| 46821691110 | f3c1050 | More test programs, warnings, and the LGPL library | all four succeeded |
| 46829646683 | ef707c6 | The typed kernel in Lean and its type safety proof | all four succeeded |
| 46998020106 | e4dfa9b | Unicode symbols, and native code in the model's differential check | all four succeeded |
| 47005984057 | b6b29a6 | Separate compilation of native code | cancelled while queued, superseded |
| 47007529651 | a018d63 | Type safety for polymorphic programs in the model | all four succeeded |
| 47010131430 | 16052e8 | Certificate checking with `mlisp expand --typed` | all four succeeded |
| 47045227841 | 6ea9e2c | Interface cache, equality types in the model, generated programs | Windows failed: cache tests compared paths with `/` |
| 47047138764 | 1233c62 | Cache tests compare paths by components | all four succeeded |
| 47141199444 | 5ce8d58 | miette diagnostics, laziness fixes, open records in the model, manual pages and completions | all four succeeded |
| 47200355493 | 84ee3e6 | Tested documentation, early cutoff, syntax trees in the model, printer fixes, fuzz targets | Windows failed: the prelude-names test named library modules with `\` |
| 47212856946 | 809efef | Library module names joined with `/` in that test | all four succeeded |
| 47294352689 | da54dfd | The tool on a thread with a 1 GiB stack, and a test of 10,000 levels of nesting | all four succeeded |
| 47306308341 | fdcef2b | `Standard`, `Lisp.Notation` and `List` bound by the preludes, the kernel module as a record, pair types, the fuzz checks on the large stack, wrapped help | all four succeeded |
| 47339753625 | ddc4c32 | `unquoteSplice`, the Lisp `'` and `,`, `Syntax.location`, `Context.sameBinding`, `...` in templates, the `Form` module | all four succeeded |
| 47346467728 | cfd124b | Linear time for long sums, nested macro calls and nested parentheses, faster `else if` chains, and timed tests of them | all four succeeded |
| 47350408461 | 3f4596b | The language server | Windows failed: a test of file URIs used a Unix path |
| 47353029770 | 625695d | That test with a native absolute path, and every Windows test binary run | all four succeeded |
| 47367223596 | d5560b9 | Linear calls of recursive groups, quick warm projects | Windows failed: a cache test matched module names with `/` |
| 47391448925 | f598dc7 | Module names joined with `/` in the cache tests | Windows failed: the same test built a module id with `/` |
| 47394893659 | a10b1fb | The chain test's modules found by name, and the language server's highlighting, outline and completion | all four succeeded |
| 47403202104 | eaa83ea | Recursive values follow the design, abort messages agree, floats in the Lean model, milestone L2 | all four succeeded |
| 47409439279 | c8fdf56 | Float literal patterns rejected, the status page and README checked against the code | all four succeeded |
| 47416905265 | 5910c64 | Generated programs that compute with floats | all four succeeded |
| 47441705998 | c2207eb | Ten million tail calls in `even-odd.mlisp`, expansions read back | both AArch64 jobs failed: the Lean model aborted with status 134 on the ten million calls |
| 47446232389 | 0035295 | The model leaves `even-odd.mlisp` to the interpreter and native code; ten and a hundred million native tail calls on AArch64 | all four succeeded |
| 47450330287 | 46777ea | Every file under `tests/` converted both ways or listed as refused, and property tests of 16 rules per layer | all four succeeded |
| 47461330363 | 277dee8 | Macro calls and program rules converted unexpanded, expansions that read back | all four succeeded |
| 47482670605 | 71945c1 | Row variables named `rest`, property tests of every syntax rule, five printer fixes | all four succeeded |
| 47504689345 | a99fdaf | The design documents and their examples brought in line with the code | all four succeeded |
| 47527236773 | 3ae7d30 | Unicode main spellings for `×`, `÷`, `−`, `≡` and `…` | all four succeeded |

## Notes

- Darwin jobs often waited twenty to forty minutes for a runner.
- The Lean toolchain comes from Nixpkgs (`lean4`), so Lake builds the model offline in the
  sandbox; the model and its proofs build on all three Nix platforms.
- The Windows job runs the interpreter half of the test programs; native code is Unix only.
- `cargo test` on Windows stopped at the first failing test binary, so a failure there could hide
  failures in later crates; since snapshot 625695d the job passes `--no-fail-fast`.
