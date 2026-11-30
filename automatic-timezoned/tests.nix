# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

/*
  NixOS test of automatic-timezoned in the nixpkgs tree at `nixpkgs`,
  which run.sh has checked out for one variant: `base`, `demo-agent`,
  `polkit`, or `both`.  Every machine runs automatic-timezoned with the
  static source of geoclue placed in Tokyo, so that a location resolves
  without a network.  The test fails unless each machine reaches the time
  zone of Tokyo exactly when the variant should let it, and fails for the
  expected reason otherwise.
*/
{ nixpkgs, variant }:
let
  pkgs = import nixpkgs {
    system = "x86_64-linux";
    config = { };
    overlays = [ ];
  };
  inherit (pkgs) lib;

  common = {
    services.automatic-timezoned.enable = true;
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
    # Nothing but automatic-timezoned, so nothing enables polkit
    defaults = { };

    # polkit on, geoclue2 at its defaults with the demo agent on
    polkitOn.security.polkit.enable = true;

    # polkit on, demo agent off
    agentOff = {
      security.polkit.enable = true;
      services.geoclue2.enableDemoAgent = false;
    };

    # GNOME, which enables polkit and turns the demo agent off
    gnome = {
      services.desktopManager.gnome.enable = true;
      services.gnome = {
        core-apps.enable = false;
        core-developer-tools.enable = false;
        games.enable = false;
      };
      virtualisation.memorySize = 2048;
    };
  };

  # Whether each machine should reach Asia/Tokyo in each variant, and why
  # not otherwise: polkit for the missing polkit, agent for the agent that
  # geoclue does not accept
  expected =
    {
      base = {
        defaults = "polkit";
        polkitOn = "ok";
        agentOff = "agent";
        gnome = "agent";
      };
      demo-agent = {
        defaults = "polkit";
        polkitOn = "ok";
        agentOff = "ok";
        gnome = "ok";
      };
      polkit = {
        defaults = "ok";
        polkitOn = "ok";
        agentOff = "agent";
        gnome = "agent";
      };
      both = {
        defaults = "ok";
        polkitOn = "ok";
        agentOff = "ok";
        gnome = "ok";
      };
    }
    .${variant};
in
pkgs.testers.runNixOSTest {
  name = "automatic-timezoned-${variant}";
  nodes = lib.mapAttrs (_: machine: {
    imports = [
      common
      machine
    ];
  }) machines;
  testScript = ''
    import json
    import time

    expected = json.loads('${builtins.toJSON expected}')
    by_name = {
        "defaults": defaults,
        "polkitOn": polkitOn,
        "agentOff": agentOff,
        "gnome": gnome,
    }
    units = "geoclue automatic-timezoned automatic-timezoned-geoclue-agent polkit"
    journal_units = " ".join(f"-u {u}" for u in units.split())

    start_all()
    for m in by_name.values():
        m.wait_for_unit("multi-user.target")


    def tz(m):
        return m.succeed("timedatectl show -p Timezone --value").strip()


    def has(m, text):
        return m.execute(f"grep -qF '{text}' /tmp/report/journal")[0] == 0


    # Up to 120 seconds for the machines to reach Asia/Tokyo
    deadline = time.monotonic() + 120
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
        m.copy_from_machine("/tmp/report", name)
        report[name] = {
            "expected": expected[name],
            "timezone": tz(m),
            "reachedTokyo": reached[name],
            "whitelist": m.succeed("grep '^whitelist=' /etc/geoclue/geoclue.conf").strip(),
            "polkitActive": m.execute("systemctl is-active polkit")[1].strip(),
            "newAgent": has(m, "New agent for user ID"),
            "agentRejected": has(m, "not allowed to act as agent"),
            "waitingForAgent": has(m, "waiting for agent for user ID"),
            "accessDenied": has(m, "Failed to set the timezone: org.freedesktop.DBus.Error.AccessDenied"),
            "noReply": has(m, "org.freedesktop.DBus.Error.NoReply"),
            "automaticTimezonedActive": m.execute("systemctl is-active automatic-timezoned")[1].strip(),
        }

    print(json.dumps(report, indent=2))
    with open(driver.out_dir / "report.json", "w") as f:
        json.dump(report, f, indent=2)

    for name, r in report.items():
        if r["expected"] == "ok":
            assert r["reachedTokyo"], f"{name}: {r}"
        elif r["expected"] == "polkit":
            assert not r["reachedTokyo"] and r["accessDenied"], f"{name}: {r}"
            assert r["newAgent"] and r["polkitActive"] != "active", f"{name}: {r}"
        elif r["expected"] == "agent":
            assert not r["reachedTokyo"] and r["waitingForAgent"], f"{name}: {r}"
            assert not r["newAgent"] and r["noReply"], f"{name}: {r}"
  '';
}
