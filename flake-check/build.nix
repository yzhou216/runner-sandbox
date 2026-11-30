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
  pkgs = flake.inputs.nixpkgs.legacyPackages.x86_64-linux;
  inherit (pkgs) lib;

  machines = [
    "galago"
    "router"
    "bcachefs-iso"
  ];

  path = x: builtins.unsafeDiscardStringContext (toString x);
  # Store path of a file that a derivation takes, as Nix copies it
  stored = x: builtins.unsafeDiscardStringContext "${x}";
  bool = lib.boolToString;

  # The settings of a machine that the commits under test touch, as text
  # that names store paths without building them
  settingsOf =
    tree: name:
    let
      c = tree.nixosConfigurations.${name}.config;
      m = c.boot.bcachefs.modulePackage;
      etcText = f: if c.environment.etc ? ${f} then c.environment.etc.${f}.text else "absent";
      ts = c.services.tailscale;
    in
    ''
      kernel: ${c.boot.kernelPackages.kernel.version}
      bcachefs module: ${path m.drvPath}
      bcachefs module patches: ${lib.concatMapStringsSep " " stored m.patches}
      bcachefs module meta.broken: ${bool (m.meta.broken or false)}
      iwd enable: ${bool c.networking.wireless.iwd.enable}
      iwd settings: ${builtins.toJSON c.networking.wireless.iwd.settings}
      iwd main.conf: ${
        if c.environment.etc ? "iwd/main.conf" then
          path c.environment.etc."iwd/main.conf".source
        else
          "absent"
      }
      networkmanager: ${bool c.networking.networkmanager.enable} ${c.networking.networkmanager.wifi.backend}
      openssh: ${bool c.services.openssh.enable} PermitRootLogin=${
        toString (c.services.openssh.settings.PermitRootLogin or "unset")
      }
      git: ${bool c.programs.git.enable}
      neovim module: ${bool c.programs.neovim.enable}
      /share/nvim in pathsToLink: ${bool (lib.elem "/share/nvim" c.environment.pathsToLink)}
      bcachefs-tools in systemPackages: ${
        toString (lib.count (p: (p.pname or "") == "bcachefs-tools") c.environment.systemPackages)
      }
      tailscale: enable=${bool ts.enable} useRoutingFeatures=${ts.useRoutingFeatures} extraSetFlags=${toString ts.extraSetFlags}
      emacs of the daemon: ${path c.services.emacs.package.drvPath}
      overlays: ${toString (builtins.length c.nixpkgs.overlays)}
      snapper configs: ${toString (builtins.attrNames c.services.snapper.configs)}
      /etc/snapper/configs/home:
      ${etcText "snapper/configs/home"}
      /etc/sysconfig/snapper:
      ${etcText "sysconfig/snapper"}
    '';

  # /etc/iwd/main.conf of a machine, built
  mainConf =
    tree: name:
    let
      etc = tree.nixosConfigurations.${name}.config.environment.etc;
    in
    if etc ? "iwd/main.conf" then etc."iwd/main.conf".source else pkgs.writeText "absent" "absent\n";

  isoConfig = flake.nixosConfigurations.bcachefs-iso.config;
in
{
  # The settings of each machine before and after flake.patch, with
  # their differences, and /etc/iwd/main.conf as built
  configReport = pkgs.runCommand "config-report" { } ''
    mkdir $out
    {
      ${lib.concatMapStrings (name: ''
        echo "== ${name}"
        before=${pkgs.writeText "${name}-before" (settingsOf base name)}
        after=${pkgs.writeText "${name}-after" (settingsOf flake name)}
        if diff -u "$before" "$after" >diff.txt; then
          echo "settings: the same"
        else
          echo "settings: differ"
          tail -n +3 diff.txt
        fi
        echo "-- after:"
        cat "$after"
        echo "-- /etc/iwd/main.conf before:"
        cat ${mainConf base name}
        echo "-- /etc/iwd/main.conf after:"
        cat ${mainConf flake name}
        echo
      '') machines}
    } | tee $out/report.txt
  '';

  # The files and links of the system path of router and bcachefs-iso
  # before and after flake.patch
  systemPathCompare = pkgs.runCommand "system-path-compare" { } ''
    mkdir $out
    list() { (cd "$1" && find . -printf '%p -> %l\n' | LC_ALL=C sort); }
    {
      ${lib.concatMapStrings (
        name:
        let
          before = base.nixosConfigurations.${name}.config.system.path;
          after = flake.nixosConfigurations.${name}.config.system.path;
        in
        ''
          echo "== ${name}"
          echo "before: ${before}"
          echo "after:  ${after}"
          list ${before} >before.txt
          list ${after} >after.txt
          echo "entries: $(wc -l <before.txt) before, $(wc -l <after.txt) after"
          if diff before.txt after.txt >diff.txt; then
            echo "the same files and links"
          else
            cat diff.txt
          fi
          echo "bin/nvim before: $(readlink ${before}/bin/nvim)"
          echo "bin/nvim after:  $(readlink ${after}/bin/nvim)"
          echo
        ''
      ) [ "router" "bcachefs-iso" ]}
    } | tee $out/report.txt
  '';

  # The bcachefs module of bcachefs-iso, its vermagic, and its place in
  # the module tree of the image
  isoModuleReport =
    let
      m = isoConfig.boot.bcachefs.modulePackage;
      tree = isoConfig.system.modulesTree;
    in
    pkgs.runCommand "bcachefs-iso-module-report" { nativeBuildInputs = [ pkgs.kmod ]; } ''
      mkdir $out
      {
        echo "kernel: ${isoConfig.boot.kernelPackages.kernel.version} (${isoConfig.boot.kernelPackages.kernel.modDirVersion})"
        echo "module: ${m}"
        echo "patches: ${lib.concatMapStringsSep " " stored m.patches}"
        echo "meta.broken: ${bool (m.meta.broken or false)}"
        find ${m} -name 'bcachefs.ko*' | while read -r ko; do
          echo "$ko"
          echo "  vermagic: $(modinfo -F vermagic "$ko")"
          echo "  depends: $(modinfo -F depends "$ko")"
        done
        echo "module tree: ${tree}"
        find -L ${tree} -name 'bcachefs.ko*'
        grep -E '(^|/)bcachefs\.ko' ${tree}/lib/modules/*/modules.dep
      } | tee $out/report.txt
    '';
}
