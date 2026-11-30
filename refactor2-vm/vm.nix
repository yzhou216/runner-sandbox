# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Virtual machines of the candidate flake, each with a probe service
# that reports to the serial console and then powers the machine off:
#
# - router: vmWithDisko of router, which boots the bcachefs layout of
#   disko from its images;
# - iso: the configuration of bcachefs-iso, with its kernel and its
#   bcachefs module, as a plain QEMU virtual machine.
{ flakePath }:
let
  flake = builtins.getFlake flakePath;

  # Writes the report of a probe between markers to the journal, the
  # console, and /tmp/shared/probe.txt, which is $SHARED_DIR on the
  # host, then powers off
  probe =
    { pkgs, ... }:
    name: packages: script: {
      virtualisation = {
        memorySize = 4096;
        cores = 2;
        graphics = false;
      };

      systemd.services.probe = {
        description = "Probe of ${name} for the sandbox";
        wantedBy = [ "multi-user.target" ];
        after = [ "multi-user.target" ];
        path = packages;
        serviceConfig = {
          Type = "oneshot";
          StandardOutput = "journal+console";
          StandardError = "journal+console";
        };
        script = ''
          set +e
          # What the machine installs, besides the path of this service
          PATH=$PATH:/run/wrappers/bin:/run/current-system/sw/bin
          # Let the services of the machine settle
          sleep 45
          report() {
            echo "\$ $*"
            "$@" 2>&1
            echo "(status $?)"
          }
          unit() {
            echo "PROBE unit $1: $(systemctl is-active "$1") $(systemctl show -p SubState --value "$1")"
          }
          {
            echo "PROBE-BEGIN ${name}"
            report uname -r
            report systemctl --failed --no-legend --no-pager
            ${script}
            echo "PROBE-END ${name}"
          } 2>&1 | tee /tmp/shared/probe.txt
          sync
          systemctl poweroff
        '';
      };
    };

  router =
    (flake.nixosConfigurations.router.extendModules {
      modules = [
        (
          { pkgs, ... }@args:
          {
            virtualisation.vmVariantWithDisko = probe args "router" (
              with pkgs;
              [
                systemd
                coreutils
                util-linux
                gnugrep
                kmod
                iproute2
                snapper
                bcachefs-tools
                tailscale
              ]
            ) ''
              for u in iwd.service tailscaled.service makima.service snapperd.service \
                snapper-timeline.timer snapper-cleanup.timer dhcpcd.service; do
                unit "$u"
              done
              echo "PROBE vermagic: $(modinfo -F vermagic bcachefs)"
              report findmnt -t bcachefs -o TARGET,SOURCE,OPTIONS
              report cat /etc/iwd/main.conf
              report cat /etc/snapper/configs/home
              report cat /etc/sysconfig/snapper
              report snapper -c home create -d sandbox-probe
              report snapper -c home list
              report tailscale status
              report systemctl show -p ExecStart --value tailscaled.service
              report journalctl -b -u makima.service -o cat --no-pager -n 20
            '';
          }
        )
      ];
    }).config.system.build.vmWithDisko;

  iso =
    (flake.nixosConfigurations.bcachefs-iso.extendModules {
      modules = [
        (
          {
            lib,
            pkgs,
            modulesPath,
            ...
          }@args:
          {
            imports = [ (modulesPath + "/virtualisation/qemu-vm.nix") ];
            config = lib.mkMerge [
              (probe args "bcachefs-iso" (
                with pkgs;
                [
                  systemd
                  coreutils
                  util-linux
                  gnugrep
                  kmod
                  which
                ]
              ) ''
                for u in sshd.service NetworkManager.service iwd.service; do
                  unit "$u"
                done
                report modprobe bcachefs
                echo "PROBE vermagic: $(modinfo -F vermagic bcachefs)"
                echo "PROBE bcachefs in /proc/filesystems: $(grep -cw bcachefs /proc/filesystems)"
                for p in git bcachefs nvim tmux disko; do
                  echo "PROBE command $p: $(command -v "$p" || echo missing)"
                done
                report cat /etc/iwd/main.conf
                truncate -s 1G /tmp/bcachefs.img
                dev=$(losetup -f --show /tmp/bcachefs.img)
                report bcachefs format "$dev"
                mkdir -p /mnt/probe
                report mount -t bcachefs "$dev" /mnt/probe
                echo probe >/mnt/probe/file && echo "PROBE bcachefs write: $(cat /mnt/probe/file)"
                report bcachefs fs usage /mnt/probe
                report umount /mnt/probe
              '')
              { virtualisation.diskSize = 4096; }
            ];
          }
        )
      ];
    }).config.system.build.vm;
in
{
  inherit router iso;
}
