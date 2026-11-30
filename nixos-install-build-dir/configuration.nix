# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

/*
  Tiny system for nixos-install, with one derivation that has to build
  locally: its name is unique to each install, it reports where it
  builds, and it writes @SIZE@ MiB into its build directory, more than
  the tmpfs at / of the live system holds.  test.sh fills in the
  placeholders.
*/
{ pkgs, ... }:
{
  fileSystems."/" = {
    device = "/dev/disk/by-label/target";
    fsType = "ext4";
  };
  boot.loader.grub.enable = false;
  documentation.enable = false;
  system.stateVersion = "26.05";

  environment.etc."build-dir-probe".source = pkgs.runCommand "build-dir-probe-@NONCE@" { } ''
    {
      echo "probe: pwd=$(pwd)"
      echo "probe: TMPDIR=''${TMPDIR-unset}"
      echo "probe: NIX_BUILD_TOP=''${NIX_BUILD_TOP-unset}"
      echo "probe: fstype=$(stat -f -c %T .)"
      echo "probe: mountinfo=$(grep " $(pwd) " /proc/self/mountinfo || echo none)"
      echo "probe: df=$(df -m . | tail -n 1)"
    } | tee report >&2
    echo "probe: writing @SIZE@ MiB" >&2
    dd if=/dev/zero of=big bs=1M count=@SIZE@ status=none
    echo "probe: wrote @SIZE@ MiB" >&2
    # Time for the sampler of test.sh to see the file
    sleep 20
    rm big
    mkdir "$out"
    mv report "$out"/
  '';
}
