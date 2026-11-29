# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Describes what nixosConfigurations.router of the flake at `flakePath`
# installs, as JSON for closures.py.  `part` selects one of three reports,
# so that an evaluation error in one does not lose the others: "main" for
# the definitions of environment.systemPackages and selected options,
# "enabled" for every enable option that is true, and "variants" for
# candidate packages without a graphical part.
{
  flakePath,
  part,
}:
let
  flake = builtins.getFlake flakePath;
  router = flake.nixosConfigurations.router;
  inherit (router) config options pkgs;
  inherit (pkgs) lib;

  try =
    x:
    let
      r = builtins.tryEval x;
    in
    if r.success then r.value else null;

  tryDeep =
    x:
    let
      r = builtins.tryEval (builtins.deepSeq x x);
    in
    if r.success then r.value else null;

  extraOutputs = config.environment.extraOutputsToInstall;

  # Store paths that pkgs.buildEnv links for a package, as system-path does
  installPaths =
    p:
    lib.unique (
      (
        if !(p.outputSpecified or false) && (p.meta.outputsToInstall or null) != null then
          map (o: p.${o}.outPath) p.meta.outputsToInstall
        else
          [ p.outPath ]
      )
      ++ lib.concatMap (o: if p ? ${o} then [ p.${o}.outPath ] else [ ]) extraOutputs
    );

  depName = x: if lib.isDerivation x then x.name or "?" else builtins.typeOf x;

  info =
    p:
    if !(lib.isDerivation p) then
      { error = "not a derivation: ${builtins.typeOf p}"; }
    else
      {
        name = try (p.name or null);
        pname = try (p.pname or null);
        version = try (p.version or null);
        # Not outPath, which would make toJSON print the set as that path
        out = try p.outPath;
        drvPath = try p.drvPath;
        outputs = tryDeep (lib.genAttrs (p.outputs or [ "out" ]) (o: p.${o}.outPath));
        outputsToInstall = tryDeep (p.meta.outputsToInstall or null);
        installPaths = tryDeep (installPaths p);
        priority = try (p.meta.priority or null);
        position = try (p.meta.position or null);
      };

  # Like info, with the names of the inputs of the derivation
  infoWithInputs =
    p:
    info p
    // (
      if lib.isDerivation p then
        {
          buildInputs = tryDeep (map depName (p.buildInputs or [ ]));
          propagatedBuildInputs = tryDeep (map depName (p.propagatedBuildInputs or [ ]));
          nativeBuildInputs = tryDeep (map depName (p.nativeBuildInputs or [ ]));
        }
      else
        { }
    );

  valueInfo =
    v:
    if lib.isDerivation v then
      { package = info v; }
    else if builtins.isList v then
      {
        list = map (
          x:
          if lib.isDerivation x then
            info x
          else if builtins.isAttrs x || builtins.isFunction x then
            { type = builtins.typeOf x; }
          else
            { value = toString x; }
        ) v;
      }
    else if builtins.isAttrs v then
      { attrNames = builtins.attrNames v; }
    else if builtins.isFunction v then
      { type = "lambda"; }
    else
      { value = v; };

  optionReport =
    path:
    let
      opt = lib.attrByPath path null options;
      value = builtins.tryEval (tryDeep (valueInfo opt.value));
    in
    if opt == null || !(lib.isOption opt) then
      { missing = true; }
    else
      {
        files = try (map toString opt.files);
        highestPrio = try (opt.highestPrio or null);
        result = if value.success then value.value else { error = true; };
      };

  selected = map (s: lib.splitString "." s) [
    "services.emacs.enable"
    "services.emacs.package"
    "programs.gnupg.agent.enable"
    "programs.gnupg.agent.pinentryPackage"
    "programs.vim.enable"
    "programs.vim.package"
    "programs.neovim.enable"
    "programs.neovim.package"
    "programs.neovim.finalPackage"
    "programs.git.package"
    "programs.git.lfs.package"
    "programs.tmux.enable"
    "programs.htop.package"
    "programs.nh.package"
    "programs.nix-index.package"
    "programs.direnv.package"
    "programs.direnv.nix-direnv.package"
    "fonts.packages"
    "fonts.enableDefaultPackages"
    "fonts.fontconfig.enable"
    "fonts.fontDir.enable"
    "xdg.portal.enable"
    "xdg.portal.extraPackages"
    "xdg.icons.enable"
    "xdg.mime.enable"
    "xdg.sounds.enable"
    "xdg.menus.enable"
    "xdg.autostart.enable"
    "gtk.iconCache.enable"
    "qt.enable"
    "security.polkit.enable"
    "security.polkit.package"
    "security.rtkit.enable"
    "services.pipewire.enable"
    "services.pipewire.alsa.enable"
    "services.pipewire.package"
    "services.pulseaudio.enable"
    "services.printing.enable"
    "services.printing.package"
    "services.printing.drivers"
    "services.printing.browsed.enable"
    "services.avahi.enable"
    "services.libinput.enable"
    "services.xserver.enable"
    "services.xserver.modules"
    "services.keyd.enable"
    "hardware.bluetooth.enable"
    "hardware.bluetooth.package"
    "hardware.acpilight.enable"
    "hardware.graphics.enable"
    "hardware.graphics.package"
    "hardware.graphics.extraPackages"
    "hardware.graphics.enable32Bit"
    "facter.detected.graphics.enable"
    "facter.detected.bluetooth.enable"
    "facter.detected.boot.graphics.kernelModules"
    "services.t3code.enable"
    "services.t3code.package"
    "services.rqbit.enable"
    "services.rqbit.package"
    "services.geoclue2.enable"
    "services.geoclue2.enableDemoAgent"
    "services.geoclue2.package"
    "services.automatic-timezoned.enable"
    "services.automatic-timezoned.package"
    "services.guix.package"
    "services.tailscale.package"
    "virtualisation.podman.package"
    "services.openssh.package"
    "services.dnsmasq.package"
    "programs.ssh.enableAskPassword"
    "programs.ssh.askPassword"
    "boot.plymouth.enable"
    "services.udisks2.enable"
    "services.upower.enable"
    "services.accounts-daemon.enable"
    "programs.dconf.enable"
    "i18n.inputMethod.enable"
    "services.speechd.enable"
    "programs.xwayland.enable"
    "services.gnome.gnome-keyring.enable"
    "services.flatpak.enable"
    "services.colord.enable"
    "networking.networkmanager.enable"
    "documentation.man.generateCaches"
    "services.dbus.packages"
    "services.udev.packages"
    "systemd.packages"
    "environment.pathsToLink"
    "environment.extraOutputsToInstall"
    "hardware.firmware"
  ];

  main = {
    systemPackages = map (d: {
      file = toString d.file;
      packages = map info d.value;
    }) options.environment.systemPackages.definitionsWithLocations;
    systemPackagesFinal = map (p: try p.outPath) config.environment.systemPackages;
    toplevel = {
      drvPath = config.system.build.toplevel.drvPath;
      out = config.system.build.toplevel.outPath;
    };
    userPackages = lib.mapAttrs (_: u: map info u.packages) (
      lib.filterAttrs (_: u: u.packages != [ ]) config.users.users
    );
    options = map (path: { option = lib.showOption path; } // optionReport path) selected;
  };

  # Options whose type mentions packages, directly under `parent`
  packageOptionsUnder =
    parent:
    let
      sub = try (lib.attrByPath parent null options);
    in
    if sub == null || !(builtins.isAttrs sub) then
      [ ]
    else
      lib.concatLists (
        lib.mapAttrsToList (
          n: o:
          let
            isOpt = try (lib.isOption o);
            desc = if isOpt == true then try (o.type.description or "") else null;
          in
          if
            desc != null
            && lib.hasInfix "package" desc
            && !(lib.hasInfix "attribute set" desc)
            && !(lib.hasInfix "function" desc)
          then
            let
              v = builtins.tryEval o.value;
              vals =
                if !v.success then
                  [ ]
                else if lib.isDerivation v.value then
                  [ v.value ]
                else if builtins.isList v.value then
                  builtins.filter lib.isDerivation v.value
                else
                  [ ];
            in
            [
              {
                option = lib.showOption (parent ++ [ n ]);
                files = try (map toString o.files);
                packages = map info vals;
              }
            ]
          else
            [ ]
        ) sub
      );

  /*
    Enable options that are true, among those with definitions.  Options
    left at their defaults are skipped, since some defaults fail with
    errors that tryEval cannot catch, such as those of hardware.nvidia,
    which is skipped as a whole.
  */
  skippedPrefixes = [
    [
      "hardware"
      "nvidia"
    ]
  ];

  enabledOptions =
    let
      go =
        path: o:
        let
          isOpt = try (lib.isOption o);
          files = if isOpt == true then try (map toString o.files) else null;
        in
        if builtins.any (prefix: lib.take (builtins.length prefix) path == prefix) skippedPrefixes then
          [ ]
        else if isOpt == true then
          (
            if path != [ ] && lib.last path == "enable" && files != null && files != [ ] then
              let
                v = builtins.tryEval (o.value or null);
              in
              if v.success && v.value == true then
                [
                  {
                    loc = lib.showOption path;
                    inherit files;
                    packageOptions = packageOptionsUnder (lib.init path);
                  }
                ]
              else
                [ ]
            else
              [ ]
          )
        else if builtins.isAttrs o && !(lib.isDerivation o) then
          lib.concatLists (
            lib.mapAttrsToList (
              n: v:
              let
                r = builtins.tryEval v;
              in
              if r.success then go (path ++ [ n ]) r.value else [ ]
            ) o
          )
        else
          [ ];
    in
    go [ ] (removeAttrs options [ "_module" ]);

  variantNames = [
    "ffmpeg"
    "ffmpeg-headless"
    "ffmpeg_7-headless"
    "ffmpeg_8-headless"
    "racket"
    "racket-minimal"
    "emacs"
    "emacs-nox"
    "emacs30-nox"
    "emacs-git"
    "emacs-git-nox"
    "emacs-unstable-nox"
    "temurin-bin"
    "temurin-jre-bin"
    "openjdk"
    "openjdk_headless"
    "jdk"
    "jdk_headless"
    "jdk21_headless"
    "jdk25"
    "jdk25_headless"
    "jdk21"
    "jre_headless"
    "jre_minimal"
    "jdt-language-server"
    "vim"
    "vim-full"
    "lilypond"
    "lilypond-unstable"
    "lilypond-unstable-with-fonts"
    "pipewire"
    "ghostscript"
    "ghostscript_headless"
    "cairo"
    "pango"
    "poppler-utils"
    "graphviz"
    "graphviz-nox"
    "imagemagick"
    "imagemagick_light"
    "gnupg"
    "pinentry-curses"
    "pinentry-tty"
    "git"
    "gitMinimal"
    "mesa"
    "geoclue2"
    "cups"
    "cups-filters"
    "keyd"
    "bluez"
    "acpilight"
    "libinput"
    "xf86-input-libinput"
    "t3code"
    "t3code.unwrapped"
    "rqbit"
    "ihaskell"
    "python3Packages.jupyter"
    "python3Packages.notebook"
    "dioxus-cli"
    "bacon"
    "guix"
    "tectonic"
    "pandoc"
    "gdb"
    "cmake"
    "cmakeMinimal"
    "sbcl"
    "guile"
    "steel"
    "steelix"
    "neovim"
    "neovim-unwrapped"
    "opencode"
    "claude-code"
    "glow"
    "devenv"
  ];

  variantFromName =
    n:
    let
      r = builtins.tryEval (lib.attrByPath (lib.splitString "." n) null pkgs);
    in
    if r.success && r.value != null then infoWithInputs r.value else { missing = true; };

  # Override `p` with `args`, or throw when it takes none of that name
  overrideChecked =
    p: args:
    let
      accepted = lib.functionArgs p.override;
      unknown = builtins.filter (a: !(accepted ? ${a})) (builtins.attrNames args);
    in
    if unknown == [ ] then
      p.override args
    else
      throw "${p.name} takes no ${builtins.concatStringsSep ", " unknown}";

  # Candidates that are not plain attributes of pkgs
  variantExprs = {
    # emacs-git without a toolkit, built from the src and patches of the
    # overridden emacs-git, which the emacs-git-nox of emacs-overlay lacks
    "emacs-git.override-nox" = overrideChecked pkgs.emacs-git {
      withNS = false;
      withX = false;
      withGTK3 = false;
      withWebP = false;
    };
    "temurin-bin.override-nogtk" = overrideChecked pkgs.temurin-bin { gtkSupport = false; };
    "jdt-language-server.override-jdk25_headless" = overrideChecked pkgs.jdt-language-server {
      jdk25 = pkgs.jdk25_headless;
    };
  };

  srcInfo = p: {
    src = try (toString (p.src.outPath or p.src));
    srcName = try (p.src.name or null);
    srcRev = try (p.src.rev or null);
    patches = tryDeep (map (x: baseNameOf (toString x)) (p.patches or [ ]));
  };

  variants = {
    byName = lib.genAttrs variantNames variantFromName;
    byExpr = lib.mapAttrs (
      _: v:
      let
        r = builtins.tryEval v;
      in
      if r.success then infoWithInputs r.value else { error = true; }
    ) variantExprs;
    emacsSources = lib.mapAttrs (_: srcInfo) {
      inherit (pkgs) emacs-git emacs-git-nox emacs-unstable;
      "emacs-git.override-nox" = variantExprs."emacs-git.override-nox";
    };
  };
in
{
  inherit main variants;
  enabled = enabledOptions;
}
.${part}
