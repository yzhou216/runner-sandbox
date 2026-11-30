# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Derivations of the candidate that no flake attribute names, for lines
# @<name> of flake-check/build.  basePath is the tree before
# flake.patch, for comparisons.
{
  flakePath,
  basePath ? null,
}:
let
  flake = builtins.getFlake flakePath;
  base = builtins.getFlake basePath;
  inherit (flake.nixosConfigurations.galago) pkgs;

  # The themes that the t3code service of a machine installs before it
  # starts, which come from t3code-modus-themes, built with the Emacs of
  # that machine
  themesOf =
    tree: name:
    let
      host = tree.nixosConfigurations.${name};
      script = builtins.head host.config.systemd.user.services.t3code.serviceConfig.ExecStartPre;
    in
    pkgs.runCommand "t3code-themes-of-${name}" { nativeBuildInputs = [ pkgs.jq ]; } ''
      themes=$(grep -o '/nix/store/[a-z0-9]*-t3code-modus-themes' ${script} | head -n 1)
      mkdir $out
      cp $themes/*.json $out/
      cd $out
      echo "$themes" >source
      # Each theme has a name and its colors
      for f in *.json; do
        jq -e '(.name | length > 0) and (.colors | length > 50)' $f >/dev/null
      done
      sha256sum *.json >SHA256SUMS
    '';
in
{
  /*
    disko-patched of the candidate's patched.nix, against the disko input
    that it patches.  The build fails unless every pull request diff
    applies, and the report holds the diff between the two trees, which
    must be what the pull requests change.
  */
  diskoPatched =
    let
      inherit (flake.inputs) disko;
      patched = (import "${flake}/patched.nix" flake.inputs).disko-patched;
    in
    pkgs.runCommand "disko-patched-report" { } ''
      mkdir $out
      {
        echo "disko: ${disko}"
        echo "disko-patched: ${patched}"
        echo
        cd ${patched}
        grep -n 'findmnt --source "UUID=' lib/types/bcachefs_filesystem.nix
        grep -n 'config.label != ""' lib/types/bcachefs.nix
        echo
        if diff -ru ${disko} ${patched}; then
          echo "disko-patched is the same as disko"
          exit 1
        fi
      } | tee $out/report.txt
    '';

  # The themes of galago and router before and after flake.patch, which
  # must be the same files
  themesCompare = pkgs.runCommand "t3code-themes-compare" { } ''
    mkdir $out
    {
      for name in galago router; do
        case $name in
          galago) before=${themesOf base "galago"} after=${themesOf flake "galago"} ;;
          router) before=${themesOf base "router"} after=${themesOf flake "router"} ;;
        esac
        echo "$name before: $(cat $before/source)"
        echo "$name after:  $(cat $after/source)"
        cat $after/SHA256SUMS
        if diff $before/SHA256SUMS $after/SHA256SUMS; then
          echo "$name: the theme files are the same"
        else
          echo "$name: the theme files differ"
          exit 1
        fi
        echo
      done
    } | tee $out/report.txt
  '';
}
