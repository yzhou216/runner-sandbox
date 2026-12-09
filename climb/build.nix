# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# The scope of yzhou216/nixpkgs pkgs/development/compilers/ghc/bootstrap,
# called as pkgs/top-level/haskell-packages.nix calls it, so its ghc622 is
# haskell.compiler.ghc622Bootstrap, plus smoke tests of the links above 6.2.2
# that stay out of Nixpkgs.
{ nixpkgs }:
let
  pkgs = import nixpkgs { };
  chain = pkgs.callPackage (nixpkgs + "/pkgs/development/compilers/ghc/bootstrap") {
    inherit (pkgs.pkgsBuildBuild.haskell.compiler) microhs;
  };
  src = chain.ghc-bootstrap-climb-src;

  # Compiles and runs upstream's test programs with a link of the chain, in
  # the environment the chain builds in (non-PIE, GMP 6.1.2 before 8.0)
  smoke =
    name: ghc: gmp: script:
    pkgs.runCommandCC "ghc-bootstrap-smoke-${name}" {
      nativeBuildInputs = [ ghc ];
      buildInputs = [ gmp ];
      env = ghc.nonPie or { };
    } script;
in
chain
// {
  smoke66 = smoke "6.6" chain.ghc66 chain.gmp ''
    cp ${src}/ghc66/test/T2.hs ${src}/common/test/GmpZero.hs .
    ghc -v0 --make T2.hs -o t2
    ./t2 > out.txt
    cat > expected.txt <<'END'
    hello from ghc 6.6 built by 6.2.2
    ([1,2,3],[(1,"a"),(2,"b")])
    (1606938044258990275541962092341162602522202993782792835301376,-9223372036854775808,9223372036854775807)
    ("1.5",2.25,2)
    Left divide by zero
    2568
    END
    diff expected.txt out.txt
    ghc -v0 -O --make GmpZero.hs -o gmp-zero
    [ "$(./gmp-zero)" = "(2400000,0)" ]
    ghc --numeric-version > "$out"
  '';
}
