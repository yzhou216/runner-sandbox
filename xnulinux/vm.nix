# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# NixOS VM on linuxPackages_latest with fki.ko and xnu.ko built from two
# xnulinux trees, upstream's HEAD (/etc/xnulinux/head) and the fix
# (/etc/xnulinux/fix), and the free kernel collection as firmware.  At boot,
# check.sh runs the case named by xnucase= on the kernel command line, writes
# its results to $XNU_OUT on the host and powers the VM off.
{
  nixpkgs,
  head,
  fix,
  kc,
  disk,
  rootUuid,
}:
let
  pkgs = import nixpkgs { system = "aarch64-linux"; };
  kernelPackages = pkgs.linuxPackages_latest;

  # As linuxPackages.xnulinux in Nixpkgs builds them
  modules =
    name: src:
    kernelPackages.callPackage (
      {
        stdenv,
        kernel,
        kernelModuleMakeFlags,
      }:
      stdenv.mkDerivation {
        pname = "xnulinux-${name}";
        version = "0";
        inherit src;
        nativeBuildInputs = kernel.moduleBuildDependencies;
        makeFlags = kernelModuleMakeFlags ++ [
          "-C"
          "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
          "INSTALL_MOD_PATH=${placeholder "out"}"
        ];
        buildPhase = ''
          make $makeFlags M="$PWD/fki-ko" modules
          make $makeFlags M="$PWD/xnu-ko" KBUILD_EXTRA_SYMBOLS="$PWD/fki-ko/Module.symvers" modules
        '';
        installPhase = ''
          make $makeFlags M="$PWD/fki-ko" modules_install
          make $makeFlags M="$PWD/xnu-ko" modules_install
        '';
      }
    ) { };

  nixos = import "${nixpkgs}/nixos/lib/eval-config.nix" {
    system = "aarch64-linux";
    modules = [
      "${nixpkgs}/nixos/modules/virtualisation/qemu-vm.nix"
      (
        { pkgs, ... }:
        {
          system.stateVersion = "26.05";
          boot.kernelPackages = kernelPackages;
          # Linux keeps the first 4 GiB of the VM's 8, and fki.ko's carve-out
          # is the memory above it
          boot.kernelParams = [
            "mem=4G"
            "nokaslr"
            "log_buf_len=128M"
          ];
          hardware.firmware = [
            (pkgs.runCommand "xnulinux-kc-free" { } ''
              install -Dm644 ${kc} $out/lib/firmware/xnu/kc-free.bin
            '')
          ];
          environment.etc = {
            "xnulinux/head".source = modules "head" head;
            "xnulinux/fix".source = modules "fix" fix;
            "xnulinux/pd.img".source = disk;
            "xnulinux/root-uuid".text = rootUuid;
          };
          virtualisation = {
            memorySize = 8192;
            cores = 4;
            diskSize = 4096;
            graphics = false;
            sharedDirectories.out = {
              source = ''"$XNU_OUT"'';
              target = "/out";
              writable = true;
            };
          };
          systemd.services.xnu-check = {
            wantedBy = [ "multi-user.target" ];
            after = [ "multi-user.target" ];
            path = with pkgs; [
              bash
              kmod
              util-linux
              gnugrep
              gnused
              coreutils
              findutils
              systemd
            ];
            serviceConfig = {
              Type = "oneshot";
              StandardOutput = "journal+console";
              StandardError = "journal+console";
            };
            script = ''
              rc=0; ${pkgs.bash}/bin/bash ${./check.sh} || rc=$?
              echo "$rc" > /out/status || echo "status: $rc"
              sync
              systemctl poweroff --force --force
            '';
          };
        }
      )
    ];
  };
in
nixos.config.system.build.vm
