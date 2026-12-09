# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# The scope of yzhou216/nixpkgs pkgs/development/compilers/ghc/bootstrap,
# called as pkgs/top-level/haskell-packages.nix calls it, so its ghc622 is
# haskell.compiler.ghc622Bootstrap, plus smoke tests of the links above 6.2.2
# that stay out of Nixpkgs, and Nixpkgs itself as `pkgs`.
{ nixpkgs }:
let
  pkgs = import nixpkgs { };
  inherit (pkgs) lib;
  chain = pkgs.callPackage (nixpkgs + "/pkgs/development/compilers/ghc/bootstrap") {
    inherit (pkgs.pkgsBuildBuild.haskell.compiler) microhs;
  };
  src = chain.ghc-bootstrap-src;

  # Compiles and runs upstream's test programs with a link of the chain, in
  # the environment the chain builds in (non-PIE, GMP 6.1.2 before 8.0)
  smoke =
    ghc:
    let
      gmp = if lib.versionOlder ghc.version "8.0" then chain.gmp else pkgs.gmp;
      test =
        if ghc.version == "6.6" then
          ''
            cp ${src}/ghc66/test/T2.hs T.hs
            cat > expected.txt <<'END'
            hello from ghc 6.6 built by 6.2.2
            ([1,2,3],[(1,"a"),(2,"b")])
            (1606938044258990275541962092341162602522202993782792835301376,-9223372036854775808,9223372036854775807)
            ("1.5",2.25,2)
            Left divide by zero
            2568
            END
          ''
        else
          ''
            cp ${src}/common/test/T3.hs T.hs
            cp ${src}/common/test/T3.out expected.txt
          '';
    in
    pkgs.runCommandCC "ghc-bootstrap-smoke-${ghc.version}" {
      nativeBuildInputs = [ ghc ];
      buildInputs = [ gmp ];
      env = ghc.nonPie;
    } (
      test
      + ''
        ghc -v0 --make T.hs -o t
        ./t > out.txt
        diff expected.txt out.txt
        cp ${src}/common/test/GmpZero.hs .
        ghc -v0 -O --make GmpZero.hs -o gmp-zero
        [ "$(./gmp-zero)" = "(2400000,0)" ]
        ghc --numeric-version > "$out"
      ''
    );
in
chain
// {
  inherit pkgs;
  smoke = lib.genAttrs [
    "ghc66"
    "ghc6104"
    "ghc6123"
    "ghc742"
    "ghc784"
    "ghc802"
    "ghc844"
    "ghc884"
    "ghc902"
  ] (name: smoke chain.${name});
  # Nixpkgs' own GHC 9.4.8 with the chain's 9.0.2 in place of ghc902Binary
  ghc948 = pkgs.haskell.compiler.ghc948.override {
    bootPkgs = pkgs.haskell.packages.ghc902Bootstrap;
  };
}
