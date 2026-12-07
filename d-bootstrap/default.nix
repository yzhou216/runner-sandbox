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
in
{
  inherit (pkgs) gdc-bootstrap gdc gdmd;
  # gdc-bootstrap built with GCC 13, whose C default predates C23
  gdc-bootstrap-gcc13 = pkgs.gdc-bootstrap.cc.override { stdenv = pkgs.gcc13Stdenv; };
  hello-gdc-bootstrap = helloWith "gdc-bootstrap" pkgs.gdc-bootstrap "gdc -o hello hello.d";
  hello-gdc = helloWith "gdc" pkgs.gdc "gdc -o hello hello.d";
  hello-gdmd = helloWith "gdmd" pkgs.gdmd "gdmd -ofhello hello.d";
}
