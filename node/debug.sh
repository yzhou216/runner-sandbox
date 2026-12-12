#!/usr/bin/env bash
# Debug build of cspell with PATH probes in the build phase
set -uo pipefail
mkdir -p results nixpkgs
curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" | tar -xz --strip-components=1 -C nixpkgs
nix config show sandbox
cat >dbg.nix <<'NIX'
let p = import ./nixpkgs { };
in p.cspell.overrideAttrs (o: {
  sandboxProbe = "dbg";
  buildPhase = ''
    echo "PATH0=$PATH"
    command -v sed
    pnpm --filter "@internal/tsdown" build
    cd packages/cspell-io
    echo "--- pnpm exec env"
    pnpm exec sh -c 'echo "PATH1=$PATH"; command -v sed; command -v uname'
    echo "--- pnpm run nested"
    cat package.json | grep -n 'build' 
    pnpm run --workspace-root=false sh -c 'true' || true
    echo "--- shim head"
    sed -n 1,60p node_modules/.bin/tsc
    echo "--- run tsc via pnpm"
    pnpm exec tsc --version || true
    exit 1
  '';
})
NIX
nix-build --no-out-link dbg.nix >results/dbg.log 2>&1
