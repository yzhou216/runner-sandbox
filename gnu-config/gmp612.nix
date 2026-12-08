# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# GMP 6.1.2 as haskell.compiler.ghc622Bootstrap builds it
# (pkgs/development/compilers/ghc/bootstrap/gmp.nix on yzhou216/nixpkgs
# branch ghc-bootstrap-503150-freebsd-fixes), without a7284466, which passes
# the build platform to configure.  GMP 6.1.2's own config.guess runs
# /usr/bin/uname on FreeBSD, which the sandbox lacks, so configure fails
# unless the stdenv replaces config.guess with gnu-config's.  The tests are
# off: t-sqrlo reads uninitialised limbs and fails under clang (ee2a696b on
# that branch), which has nothing to do with config.guess.
{
  stdenv,
  fetchurl,
  m4,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "gmp";
  version = "6.1.2";

  src = fetchurl {
    url = "mirror://gnu/gmp/gmp-${finalAttrs.version}.tar.xz";
    hash = "sha256-h7Vl6JqaaE/k6+7duDmdziWZ+ckEmFTKjA373qDiGRI=";
  };

  __structuredAttrs = true;
  strictDeps = true;

  nativeBuildInputs = [ m4 ];

  # The K&R test programs of a 2016 configure fail under C23
  env.CFLAGS = "-O2 -std=gnu11";

  configureFlags = [
    "--disable-assembly"
    "--with-pic"
  ];

  enableParallelBuilding = true;
})
