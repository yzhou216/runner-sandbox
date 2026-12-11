# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# What to build with Nixpkgs' haskell.compiler.ghc948, which boots from
# haskell.packages.ghc902Bootstrap on x86_64-linux: the compiler, a few
# packages of haskell.packages.ghc948 and a program of our own that uses
# Template Haskell and the C foreign function interface.
{ nixpkgs }:
let
  pkgs = import nixpkgs { };
  hp = pkgs.haskell.packages.ghc948;
  ghc = hp.ghcWithPackages (_: [ ]);

  # A splice that runs at compile time, a C source file linked in, and a
  # foreign import of libm, in both the single-threaded and threaded runtimes
  th-ffi = pkgs.runCommandCC "ghc948-th-ffi" { nativeBuildInputs = [ ghc ]; } ''
    cat > Fib.hs <<'END'
    {-# LANGUAGE TemplateHaskell #-}
    module Fib (fibs) where
    import Language.Haskell.TH
    fibs :: Q Exp
    fibs = listE (map (litE . integerL) (take 15 (let f a b = a : f b (a + b) in f 0 1)))
    END
    cat > cbits.c <<'END'
    int triple(int x) { return 3 * x; }
    END
    cat > Main.hs <<'END'
    {-# LANGUAGE TemplateHaskell, ForeignFunctionInterface #-}
    module Main (main) where
    import Fib
    import Foreign.C.Types
    foreign import ccall unsafe "math.h sin" c_sin :: CDouble -> CDouble
    foreign import ccall unsafe "triple" c_triple :: CInt -> CInt
    main :: IO ()
    main = do
      print ($(fibs) :: [Integer])
      print (c_sin 0)
      print (c_triple 14)
    END
    cat > expected.txt <<'END'
    [0,1,1,2,3,5,8,13,21,34,55,89,144,233,377]
    0.0
    42
    END
    for flags in "" "-threaded" "-dynamic"; do
      ghc -v0 $flags -O --make Main.hs cbits.c -o main
      ./main | diff expected.txt -
      rm -f *.o *.hi main
    done
    ghc --numeric-version > $out
  '';
in
{
  compiler = pkgs.haskell.compiler.ghc948;
  inherit (hp)
    hello
    zlib
    file-embed
    unix-time
    aeson
    ;
  inherit th-ffi;

  # ghc967 boots from ghc948 on x86_64-linux, so it changes with it
  ghc967 = pkgs.haskell.compiler.ghc967;
  ghc967-hello = pkgs.haskell.packages.ghc967.hello;
}
