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

  # galago and router after flake.patch, and before it, with keyd on both
  galago = flake.nixosConfigurations.galago.config;
  router = flake.nixosConfigurations.router.config;
  galagoBefore = base.nixosConfigurations.galago.config;
  routerBefore = base.nixosConfigurations.router.config;

  # makima of galago, with cyber-sushi/makima#67, and the one of its pkgs
  makima = galago.services.makima.package;
  makimaUnpatched = flake.nixosConfigurations.galago.pkgs.makima;
  makimaConfig = galago.systemd.services.makima.environment.MAKIMA_CONFIG;

  path = x: builtins.unsafeDiscardStringContext (toString x);
  same = a: b: if a == b then "identical" else "DIFFERENT";
  keydUnit = c: path c.systemd.units."keyd.service".unit;
  keydConf = c: path c.environment.etc."keyd/default.conf".source;
  keydKeyboards = c: builtins.toJSON c.services.keyd.keyboards;
in
{
  /*
    nixpkgs-patched of the candidate.  The build fails unless every pull
    request applies, and the report lists the files that differ from
    the nixpkgs input, the configuration that makima reads on galago,
    and the keyd of router before and after.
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
      echo "galago: makima ${lib.boolToString galago.services.makima.enable} as ${galago.services.makima.user}, keyd ${lib.boolToString galago.services.keyd.enable}"
      echo ${lib.escapeShellArg "galago: devices of makima: ${builtins.toJSON (builtins.attrNames galago.services.makima.devices)}"}
      echo "galago: makima package ${path makima}"
      echo "galago: MAKIMA_CONFIG=${makimaConfig}, which holds:"
      ls -l ${makimaConfig} | sed 1d
      for f in ${makimaConfig}/*; do
        echo "--- $(basename "$f") -> $(readlink "$f")"
        cat "$f"
      done
      test -e '${makimaConfig}/*.toml'
      test "$(ls ${makimaConfig})" = '*.toml'
      echo
      echo "router: makima ${lib.boolToString router.services.makima.enable}, keyd ${lib.boolToString router.services.keyd.enable}"
      echo "router before: keyd ${lib.boolToString routerBefore.services.keyd.enable}; galago before: keyd ${lib.boolToString galagoBefore.services.keyd.enable}"
      echo "router keyd.service unit, before ${keydUnit routerBefore}"
      echo "                          after  ${keydUnit router}: ${same (keydUnit routerBefore) (keydUnit router)}"
      echo "router /etc/keyd/default.conf, before ${keydConf routerBefore}"
      echo "                               after  ${keydConf router}: ${same (keydConf routerBefore) (keydConf router)}"
      echo "router keyboards of keyd, before and after: ${same (keydKeyboards routerBefore) (keydKeyboards router)}"
      echo "galago before and router after, keyboards of keyd: ${same (keydKeyboards galagoBefore) (keydKeyboards router)}"
      echo "--- /etc/keyd/default.conf of router"
      cat ${router.environment.etc."keyd/default.conf".source}
    } | tee $out/report.txt
    grep -q DIFFERENT $out/report.txt && exit 1 || true
  '';

  /*
    makima of galago.  The build of the package fails unless its patches
    apply, and the report shows how cyber-sushi/makima#67 applies to the
    source of nixpkgs, with any offset or fuzz, and whether the vendored
    dependencies stay those of the unpatched package.
  */
  makimaPackage = pkgs.runCommand "makima-package-report" { nativeBuildInputs = [ pkgs.patch ]; } ''
    mkdir $out
    {
      echo "makima: ${makima}"
      echo "version: ${makima.version}"
      echo "src: ${makima.src}"
      echo "patches: ${lib.concatMapStringsSep " " toString makima.patches}"
      echo "unpatched makima: ${path makimaUnpatched}, patches: ${builtins.toJSON (map toString (makimaUnpatched.patches or [ ]))}"
      echo "cargoDeps: ${path makima.cargoDeps.drvPath}"
      echo "           ${same makima.cargoDeps.drvPath makimaUnpatched.cargoDeps.drvPath} to the unpatched package"
      cp -r ${makima.src} src
      chmod -R u+w src
      cd src
      for p in ${lib.concatMapStringsSep " " toString makima.patches}; do
        echo "--- patch -p1 <$p"
        patch -p1 <"$p"
      done
      grep -n 'KEYBOARD_WILDCARD\|fn is_physical_keyboard' src/udev_monitor.rs
      echo
      ls -l ${makima}/bin
    } | tee $out/report.txt
  '';

  # Test of the nixpkgs pull request, with the makima of galago
  makimaTest = pkgs.testers.runNixOSTest {
    imports = [ "${nixpkgs-patched}/nixos/tests/makima.nix" ];
    nodes.machine.services.makima.package = makima;
  };

  /*
    keyd with the configuration that galago had before flake.patch, and
    makima with the one that it has after, on two keyboards: the PS/2
    keyboard of QEMU, which the kernel names "AT Translated Set 2
    keyboard" as it does the internal keyboard of galago, and a USB
    keyboard.  The USB keyboard is bound to the console of a second
    display, so QMP input-send-event reaches it with `device` set to
    that display, and the PS/2 keyboard without.  A USB mouse checks
    that the wildcard leaves pointers alone.  The test records what the
    virtual keyboards of each daemon emit with evtest, then plugs in a
    third keyboard and unplugs the second, and writes the comparison to
    report.txt.
  */
  makimaWildcard = pkgs.testers.runNixOSTest {
    name = "makima-wildcard";

    defaults =
      { pkgs, ... }:
      {
        virtualisation.qemu = {
          # Keys that name no console go to the PS/2 keyboard alone
          virtioKeyboard = false;
          options = [
            "-device qemu-xhci,id=xhci"
            "-device bochs-display,id=seat1"
            "-device usb-kbd,id=kbd2,bus=xhci.0,display=seat1"
            "-device usb-mouse,id=mouse2,bus=xhci.0"
          ];
        };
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
        inherit (galago.services.makima)
          enable
          package
          user
          devices
          ;
      };
    };

    # QMPSession.send is typed for flat string arguments
    skipTypeCheck = true;

    testScript = ''
      import json
      import os
      import re
      import time

      AT = "AT Translated Set 2 keyboard"
      USB_KBD = "QEMU QEMU USB Keyboard"
      KEYBOARDS = {AT, USB_KBD}
      VIRTUAL = {"keyd": "keyd virtual keyboard", "makima": "Makima Virtual Keyboard/Mouse"}
      MODIFIERS = {
          "KEY_LEFTCTRL", "KEY_RIGHTCTRL", "KEY_LEFTSHIFT", "KEY_RIGHTSHIFT",
          "KEY_LEFTALT", "KEY_RIGHTALT", "KEY_LEFTMETA", "KEY_RIGHTMETA",
      }

      # Keyboards by the console that QMP sends their keys to
      PS2 = None
      USB = "seat1"


      def cases(k, prefix):
          """Steps of each case on keyboard k: (console, QEMU key code, True
          to press and False to release), or seconds to wait"""
          def p(key):
              return (k, key, True)

          def r(key):
              return (k, key, False)

          return [(prefix + name, steps) for name, steps in [
              ("a", [p("a"), r("a")]),
              ("[", [p("bracket_left"), r("bracket_left")]),
              ("Caps Lock tapped", [p("caps_lock"), r("caps_lock")]),
              ("Caps Lock held with a", [p("caps_lock"), p("a"), r("a"), r("caps_lock")]),
              ("Caps Lock held 1 s, then a", [p("caps_lock"), 1.0, p("a"), r("a"), r("caps_lock")]),
              ("Caps Lock with [", [p("caps_lock"), p("bracket_left"), r("bracket_left"), r("caps_lock")]),
              ("left Control with [", [p("ctrl"), p("bracket_left"), r("bracket_left"), r("ctrl")]),
              ("right Control with [", [p("ctrl_r"), p("bracket_left"), r("bracket_left"), r("ctrl_r")]),
              ("left Control with a", [p("ctrl"), p("a"), r("a"), r("ctrl")]),
              ("right Control with a", [p("ctrl_r"), p("a"), r("a"), r("ctrl_r")]),
              ("Caps Lock with [, then a", [p("caps_lock"), p("bracket_left"), r("bracket_left"), p("a"), r("a"), r("caps_lock")]),
              ("left Control with [, then a", [p("ctrl"), p("bracket_left"), r("bracket_left"), p("a"), r("a"), r("ctrl")]),
              ("Caps Lock with Shift and [", [p("caps_lock"), p("shift"), p("bracket_left"), r("bracket_left"), r("shift"), r("caps_lock")]),
          ]]


      CROSS = [
          ("Caps Lock on PS/2 with [ on USB", [(PS2, "caps_lock", True), (USB, "bracket_left", True), (USB, "bracket_left", False), (PS2, "caps_lock", False)]),
          ("Caps Lock on USB with [ on PS/2", [(USB, "caps_lock", True), (PS2, "bracket_left", True), (PS2, "bracket_left", False), (USB, "caps_lock", False)]),
          ("Caps Lock on PS/2 with a on USB", [(PS2, "caps_lock", True), (USB, "a", True), (USB, "a", False), (PS2, "caps_lock", False)]),
      ]

      MAIN = cases(PS2, "PS/2: ") + cases(USB, "USB: ") + CROSS
      HOTPLUG = [c for c in cases(USB, "hot-plugged USB: ") if c[0].split(": ")[1] in {"a", "Caps Lock held with a", "Caps Lock with [", "left Control with ["}]
      HOTPLUG += [c for c in cases(PS2, "PS/2 after unplug: ") if c[0].split(": ")[1] in {"Caps Lock with [", "Caps Lock held with a"}]

      # What keyd does with the configuration of galago, on every keyboard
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

      EVENT = re.compile(r"Event: time ([0-9.]+), type 1 \(EV_KEY\), code [0-9]+ \((\w+)\), value ([0-2])")


      def input_devices(machine):
          """(name, event node, sysfs path) of every input device with an event node"""
          devices = []
          for block in machine.succeed("cat /proc/bus/input/devices").strip().split("\n\n"):
              name = re.search(r'N: Name="(.*)"', block).group(1)
              sysfs = re.search(r"S: Sysfs=(.*)", block).group(1)
              node = re.search(r"\bevent[0-9]+\b", block)
              if node:
                  devices.append((name, node.group(0), sysfs))
          return devices


      def nodes_named(machine, name):
          return [node for n, node, _ in input_devices(machine) if n == name]


      def grabs(machine):
          """Whether some process grabs each input device, as evtest reports.
          The driver runs commands with pipefail, so the status of timeout
          stays out of the pipeline"""
          devices = input_devices(machine)
          out = machine.succeed(
              "for n in " + " ".join(node for _, node, _ in devices) + "; do "
              + "(if (timeout 2 evtest /dev/input/$n 2>&1 || true) | grep -q 'grabbed by another process'; "
              + "then echo $n grabbed; else echo $n free; fi) & done; wait"
          )
          state = dict(line.split() for line in out.strip().splitlines())
          return [(name, node, sysfs, state[node] == "grabbed") for name, node, sysfs in devices]


      def key(machine, console, qcode, down):
          event = {"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": qcode}}}
          args = {"events": [event]}
          if console is not None:
              args["device"] = console
          machine.qmp_client.send("input-send-event", args)
          time.sleep(0.05)


      def run_steps(machine, steps):
          for step in steps:
              if isinstance(step, float):
                  time.sleep(step)
              else:
                  key(machine, *step)


      def tap_separator(machine):
          run_steps(machine, [(PS2, "f12", True), (PS2, "f12", False)])
          time.sleep(0.3)


      def events_of(logs):
          """EV_KEY events of evtest logs, merged in the order of their times"""
          events = []
          for log in logs:
              events += [(float(t), name, int(value)) for t, name, value in EVENT.findall(log)]
          return [(name, value) for _, name, value in sorted(events, key=lambda e: e[0])]


      def check_routing(machine):
          """Keys without a console reach the PS/2 keyboard alone, and keys
          for seat1 the USB keyboard alone"""
          at, usb = nodes_named(machine, AT)[0], nodes_named(machine, USB_KBD)[0]
          for node in [at, usb]:
              machine.succeed(f"stdbuf -oL evtest /dev/input/{node} >/tmp/route-{node}.log 2>&1 &")
              machine.wait_until_succeeds(f"grep -q 'Testing ... (interrupt to exit)' /tmp/route-{node}.log")
          run_steps(machine, [(PS2, "a", True), (PS2, "a", False), (USB, "b", True), (USB, "b", False)])
          time.sleep(1)
          machine.succeed("pkill evtest")
          time.sleep(0.5)
          got = {node: events_of([machine.succeed(f"cat /tmp/route-{node}.log")]) for node in [at, usb]}
          assert got[at] == [("KEY_A", 1), ("KEY_A", 0)], f"PS/2 keyboard: {got[at]}"
          assert got[usb] == [("KEY_B", 1), ("KEY_B", 0)], f"USB keyboard: {got[usb]}"


      def record(machine, case_list, tag):
          virtual = nodes_named(machine, VIRTUAL[machine.name])
          for node in virtual:
              machine.succeed(f"stdbuf -oL evtest /dev/input/{node} >/tmp/evtest-{tag}-{node}.log 2>&1 &")
              machine.wait_until_succeeds(f"grep -q 'Testing ... (interrupt to exit)' /tmp/evtest-{tag}-{node}.log")
          tap_separator(machine)
          for _, steps in case_list:
              run_steps(machine, steps)
              time.sleep(0.3)
              tap_separator(machine)
          time.sleep(1)
          machine.succeed("pkill evtest")
          time.sleep(0.5)
          logs = []
          for node in virtual:
              machine.copy_from_vm(f"/tmp/evtest-{tag}-{node}.log", machine.name)
              logs.append(machine.succeed(f"cat /tmp/evtest-{tag}-{node}.log"))
          segments = [[]]
          for name, value in events_of(logs):
              if name == "KEY_F12":
                  if value == 1:
                      segments.append([])
              else:
                  segments[-1].append((name, value))
          assert segments[0] == [], f"events before the first case: {segments[0]}"
          assert len(segments) == len(case_list) + 2, f"{len(segments) - 2} cases recorded, not {len(case_list)}"
          results = {}
          for (case, _), segment in zip(case_list, segments[1:]):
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
          return results, len(virtual)


      report = []
      results = {"keyd": {}, "makima": {}}


      def note_grabs(phase):
          report.append(f"== Input devices and grabs, {phase}")
          for machine in [keyd, makima]:
              report.append(f"{machine.name}:")
              table = grabs(machine)
              for name, node, sysfs, grabbed in table:
                  report.append(f"  {node:8} {'grabbed' if grabbed else 'free':8} {name}  ({sysfs})")
              if machine.name == "makima":
                  grabbed = sorted(name for name, _, _, g in table if g)
                  keyboards = sorted(name for name, _, _, _ in table if name in KEYBOARDS)
                  assert grabbed == keyboards, f"makima grabs {grabbed}, not the keyboards {keyboards}"
              else:
                  for name, _, _, g in table:
                      assert g or name not in KEYBOARDS, f"keyd leaves {name} alone"
          report.append("")


      def note_makima_journal(phase):
          log = makima.succeed("journalctl -o cat -u makima.service")
          detected = re.findall(r'"(.*)" detected, reading events', log)
          report.append(f"== makima journal, {phase}: {log.count('Reinitializing')} reinitializations, devices read: {detected}")
          report.append("")
          assert set(detected) <= KEYBOARDS, f"makima reads {detected}"


      start_all()

      for machine in [keyd, makima]:
          machine.wait_until_succeeds(f"grep -q '{USB_KBD}' /proc/bus/input/devices")
          machine.wait_until_succeeds("grep -q 'QEMU QEMU USB Mouse' /proc/bus/input/devices")

      with subtest("makima waits for the session environment"):
          makima.wait_for_unit("user@1000.service")
          makima.wait_until_succeeds("journalctl -u makima.service | grep 'Exiting Makima'")
          makima.fail("grep 'Makima Virtual' /proc/bus/input/devices")

      with subtest("keys reach the keyboard of their console"):
          check_routing(makima)
          keyd.wait_for_unit("keyd.service")
          keyd.systemctl("stop keyd.service")
          keyd.wait_until_fails("grep -q 'keyd virtual keyboard' /proc/bus/input/devices")
          check_routing(keyd)
          keyd.systemctl("start keyd.service")

      with subtest("both daemons read both keyboards"):
          keyd.wait_for_unit("keyd.service")
          keyd.wait_until_succeeds("grep -q 'keyd virtual keyboard' /proc/bus/input/devices")
          # What UWSM exports to the user manager on galago
          makima.systemctl("set-environment XDG_SESSION_TYPE=wayland WAYLAND_DISPLAY=wayland-1 XDG_CURRENT_DESKTOP=river", "yiyu")
          for name in KEYBOARDS:
              makima.wait_until_succeeds(f"journalctl -o cat -u makima.service | grep -F '\"{name}\" detected, reading events'")
          makima.wait_until_succeeds("[ $(grep -c 'Makima Virtual Keyboard/Mouse' /proc/bus/input/devices) = 2 ]")
          time.sleep(2)
          note_makima_journal("after start")
          note_grabs("after start")

      with subtest("both daemons remap both keyboards"):
          for machine in [keyd, makima]:
              results[machine.name], count = record(machine, MAIN, "main")
              report.append(f"{machine.name}: {count} virtual keyboards recorded")

      with subtest("a keyboard plugged in later is remapped, and one unplugged is let go"):
          for machine in [keyd, makima]:
              machine.qmp_client.send("device_add", {"driver": "usb-kbd", "id": "kbd3", "bus": "xhci.0", "display": "seat1"})
              machine.wait_until_succeeds(f"[ $(grep -c '{USB_KBD}' /proc/bus/input/devices) = 2 ]")
          makima.wait_until_succeeds("[ $(grep -c 'Makima Virtual Keyboard/Mouse' /proc/bus/input/devices) = 3 ]")
          time.sleep(3)
          note_makima_journal("after plugging in a keyboard")
          note_grabs("after plugging in a keyboard")
          for machine in [keyd, makima]:
              machine.qmp_client.send("device_del", {"id": "kbd2"})
              machine.wait_until_succeeds(f"[ $(grep -c '{USB_KBD}' /proc/bus/input/devices) = 1 ]")
          time.sleep(3)
          note_makima_journal("after unplugging the first USB keyboard")
          note_grabs("after unplugging the first USB keyboard")
          for machine in [keyd, makima]:
              hot, count = record(machine, HOTPLUG, "hotplug")
              results[machine.name].update(hot)
              report.append(f"{machine.name}: {count} virtual keyboards recorded after the hot plug")
          report.append("")

      report.append("== What the virtual keyboards emitted (v press, ^ release)")
      for case, _ in MAIN + HOTPLUG:
          report.append(f"{case}:")
          for name in ["keyd", "makima"]:
              r = results[name][case]
              report.append(f"  {name:6} {' '.join(r['presses']) or '(no key)':32} {r['events']}  ({r['repeats']} repeats)")
          same = results["keyd"][case]["presses"] == results["makima"][case]["presses"]
          report.append(f"  {'same' if same else 'DIFFERENT'}")
      text = "\n".join(report)
      print(text)
      with open(os.path.join(os.environ["out"], "report.txt"), "w") as f:
          f.write(text + "\n")
      with open(os.path.join(os.environ["out"], "results.json"), "w") as f:
          json.dump(results, f, indent=2)

      for name in ["keyd", "makima"]:
          with subtest(f"{name} does what the configuration of galago says on every keyboard"):
              for case, _ in MAIN + HOTPLUG:
                  short = case.split(": ", 1)[1] if ": " in case else None
                  if short in EXPECTED:
                      assert results[name][case]["presses"] == EXPECTED[short], f"{name}, {case}: {results[name][case]}"
                  assert "CAPSLOCK" not in results[name][case]["events"], f"{name}, {case}: {results[name][case]}"
    '';
  };
}
