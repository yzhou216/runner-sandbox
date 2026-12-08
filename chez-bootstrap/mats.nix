# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds chez from the given Nixpkgs tree and runs a target of its own test
# suite ("mats") in the build tree.  The output holds the summary and the
# reports, even when tests fail, so that runs can be compared.
{
  nixpkgs,
  target ? "test-some-fast",
}:
let
  pkgs = import nixpkgs { };
in
pkgs.chez.overrideAttrs (old: {
  pname = "chez-scheme-mats";
  postBuild = ''
    export HOME=$TMPDIR
    status=0
    make ${target} || status=$?
  '';
  installPhase = ''
    mkdir -p $out
    echo "$status" > $out/status
    mats=$(dirname "$(find . -path '*/mats/summary' | head -n 1)")
    cp "$mats/summary" $out/
    find "$mats" -name 'report-*' -exec cp {} $out/ \;
    find "$mats" -name 'errors-*' -exec cp {} $out/ \;
  '';
  dontFixup = true;
  doInstallCheck = false;
})
