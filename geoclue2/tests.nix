# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

/*
  Packages, system closures, and NixOS tests of geoclue2 in the nixpkgs
  tree at `nixpkgs`, which run.sh has patched with one variant or left
  as it is.  Every machine runs automatic-timezoned, with the static
  source of geoclue placed in Tokyo, so that a location resolves without
  a network and automatic-timezoned can set the time zone.
*/
{ nixpkgs }:
let
  pkgs = import nixpkgs {
    system = "x86_64-linux";
    config = { };
    overlays = [ ];
  };
  inherit (pkgs) lib;

  common = {
    services.automatic-timezoned.enable = true;
    # timedated asks polkit, which NixOS leaves off by default, and
    # automatic-timezoned only adds a rule for it
    security.polkit.enable = true;
    location = {
      latitude = 35.6764;
      longitude = 139.65;
    };
    services.geoclue2 = {
      enableStatic = true;
      staticAltitude = 40;
      staticAccuracy = 1000;
    };
    systemd.services.geoclue.environment.G_MESSAGES_DEBUG = "all";
  };

  machines = {
    # Module defaults, with the demo agent on
    agentOn = { };

    # Demo agent off, as first proposed for router
    agentOff.services.geoclue2.enableDemoAgent = false;

    # Demo agent off, with the agent that automatic-timezoned runs whitelisted
    agentOffWhitelisted.services.geoclue2 = {
      enableDemoAgent = false;
      whitelistedAgents = [ "geoclue-demo-agent" ];
    };

    # No whitelisted agent at all, which still leaves geoclue waiting in
    # GetClient for an agent of the user
    noAgents.services.geoclue2 = {
      enableDemoAgent = false;
      whitelistedAgents = [ ];
    };
  };

  # Installable systems of the same configurations, for their closures
  systems = lib.mapAttrs (
    _: machine:
    (import "${nixpkgs}/nixos/lib/eval-config.nix" {
      system = null;
      modules = [
        common
        machine
        {
          nixpkgs.hostPlatform = "x86_64-linux";
          boot.loader.grub.enable = false;
          fileSystems."/" = {
            device = "/dev/vda";
            fsType = "ext4";
          };
          system.stateVersion = lib.trivial.release;
        }
      ];
    }).config.system.build.toplevel
  ) machines;

  test = pkgs.testers.runNixOSTest {
    name = "geoclue2-automatic-timezoned";
    nodes = lib.mapAttrs (_: machine: {
      imports = [
        common
        machine
      ];
    }) machines;
    testScript = ''
      import json
      import time

      # Whether each machine should reach the time zone of Tokyo
      expected = {
          "agentOn": True,
          "agentOff": False,
          "agentOffWhitelisted": True,
          "noAgents": False,
      }
      by_name = {
          "agentOn": agentOn,
          "agentOff": agentOff,
          "agentOffWhitelisted": agentOffWhitelisted,
          "noAgents": noAgents,
      }
      units = "geoclue automatic-timezoned automatic-timezoned-geoclue-agent"
      journal_units = " ".join(f"-u {u}" for u in units.split())

      start_all()
      for m in by_name.values():
          m.wait_for_unit("multi-user.target")


      def tz(m):
          return m.succeed("timedatectl show -p Timezone --value").strip()


      def has(m, text):
          return m.execute(f"grep -qF '{text}' /tmp/report/journal")[0] == 0


      # Up to 90 seconds for the machines to reach Asia/Tokyo
      deadline = time.monotonic() + 90
      reached = {name: False for name in by_name}
      while time.monotonic() < deadline and not all(reached.values()):
          for name, m in by_name.items():
              reached[name] = reached[name] or tz(m) == "Asia/Tokyo"
          time.sleep(2)

      report: dict[str, dict[str, object]] = {}
      for name, m in by_name.items():
          m.succeed("mkdir -p /tmp/report")
          m.succeed(
              f"journalctl -b --no-pager -o short-monotonic {journal_units}"
              " > /tmp/report/journal"
          )
          m.execute(f"systemctl status --no-pager -l {units} > /tmp/report/status 2>&1")
          m.succeed("cp /etc/geoclue/geoclue.conf /tmp/report/geoclue.conf")
          m.succeed(
              "systemctl show -p ExecStart automatic-timezoned-geoclue-agent"
              " > /tmp/report/agent-execstart"
          )
          m.copy_from_machine("/tmp/report", name)
          report[name] = {
              "timezone": tz(m),
              "reachedTokyo": reached[name],
              "expected": expected[name],
              "waitingForAgent": has(m, "waiting for agent for user ID"),
              "noAgentDenial": has(m, "no agent for UID"),
              "agentRejected": has(m, "not allowed to act as agent"),
              "newAgent": has(m, "New agent for user ID"),
              "automaticTimezonedActive": m.execute("systemctl is-active automatic-timezoned")[1].strip(),
              "agentServiceActive": m.execute(
                  "systemctl is-active automatic-timezoned-geoclue-agent"
              )[1].strip(),
          }

      print(json.dumps(report, indent=2))
      with open(driver.out_dir / "report.json", "w") as f:
          json.dump(report, f, indent=2)

      for name, r in report.items():
          assert r["reachedTokyo"] == r["expected"], f"{name}: {r}"
      for name in ["agentOff", "noAgents"]:
          assert report[name]["waitingForAgent"], f"{name}: {report[name]}"
    '';
  };
in
{
  inherit systems test;
  upstreamTest = pkgs.nixosTests.geoclue2;
  inherit (pkgs) geoclue2 geoclue2-with-demo-agent gtk3;
}
