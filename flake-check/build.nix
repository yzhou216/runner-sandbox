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

  # nixpkgs master of flake.lock with the pull requests of patched.nix
  inherit (import "${flake}/patched.nix" flake.inputs) nixpkgs-patched;
  pkgs = import nixpkgs-patched {
    system = "x86_64-linux";
    config = { };
    overlays = [ ];
  };
  inherit (pkgs) lib;

  # galago after flake.patch, with makima, and before it, with keyd
  galago = flake.nixosConfigurations.galago.config;
  galagoBefore = base.nixosConfigurations.galago.config;
in
{
  /*
    nixpkgs-patched of the candidate.  The build fails unless every pull
    request applies, and the report lists the files that differ from
    the nixpkgs input, the configuration that makima reads on galago,
    and what keyd and makima run on galago and router.
  */
  nixpkgsPatched = pkgs.runCommand "nixpkgs-patched-report" { } ''
    mkdir $out
    {
      echo "nixpkgs: ${flake.inputs.nixpkgs}"
      echo "nixpkgs-patched: ${nixpkgs-patched}"
      echo
      echo "Files that differ from the nixpkgs input:"
      diff -rq ${flake.inputs.nixpkgs} ${nixpkgs-patched} | sed 's#/nix/store/[a-z0-9]*-##g' || true
      echo
      echo "Backups that GNU patch leaves after fuzz, and rejects:"
      find ${nixpkgs-patched} \( -name '*.orig' -o -name '*.rej' \) -printf '%P\n'
      echo
      grep -n makima ${nixpkgs-patched}/nixos/modules/module-list.nix \
        ${nixpkgs-patched}/nixos/tests/all-tests.nix \
        ${nixpkgs-patched}/nixos/doc/manual/release-notes/rl-2705.section.md
      echo
      echo "galago, MAKIMA_CONFIG=${galago.systemd.services.makima.environment.MAKIMA_CONFIG}:"
      for f in ${galago.systemd.services.makima.environment.MAKIMA_CONFIG}/*; do
        echo "--- $(basename "$f")"
        cat "$f"
      done
      echo
      echo "galago: makima ${lib.boolToString galago.services.makima.enable} as ${galago.services.makima.user}, keyd ${lib.boolToString galago.services.keyd.enable}"
      echo "router: makima ${lib.boolToString flake.nixosConfigurations.router.config.services.makima.enable}, keyd ${lib.boolToString flake.nixosConfigurations.router.config.services.keyd.enable}"
      echo "galago before: keyd ${lib.boolToString galagoBefore.services.keyd.enable}, router before: keyd ${lib.boolToString base.nixosConfigurations.router.config.services.keyd.enable}"
    } | tee $out/report.txt
  '';

  # Test of the pull request itself, on the patched tree
  makimaTest = pkgs.nixosTests.makima;

  /*
    keyd with the configuration that galago had before flake.patch, and
    makima with the one that it has after, on the PS/2 keyboard of QEMU,
    which the kernel names "AT Translated Set 2 keyboard" as it does the
    internal keyboard of galago.  The test sends key presses and
    releases through QMP, records what the virtual keyboard of each
    daemon emits with evtest, and writes the comparison to report.txt.
  */
  makimaKeyd = pkgs.testers.runNixOSTest {
    name = "makima-keyd";

    defaults =
      { pkgs, ... }:
      {
        # Only the PS/2 keyboard receives the keys of QEMU
        virtualisation.qemu.virtioKeyboard = false;
        environment.systemPackages = [ pkgs.evtest ];
        users.users.yiyu = {
          isNormalUser = true;
          linger = true;
        };
      };

    nodes = {
      keyd.services.keyd = {
        enable = true;
        inherit (galagoBefore.services.keyd) keyboards;
      };

      makima.services.makima = {
        inherit (galago.services.makima) enable user devices;
      };
    };

    # QMPSession.send is typed for flat string arguments
    skipTypeCheck = true;

    testScript = ''
      import json
      import os
      import re
      import time

      MODIFIERS = {
          "KEY_LEFTCTRL", "KEY_RIGHTCTRL", "KEY_LEFTSHIFT", "KEY_RIGHTSHIFT",
          "KEY_LEFTALT", "KEY_RIGHTALT", "KEY_LEFTMETA", "KEY_RIGHTMETA",
      }

      # QEMU key codes, True to press and False to release, or seconds to wait
      CASES = [
          ("a", [("a", True), ("a", False)]),
          ("[", [("bracket_left", True), ("bracket_left", False)]),
          ("Caps Lock tapped", [("caps_lock", True), ("caps_lock", False)]),
          ("Caps Lock held with a", [("caps_lock", True), ("a", True), ("a", False), ("caps_lock", False)]),
          ("Caps Lock held 1 s, then a", [("caps_lock", True), 1.0, ("a", True), ("a", False), ("caps_lock", False)]),
          ("Caps Lock with [", [("caps_lock", True), ("bracket_left", True), ("bracket_left", False), ("caps_lock", False)]),
          ("left Control with [", [("ctrl", True), ("bracket_left", True), ("bracket_left", False), ("ctrl", False)]),
          ("right Control with [", [("ctrl_r", True), ("bracket_left", True), ("bracket_left", False), ("ctrl_r", False)]),
          ("left Control with a", [("ctrl", True), ("a", True), ("a", False), ("ctrl", False)]),
          ("Caps Lock with [, then a", [("caps_lock", True), ("bracket_left", True), ("bracket_left", False), ("a", True), ("a", False), ("caps_lock", False)]),
          ("left Control with [, then a", [("ctrl", True), ("bracket_left", True), ("bracket_left", False), ("a", True), ("a", False), ("ctrl", False)]),
          ("Caps Lock with Shift and [", [("caps_lock", True), ("shift", True), ("bracket_left", True), ("bracket_left", False), ("shift", False), ("caps_lock", False)]),
      ]

      # What keyd does with the configuration of galago
      EXPECTED = {
          "a": ["KEY_A"],
          "[": ["KEY_LEFTBRACE"],
          "Caps Lock tapped": [],
          "Caps Lock held with a": ["KEY_LEFTCTRL+KEY_A"],
          "Caps Lock held 1 s, then a": ["KEY_LEFTCTRL+KEY_A"],
          "Caps Lock with [": ["KEY_ESC"],
          "left Control with [": ["KEY_ESC"],
          "right Control with [": ["KEY_ESC"],
          "left Control with a": ["KEY_LEFTCTRL+KEY_A"],
      }

      VIRTUAL = {"keyd": "keyd virtual keyboard", "makima": "Makima Virtual Keyboard/Mouse"}


      def event_node(machine, name):
          for block in machine.succeed("cat /proc/bus/input/devices").split("\n\n"):
              if f'N: Name="{name}"' in block:
                  return re.search(r"event[0-9]+", block.split("H: Handlers=")[1]).group(0)
          raise Exception(f"{machine.name} has no input device named {name}")


      def key(machine, qcode, down):
          event = {"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": qcode}}}
          machine.qmp_client.send("input-send-event", {"events": [event]})
          time.sleep(0.05)


      def tap_separator(machine):
          key(machine, "f12", True)
          key(machine, "f12", False)
          time.sleep(0.3)


      def record(machine):
          node = event_node(machine, VIRTUAL[machine.name])
          machine.succeed(f"stdbuf -oL evtest /dev/input/{node} >/tmp/evtest.log 2>&1 &")
          machine.wait_until_succeeds("grep -q 'Testing ... (interrupt to exit)' /tmp/evtest.log")
          tap_separator(machine)
          for _, steps in CASES:
              for step in steps:
                  if isinstance(step, float):
                      time.sleep(step)
                  else:
                      key(machine, *step)
              time.sleep(0.3)
              tap_separator(machine)
          time.sleep(1)
          machine.succeed("pkill evtest")
          machine.copy_from_vm("/tmp/evtest.log", machine.name)
          log = machine.succeed("cat /tmp/evtest.log")
          events = re.findall(r"type 1 \(EV_KEY\), code [0-9]+ \((\w+)\), value ([0-2])", log)
          segments = [[]]
          for name, value in events:
              if name == "KEY_F12":
                  if value == "1":
                      segments.append([])
              else:
                  segments[-1].append((name, int(value)))
          assert segments[0] == [], f"events before the first case: {segments[0]}"
          assert len(segments) == len(CASES) + 2, f"{len(segments) - 2} cases recorded, not {len(CASES)}"
          results = {}
          for (case, _), segment in zip(CASES, segments[1:]):
              held = []
              presses = []
              for name, value in segment:
                  if value == 1 and name in MODIFIERS:
                      held.append(name)
                  elif value == 1:
                      presses.append("+".join(held + [name]))
                  elif value == 0 and name in held:
                      held.remove(name)
              raw = " ".join(f"{name[4:]}{'v' if value == 1 else '^'}" for name, value in segment if value != 2)
              results[case] = {"presses": presses, "events": raw, "repeats": sum(1 for _, value in segment if value == 2)}
          return results


      start_all()

      with subtest("keyd grabs the keyboard"):
          keyd.wait_for_unit("keyd.service")
          keyd.wait_until_succeeds("grep -q 'keyd virtual keyboard' /proc/bus/input/devices")

      with subtest("makima waits for the session environment"):
          makima.wait_for_unit("user@1000.service")
          makima.wait_until_succeeds("journalctl -u makima.service | grep 'Exiting Makima'")
          makima.fail("grep 'Makima Virtual' /proc/bus/input/devices")
          # What UWSM exports to the user manager on galago
          makima.systemctl("set-environment XDG_SESSION_TYPE=wayland WAYLAND_DISPLAY=wayland-1 XDG_CURRENT_DESKTOP=river", "yiyu")
          makima.wait_until_succeeds("journalctl -u makima.service | grep 'AT Translated Set 2 keyboard\" detected, reading events'")
          makima.wait_until_succeeds("grep -q 'Makima Virtual Keyboard/Mouse' /proc/bus/input/devices")

      for machine in [keyd, makima]:
          with subtest(f"{machine.name} grabs the AT keyboard"):
              node = event_node(machine, "AT Translated Set 2 keyboard")
              machine.succeed(f"(timeout 2 evtest /dev/input/{node} || true) | grep 'grabbed by another process'")

      results = {}
      for machine in [keyd, makima]:
          with subtest(f"{machine.name} remaps the keys"):
              results[machine.name] = record(machine)

      lines = []
      for case, _ in CASES:
          lines.append(f"{case}:")
          for name in ["keyd", "makima"]:
              r = results[name][case]
              lines.append(f"  {name:6} {' '.join(r['presses']) or '(no key)':32} {r['events']}  ({r['repeats']} repeats)")
          same = results["keyd"][case]["presses"] == results["makima"][case]["presses"]
          lines.append(f"  {'same' if same else 'DIFFERENT'}")
      report = "\n".join(lines)
      print(report)
      with open(os.path.join(os.environ["out"], "report.txt"), "w") as f:
          f.write(report + "\n")
      with open(os.path.join(os.environ["out"], "results.json"), "w") as f:
          json.dump(results, f, indent=2)

      for name in ["keyd", "makima"]:
          with subtest(f"{name} does what the configuration of galago says"):
              for case, presses in EXPECTED.items():
                  assert results[name][case]["presses"] == presses, f"{name}, {case}: {results[name][case]}"
                  assert "CAPSLOCK" not in results[name][case]["events"], f"{name}, {case}: {results[name][case]}"
    '';
  };
}
