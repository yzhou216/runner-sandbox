# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# The D compilers of the yzhou216/nixpkgs branch d-bootstrap-gdc, and small
# programs built with them.
{ nixpkgs }:

let
  pkgs = import nixpkgs { };
  hello = pkgs.writeText "hello.d" ''
    import std.stdio;
    import std.zlib : crc32;

    void main()
    {
        writeln("Hello, world! ", crc32(0, "abc"));
    }
  '';
  # Builds and runs hello.d with the given compiler command
  helloWith =
    name: compiler: command:
    pkgs.runCommand "hello-${name}" { nativeBuildInputs = [ compiler ]; } ''
      cp ${hello} hello.d
      ${command}
      ./hello | tee $out
      grep -q 'Hello, world! 891568578' $out
    '';
  # LDC as Nixpkgs master builds it, with the upstream binary release
  ldc-binary = pkgs.ldc.override {
    ldcBootstrap = pkgs.callPackage (nixpkgs + "/pkgs/by-name/ld/ldc/bootstrap.nix") { };
  };
in
{
  inherit (pkgs)
    gdc-bootstrap
    gdc
    gdmd
    ldc
    dmd
    dub
    dtools
    ;
  inherit ldc-binary;
  # gdc-bootstrap built with GCC 13, and its own compiler (built with GCC 15)
  gdc-bootstrap-gcc13 = pkgs.gdc-bootstrap.cc.override { stdenv = pkgs.gcc13Stdenv; };
  gdc-bootstrap-gcc15 = pkgs.gdc-bootstrap.cc;
  ldc-stage1 = pkgs.ldc.ldcBootstrap;
  ldc-check = pkgs.ldc.overrideAttrs { doCheck = true; };
  ldc-test-no-references = pkgs.ldc.tests.no-references-to-compiler;
  hello-gdc-bootstrap = helloWith "gdc-bootstrap" pkgs.gdc-bootstrap "gdc -o hello hello.d";
  hello-gdc = helloWith "gdc" pkgs.gdc "gdc -o hello hello.d";
  hello-gdmd = helloWith "gdmd" pkgs.gdmd "gdmd -ofhello hello.d";
  hello-ldc = helloWith "ldc" pkgs.ldc "ldc2 -of=hello hello.d";
  hello-dmd = helloWith "dmd" pkgs.dmd "dmd -ofhello hello.d";
  # Files that differ between LDC built from GDC and LDC built from the binary
  ldc-compare = pkgs.runCommand "ldc-compare" { } ''
    report() {
      for output in out include; do
        a=${pkgs.ldc}
        b=${ldc-binary}
        [ $output = out ] || { a=${pkgs.ldc.include}; b=${ldc-binary.include}; }
        echo "== $output: $a vs $b"
        (cd $a && find . -type f | sort) > a.list
        (cd $b && find . -type f | sort) > b.list
        diff a.list b.list || true
        while read -r f; do
          if [ -f "$b/$f" ] && ! cmp -s "$a/$f" "$b/$f"; then
            echo "differs: $f ($(stat -c %s "$a/$f") vs $(stat -c %s "$b/$f") bytes)"
          fi
        done < a.list
        echo "files: $(wc -l < a.list), differing: see above"
      done
    }
    report | tee $out
  '';
}
