# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# The D compilers of the yzhou216/nixpkgs branch d-bootstrap-gdc, and small
# programs built with them.
{ nixpkgs }:

let
  pkgs = import nixpkgs { };
  inherit (pkgs) lib;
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
  # LDC built by the given LDC
  ldcFrom = ldc: pkgs.ldc.override { ldcBootstrap = ldc; };
  # Files that differ between two builds of LDC, with the store paths of the
  # builds themselves replaced, and for static libraries, the differing
  # members and their section headers
  compareLdc =
    name: a: b:
    pkgs.runCommand name
      {
        nativeBuildInputs = [
          pkgs.perl
          pkgs.binutils-unwrapped
        ];
      }
      ''
        hashes='${lib.concatMapStringsSep "|" (p: builtins.substring 11 32 p.outPath) (a.all ++ b.all)}'
        mkdir a b
        cp -r ${a} a/out
        cp -r ${a.include} a/include
        cp -r ${b} b/out
        cp -r ${b.include} b/include
        chmod -R u+w a b
        find a b -type f -print0 |
          xargs -0 perl -0777 -pi -e "s/(?:$hashes)/eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee/g"

        report() {
          echo "== ${a} vs ${b}"
          echo "files: $(find a -type f | wc -l) vs $(find b -type f | wc -l)"
          if diff -rq --no-dereference a b > differ; then
            echo "identical apart from their own store paths"
          else
            echo "differing files: $(wc -l < differ)"
            cat differ
          fi
          for f in $(cd a && find . -name '*.a'); do
            cmp -s a/$f b/$f && continue
            echo "== members of $f that differ"
            mkdir -p ar/a ar/b
            ar t a/$f | sort | uniq -c | while read -r count member; do
              for i in $(seq "$count"); do
                (cd ar/a && ar xN "$i" ../../a/$f "$member" && mv "$member" "$i-$member")
                (cd ar/b && ar xN "$i" ../../b/$f "$member" && mv "$member" "$i-$member")
                if ! cmp -s "ar/a/$i-$member" "ar/b/$i-$member"; then
                  echo "-- $member ($i): $(cmp -l "ar/a/$i-$member" "ar/b/$i-$member" 2>&1 | wc -l) bytes differ"
                  diff <(readelf -SW "ar/a/$i-$member" | sed -n 's/^ *\[ *[0-9]*\] //p') \
                    <(readelf -SW "ar/b/$i-$member" | sed -n 's/^ *\[ *[0-9]*\] //p') | head -n 8 || true
                fi
              done
            done
            rm -r ar
          done
        }
        report | tee $out
      '';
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
  ldc-binary-check = ldc-binary.overrideAttrs { doCheck = true; };
  ldc-test-no-references = pkgs.ldc.tests.no-references-to-compiler;
  hello-gdc-bootstrap = helloWith "gdc-bootstrap" pkgs.gdc-bootstrap "gdc -o hello hello.d";
  hello-gdc = helloWith "gdc" pkgs.gdc "gdc -o hello hello.d";
  hello-gdmd = helloWith "gdmd" pkgs.gdmd "gdmd -ofhello hello.d";
  hello-ldc = helloWith "ldc" pkgs.ldc "ldc2 -of=hello hello.d";
  hello-dmd = helloWith "dmd" pkgs.dmd "dmd -ofhello hello.d";
  # LDC built from GDC against LDC built from the binary release
  ldc-compare = compareLdc "ldc-compare" pkgs.ldc ldc-binary;
  # Diverse double-compiling: LDC built by each of the two, which should be
  # identical if both are correct builds of the same source
  ldc-stage3 = ldcFrom pkgs.ldc;
  ldc-binary-stage3 = ldcFrom ldc-binary;
  ldc-ddc = compareLdc "ldc-ddc" (ldcFrom pkgs.ldc) (ldcFrom ldc-binary);
}
