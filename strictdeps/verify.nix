# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds every attribute listed in verify/<batch>.txt from the nixpkgs fork
# commit treeRev, which holds the strictDeps fixes, and compares each result
# with the cached build of the nixpkgs-unstable commit chanRev the fixes
# start from, as probe.nix does, and also compares the shebang lines of
# executable files, which a wrapper that keeps the bash reference can hide.
# Attributes that do not evaluate on this system are left out.
{
  batch,
  treeRev,
  chanRev,
  # Build with overrideAttrs { strictDeps = true; }, for packages without a fix
  override ? false,
  # Reverse probe: build with overrideAttrs { strictDeps = false; }, for packages
  # that are strict on chanRev; the left side of each diff is then the cached
  # strict build and the right side the lax variant
  relax ? false,
  # Also build with __structuredAttrs = true
  structured ? false,
  # nixpkgs fork commit with fixed setup hooks: build each package from treeRev
  # with those hooks swapped into its inputs, so that only the package and
  # the hooks rebuild
  hookRev ? "",
  system ? builtins.currentSystem,
}:
let
  config = {
    allowUnfree = true;
    allowInsecurePredicate = _: true;
  };
  fixed = import (builtins.fetchTarball "https://github.com/yzhou216/nixpkgs/archive/${treeRev}.tar.gz") {
    inherit config system;
  };
  chan = import (builtins.fetchTarball "https://github.com/NixOS/nixpkgs/archive/${chanRev}.tar.gz") {
    inherit config system;
  };
  inherit (chan) lib;

  get = set: a: lib.getAttrFromPath (lib.splitString "." a) set;
  evaluates = a: (builtins.tryEval (get fixed a).drvPath).success && (builtins.tryEval (get chan a).drvPath).success;

  attrs = lib.filter evaluates (
    lib.filter (a: a != "") (lib.splitString "\n" (builtins.readFile (./verify + "/${batch}.txt")))
  );

  outs = d: map (o: d.${o}) d.outputs;

  hookSrc = builtins.fetchTarball "https://github.com/yzhou216/nixpkgs/archive/${hookRev}.tar.gz";
  hookPairs =
    let
      f = fixed;
      npm = f.callPackage (hookSrc + "/pkgs/build-support/node/build-npm-package/hooks") { };
      yarn = f.callPackages (hookSrc + "/pkgs/build-support/node/fetch-yarn-deps") { };
      octave = f.callPackage (hookSrc + "/pkgs/development/interpreters/octave/hooks") { };
      tcl = f.makeSetupHook {
        name = "tcl-package-hook";
        propagatedBuildInputs = [ f.buildPackages.makeBinaryWrapper ];
      } (hookSrc + "/pkgs/development/interpreters/tcl/tcl-package-hook.sh");
    in
    [
      [ f.versionCheckHook (f.callPackage (hookSrc + "/pkgs/by-name/ve/versionCheckHook/package.nix") { }) ]
      [ f.patchPpdFilesHook (f.callPackage (hookSrc + "/pkgs/by-name/pa/patchPpdFilesHook/package.nix") { }) ]
      [ f.yarnBuildHook yarn.yarnBuildHook ]
      [ f.npmHooks.npmConfigHook npm.npmConfigHook ]
      [ f.npmHooks.npmBuildHook npm.npmBuildHook ]
      [ f.npmHooks.npmInstallHook npm.npmInstallHook ]
      [ f.octavePackages.writeRequiredOctavePackagesHook octave.writeRequiredOctavePackagesHook ]
      [ f.tcl.tclPackageHook tcl ]
      [ f.tcl-8_6.tclPackageHook tcl ]
      [ f.meson (f.meson.overrideAttrs { setupHook = hookSrc + "/pkgs/by-name/me/meson/setup-hook.sh"; }) ]
      [
        f.copyPkgconfigItems
        (f.makeSetupHook { name = "copy-pkg-config-items-hook"; } (
          hookSrc + "/pkgs/build-support/setup-hooks/copy-pkgconfig-items.sh"
        ))
      ]
    ];
  swap =
    x:
    let
      m = lib.findFirst (p: (builtins.elemAt p 0).drvPath == x.drvPath) null hookPairs;
    in
    if lib.isDerivation x && m != null then builtins.elemAt m 1 else x;
  hookLists = [ "nativeBuildInputs" "buildInputs" "nativeCheckInputs" "nativeInstallCheckInputs" ];
  swapHooks =
    d:
    let
      s = d.overrideAttrs (o: lib.genAttrs (lib.filter (n: o ? ${n}) hookLists) (n: map swap o.${n}));
    in
    if hookRev == "" then
      d
    else if s.drvPath == d.drvPath then
      throw "verify.nix: no hook swapped in ${d.name}"
    else
      s;

  variant =
    a:
    (swapHooks (get fixed a)).overrideAttrs (
      lib.optionalAttrs override { strictDeps = true; }
      // lib.optionalAttrs relax { strictDeps = false; }
      // lib.optionalAttrs structured { __structuredAttrs = true; }
    );

  cmp =
    a:
    let
      lax = get chan a;
      strict = variant a;
    in
    chan.runCommand "strictdeps-cmp-${lib.replaceStrings [ "." ] [ "-" ] a}"
      {
        __structuredAttrs = true;
        exportReferencesGraph = {
          laxGraph = outs lax;
          strictGraph = outs strict;
        };
        laxOuts = lib.genAttrs lax.outputs (o: "${lax.${o}}");
        strictOuts = lib.genAttrs strict.outputs (o: "${strict.${o}}");
        nativeBuildInputs = [ chan.buildPackages.jq ];
        strictFlag = lib.boolToString (strict.strictDeps or false);
        attrName = a;
      }
      ''
        out=''${outputs[out]}
        norm() { sed -E 's|/nix/store/[a-z0-9]{32}-||'; }
        refs() {
          jq -r --arg g "$1" --arg o "$2" \
            '(.[$o] | [.[]]) as $paths
             | .[$g][] | select(.path as $p | $paths | index($p))
             | .references[]' "$NIX_ATTRS_JSON_FILE" | norm | sort -u
        }
        # First line of every executable file that starts with #!
        shebangs() {
          [ -d "$1" ] || { awk 'FNR == 1 { if (/^#!/) print ". " substr($0, 1, 150); nextfile }' "$1" | norm; return; }
          (cd "$1" && find . -type f -perm -u=x -print0 | sort -z |
            xargs -0 -r awk 'FNR == 1 { if (/^#!/) print FILENAME ": " substr($0, 1, 150); nextfile }') | norm
        }
        refs laxGraph laxOuts > lax-refs
        refs strictGraph strictOuts > strict-refs
        {
          echo "== $attrName strictDeps $strictFlag"
          echo "== $attrName references (lax vs strict)"
          diff lax-refs strict-refs || true
          for o in $(jq -r '.laxOuts | keys[]' "$NIX_ATTRS_JSON_FILE"); do
            [ "$o" = debug ] && continue
            l=$(jq -r --arg o "$o" '.laxOuts[$o]' "$NIX_ATTRS_JSON_FILE")
            s=$(jq -r --arg o "$o" '.strictOuts[$o] // empty' "$NIX_ATTRS_JSON_FILE")
            [ -n "$s" ] || { echo "> missing output $o"; continue; }
            # A single-file output (a source tarball, a script) has no tree to list
            files() { if [ -d "$1" ]; then (cd "$1" && find . -printf '%y %P\n' | sort); else echo "f (single file)"; fi; }
            files "$l" > lax-files
            files "$s" > strict-files
            echo "== $attrName files of output $o (lax vs strict)"
            diff lax-files strict-files | head -n 60 || true
            shebangs "$l" > lax-shebangs
            shebangs "$s" > strict-shebangs
            echo "== $attrName shebangs of executables in output $o (lax vs strict)"
            diff lax-shebangs strict-shebangs | head -n 60 || true
          done
        } > report
        if grep -q '^[<>]' report; then
          sed 's/^/STRICTDEPS-DIFF /' report
        else
          echo "STRICTDEPS-SAME $attrName"
        fi
        mkdir -p "$out"
        cp report lax-refs strict-refs "$out"/
      '';
in
{
  # A list, since nix-build skips attribute names that contain dots
  probes = map cmp attrs;
  info = lib.genAttrs attrs (a: {
    strict = (variant a).drvPath;
    cmp = (cmp a).drvPath;
    cmpOut = (cmp a).outPath;
  });
}
