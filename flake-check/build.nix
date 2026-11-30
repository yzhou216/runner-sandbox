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
  inherit (pkgs) lib;

  sides = {
    inherit base;
    candidate = flake;
  };

  # Settings of a machine that the series moves or turns off, with the
  # derivations of its system, read in one evaluation of both trees so
  # that the impure fetches of the flake resolve alike for both
  factsOf =
    tree: name:
    let
      c = tree.nixosConfigurations.${name}.config;
      drv = d: builtins.unsafeDiscardStringContext d.drvPath;
    in
    {
      toplevel = drv c.system.build.toplevel;
      diskoScript = drv c.system.build.diskoScript;
      userGroups = c.users.users.yiyu.extraGroups;
      polkit = c.security.polkit.enable;
      polkitRules = c.security.polkit.extraConfig;
      rtkit = c.security.rtkit.enable;
      alsa = c.services.pipewire.alsa.enable;
      printing = c.services.printing.enable;
      colord = c.services.colord.enable;
      libinput = c.services.libinput.enable;
      bluetooth = c.hardware.bluetooth.enable;
      acpilight = c.hardware.acpilight.enable;
      facterGraphics = c.facter.detected.graphics.enable;
      graphics = c.hardware.graphics.enable;
      initrdModules = c.boot.initrd.kernelModules;
      keyd = c.services.keyd.enable;
      automaticTimezoned = c.services.automatic-timezoned.enable;
      geoclue = c.services.geoclue2.enable;
      users = lib.attrNames (lib.filterAttrs (_: u: u.enable or true) c.users.users);
      groups = lib.attrNames c.users.groups;
      bcachefsModule = drv c.boot.bcachefs.modulePackage;
    };

  line =
    name: key:
    let
      b = (factsOf base name).${key};
      c = (factsOf flake name).${key};
    in
    if b == c then
      "${name}.${key}: same, ${builtins.toJSON c}\n"
    else
      "${name}.${key}: DIFFERS\n  base:      ${builtins.toJSON b}\n  candidate: ${builtins.toJSON c}\n";

  # The t3code-modus-themes that the t3code service of a machine
  # installs before it starts, built with the Emacs of its daemon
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

  /*
    The system of a machine without the out-of-tree kernel module of
    bcachefs, which fails to build against Linux 7.4-rc4 on the base as
    well, so that both trees build.  The module is the same derivation
    in both trees, so the closures differ as the systems do.
  */
  buildableOf =
    tree: name:
    (tree.nixosConfigurations.${name}.extendModules {
      modules = [
        {
          boot.bcachefs.modulePackage = lib.mkForce pkgs.emptyDirectory;
          boot.initrd.allowMissingModules = true;
        }
      ];
    }).config.system.build.toplevel;

  # The runtime closure of the buildable system of a machine
  closureOf = tree: name: pkgs.closureInfo { rootPaths = [ (buildableOf tree name) ]; };
in
{
  # The settings and derivations of galago and router before and after
  # flake.patch
  evalCompare = pkgs.writeTextDir "report.txt" (
    lib.concatMapStrings (name: lib.concatMapStrings (line name) (lib.attrNames (factsOf flake name))) [
      "galago"
      "router"
    ]
  );

  # The themes of router before and after flake.patch, built with the
  # Emacs of its daemon, which must be the same files
  themesRouter = pkgs.runCommand "t3code-themes-router" { } ''
    mkdir $out
    {
      before=${themesOf base "router"} after=${themesOf flake "router"}
      echo "router before: $(cat $before/source)"
      echo "router after:  $(cat $after/source)"
      echo "emacs of the daemon: ${flake.nixosConfigurations.router.config.services.emacs.package}"
      ls $after
      cat $after/SHA256SUMS
      if diff $before/SHA256SUMS $after/SHA256SUMS; then
        echo "router: the theme files are the same"
      else
        echo "router: the theme files differ"
        exit 1
      fi
    } | tee $out/report.txt
  '';

  # Why packages that the series moves out of router remain in its
  # closure: the paths that refer to them, and a chain from the system
  routerWhy =
    let
      top = side: buildableOf sides.${side} "router";
      info = side: closureOf sides.${side} "router";
    in
    pkgs.runCommand "router-closure-why" { nativeBuildInputs = [ pkgs.python3 ]; } ''
      mkdir $out
      python3 ${./closure-why.py} ${info "base"} ${top "base"} ${info "candidate"} ${top "candidate"} \
        '^cups-' '^bluez' '^mesa' '^libglvnd' '^libinput' '^colord' '^rtkit' '^acpilight' \
        '^polkit-' '^automatic-timezoned' '^keyd' | tee $out/report.txt
    '';

  # The runtime closure of router before and after flake.patch, without
  # the module of bcachefs: its size, and the packages and udev rules
  # that the series moves out of it
  routerClosure = pkgs.runCommand "router-closure-compare" { } ''
    mkdir $out
    {
      ${lib.concatMapStrings
        (side: ''
          info=${closureOf sides.${side} "router"}
          top=${buildableOf sides.${side} "router"}
          echo "${side}: $top"
          echo "  store paths: $(wc -l <$info/store-paths)"
          echo "  NAR size: $(cat $info/total-nar-size) bytes"
          for name in rtkit cups colord bluez libinput acpilight mesa libgbm libglvnd polkit automatic-timezoned geoclue keyd; do
            hits=$(grep -E -- "^/nix/store/[a-z0-9]{32}-$name" $info/store-paths | sed -E 's|^/nix/store/[a-z0-9]{32}-||' | sort | tr '\n' ' ' || true)
            echo "  $name: ''${hits:-none}"
          done
          echo "  udev rules: $(ls $top/etc/udev/rules.d | grep -i -E 'libinput|colord|bluez|bluetooth|backlight|keyd|uinput' | tr '\n' ' ' || true)"
          echo "  opengl driver: $(grep -r -l opengl-driver $top/etc/tmpfiles.d 2>/dev/null | tr '\n' ' ')"
          sed -E 's|^/nix/store/[a-z0-9]{32}-||' $info/store-paths | sort >$out/${side}.names
          cp $info/store-paths $out/${side}.store-paths
          echo
        '')
        [
          "base"
          "candidate"
        ]
      }
      echo "Store paths only in base, by name:"
      comm -23 $out/base.names $out/candidate.names
      echo
      echo "Store paths only in the candidate, by name:"
      comm -13 $out/base.names $out/candidate.names
    } | tee $out/report.txt
  '';
}
