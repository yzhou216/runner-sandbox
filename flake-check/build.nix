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

  # galago and router after flake.patch, and before it, with keyd on router
  galago = flake.nixosConfigurations.galago.config;
  router = flake.nixosConfigurations.router.config;
  galagoBefore = base.nixosConfigurations.galago.config;
  routerBefore = base.nixosConfigurations.router.config;

  path = x: builtins.unsafeDiscardStringContext (toString x);
  bool = lib.boolToString;
  same = a: b: if a == b then "identical" else "DIFFERENT";
  sameInfo = a: b: if a == b then "identical" else "differ";
  unitOf = c: path c.systemd.units."makima.service".unit;
  makimaOf = c: {
    inherit (c.services.makima) enable user devices;
    package = path c.services.makima.package.drvPath;
  };
  userConf = c: c.environment.etc."systemd/user.conf".text;

  # makima of a machine, for a node of a test
  makimaFrom = c: {
    services.makima = {
      inherit (c.services.makima)
        enable
        package
        user
        devices
        ;
    };
  };

  # The user that makima runs as, lingering as t3code makes yiyu linger
  yiyu = {
    users.users.yiyu = {
      isNormalUser = true;
      linger = true;
      password = "yiyu";
    };
  };

  # Reads n bytes from the virtual console that it runs on, in raw mode
  consoleReader = pkgs.writeShellScript "console-reader" ''
    stty raw -echo
    touch /tmp/console-ready
    head -c "$1" >/tmp/console-raw.tmp
    mv /tmp/console-raw.tmp /tmp/console-raw
  '';

  # Helpers of the test scripts: input devices, QMP keys, and evtest
  # records of the virtual keyboards of makima, from the session
  # flake/2026-11-30-makima-wildcard of the sandbox
  pyHelpers = ''
    import json
    import os
    import re
    import time

    AT = "AT Translated Set 2 keyboard"
    USB_KBD = "QEMU QEMU USB Keyboard"
    KEYBOARDS = {AT, USB_KBD}
    VIRTUAL = "Makima Virtual Keyboard/Mouse"
    MODIFIERS = {
        "KEY_LEFTCTRL", "KEY_RIGHTCTRL", "KEY_LEFTSHIFT", "KEY_RIGHTSHIFT",
        "KEY_LEFTALT", "KEY_RIGHTALT", "KEY_LEFTMETA", "KEY_RIGHTMETA",
    }

    # Keyboards by the console that QMP sends their keys to
    PS2 = None
    USB = "seat1"

    # A command as yiyu, without PAM and so without a login session
    AS_YIYU = "setpriv --reuid=yiyu --regid=users --init-groups env HOME=/home/yiyu USER=yiyu XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus "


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

    # What keyd did with the configuration of galago, which makima matches
    # in these cases on every keyboard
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

    report = []


    def say(line=""):
        """Adds a line to the report and prints it, so that the log keeps
        it if the test fails"""
        report.append(line)
        print(f"REPORT: {line}")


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


    def note_grabs(machine, phase):
        say(f"== {machine.name}: input devices and grabs, {phase}")
        table = grabs(machine)
        for name, node, sysfs, grabbed in table:
            say(f"  {node:8} {'grabbed' if grabbed else 'free':8} {name}  ({sysfs})")
        grabbed = sorted(name for name, _, _, g in table if g)
        keyboards = sorted(name for name, _, _, _ in table if name in KEYBOARDS)
        assert grabbed == keyboards, f"{machine.name}: makima grabs {grabbed}, not the keyboards {keyboards}"
        say()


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
        for seat1 the USB keyboard alone, while nothing grabs them"""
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
        """What the virtual keyboards of makima emit for each case"""
        virtual = nodes_named(machine, VIRTUAL)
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
        logs = [machine.succeed(f"cat /tmp/evtest-{tag}-{node}.log") for node in virtual]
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
            results[case] = {"presses": presses, "events": raw}
        return results, len(virtual)


    def check_expected(name, results):
        for case, result in results.items():
            short = case.split(": ", 1)[1] if ": " in case else case
            if short in EXPECTED:
                assert result["presses"] == EXPECTED[short], f"{name}, {case}: {result}"
            assert "CAPSLOCK" not in result["events"], f"{name}, {case}: {result}"


    def user_env(machine):
        """Environment of the user manager of yiyu, as makima copies it"""
        return machine.succeed(AS_YIYU + "systemctl --user show-environment")


    def env_var(env, name):
        values = [line.split("=", 1)[1] for line in env.splitlines() if line.startswith(name + "=")]
        return values[0] if values else None


    def sessions(machine):
        """CLASS and TYPE of every logind session"""
        out = machine.succeed("for f in /run/systemd/sessions/*; do [ -f \"$f\" ] || continue; "
                              + "echo \"$(basename $f) $(grep -h '^CLASS=' $f) $(grep -h '^TYPE=' $f) $(grep -h '^TTY=' $f)\"; done")
        return out.strip().splitlines()


    def makima_state(machine):
        return {
            "active": machine.succeed("systemctl is-active makima.service || true").strip(),
            "pid": machine.succeed("systemctl show makima.service -p MainPID --value").strip(),
            "restarts": int(machine.succeed("systemctl show makima.service -p NRestarts --value").strip()),
            "exits": int(machine.succeed("journalctl -b -o cat -u makima.service | grep -c 'Exiting Makima' || true").strip()),
            "virtual": int(machine.succeed(f"grep -c '{VIRTUAL}' /proc/bus/input/devices || true").strip()),
        }


    def write_report(name="report.txt"):
        text = "\n".join(report)
        with open(os.path.join(os.environ["out"], name), "w") as f:
            f.write(text + "\n")
  '';
in
{
  /*
    What makima, keyd, and the user manager get on each machine before
    and after flake.patch.  The build fails if makima changes on galago,
    if router does not run the makima of galago, or if the user manager
    of router has no session type.
  */
  configReport =
    pkgs.runCommand "makima-config-report"
      {
        galagoUserConfBefore = userConf galagoBefore;
        galagoUserConf = userConf galago;
        routerUserConfBefore = userConf routerBefore;
        routerUserConf = userConf router;
      }
      ''
        mkdir $out
        {
          echo "galago before: keyd ${bool galagoBefore.services.keyd.enable}, makima ${bool galagoBefore.services.makima.enable}"
          echo "galago after:  keyd ${bool galago.services.keyd.enable}, makima ${bool galago.services.makima.enable}"
          echo "router before: keyd ${bool routerBefore.services.keyd.enable}, makima ${bool routerBefore.services.makima.enable}"
          echo "router after:  keyd ${bool router.services.keyd.enable}, makima ${bool router.services.makima.enable}"
          echo "router uinput ${bool router.hardware.uinput.enable}, yiyu lingers: router ${bool router.users.users.yiyu.linger}, galago ${bool galago.users.users.yiyu.linger}"
          echo "galago makima settings and package, before and after: ${same (makimaOf galagoBefore) (makimaOf galago)}"
          echo "galago makima.service, before and after: ${same (unitOf galagoBefore) (unitOf galago)}"
          echo "router and galago makima settings and package, after: ${same (makimaOf router) (makimaOf galago)}"
          echo "router and galago makima.service, after: ${sameInfo (unitOf router) (unitOf galago)}"
          echo "galago user.conf, before and after: ${sameInfo (userConf galagoBefore) (userConf galago)}"
          echo ${lib.escapeShellArg "makima of router and galago: ${builtins.toJSON (makimaOf router)}"}
          echo "makima.service of router: ${unitOf router}"
          for v in galagoUserConfBefore galagoUserConf routerUserConfBefore routerUserConf; do
            echo "--- $v"
            printf '%s\n' "''${!v}"
          done
        } | tee $out/report.txt
        if grep -q DIFFERENT $out/report.txt; then exit 1; fi
        ${lib.optionalString (!router.services.makima.enable || router.services.keyd.enable) "exit 1"}
        printf '%s\n' "$routerUserConf" | grep -qx 'DefaultEnvironment=XDG_SESSION_TYPE=tty'
      '';

  /*
    router after flake.patch, headless: no graphical session, nobody
    logged in, and yiyu lingering.  makima has to start at boot from the
    session type that user.conf gives the user manager, grab the PS/2
    and the USB keyboard of QEMU, and remap them on the console and on
    its virtual keyboards as galago does after UWSM exports its
    variables.  The galago node runs the makima of galago with those
    variables, as the session flake/2026-11-30-makima-wildcard did.
  */
  routerConsole = pkgs.testers.runNixOSTest {
    name = "makima-router-console";

    defaults =
      { pkgs, ... }:
      {
        imports = [ yiyu ];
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
      };

    nodes = {
      router = {
        imports = [ (makimaFrom router) ];
        systemd.user.settings.Manager = router.systemd.user.settings.Manager;
      };
      galago = {
        imports = [ (makimaFrom galago) ];
        systemd.user.settings.Manager = galago.systemd.user.settings.Manager;
      };
    };

    # QMPSession.send is typed for flat string arguments
    skipTypeCheck = true;

    testScript = ''
      ${pyHelpers}

      READER = "${consoleReader}"

      start_all()

      for machine in [router, galago]:
          machine.wait_until_succeeds(f"grep -q '{USB_KBD}' /proc/bus/input/devices")
          machine.wait_until_succeeds("grep -q 'QEMU QEMU USB Mouse' /proc/bus/input/devices")

      with subtest("router: makima starts at boot, with nobody logged in and nothing exported"):
          router.wait_for_unit("multi-user.target")
          router.wait_until_succeeds(f"[ $(grep -c '{VIRTUAL}' /proc/bus/input/devices) = 2 ]", timeout=120)
          for name in KEYBOARDS:
              router.wait_until_succeeds(f"journalctl -o cat -u makima.service | grep -F '\"{name}\" detected, reading events'")
          state = makima_state(router)
          say(f"== router at boot: makima {state}")
          say("router: makima.service, as systemd logs it:")
          for line in router.succeed("journalctl -b -o short-monotonic -u makima.service | grep -E 'Start|Exiting|detected|Running|Warning' || true").strip().splitlines():
              say(f"  {line}")
          say("router: user@1000.service " + router.succeed("systemctl show user@1000.service -p ActiveEnterTimestampMonotonic --value").strip()
              + " us, makima.service " + router.succeed("systemctl show makima.service -p ExecMainStartTimestampMonotonic --value").strip() + " us after boot")
          env = user_env(router)
          say(f"router: the user manager has XDG_SESSION_TYPE={env_var(env, 'XDG_SESSION_TYPE')} WAYLAND_DISPLAY={env_var(env, 'WAYLAND_DISPLAY')} DISPLAY={env_var(env, 'DISPLAY')}")
          say("router: /etc/systemd/user.conf: " + router.succeed("cat /etc/systemd/user.conf").replace("\n", " | "))
          assert env_var(env, "XDG_SESSION_TYPE") == "tty", env
          assert env_var(env, "WAYLAND_DISPLAY") is None, env
          assert state["active"] == "active" and state["virtual"] == 2, state
          found = sessions(router)
          say(f"router: logind sessions: {found}")
          assert not [s for s in found if "CLASS=user" in s], found
          say()

      with subtest("galago: makima waits for the variables of UWSM, as before"):
          galago.wait_for_unit("user@1000.service")
          galago.wait_until_succeeds("journalctl -u makima.service | grep 'Exiting Makima'")
          galago.fail(f"grep '{VIRTUAL}' /proc/bus/input/devices")
          say(f"galago before the export: makima {makima_state(galago)}")

      with subtest("keys reach the keyboard of their console"):
          check_routing(galago)

      with subtest("galago: makima starts with the variables of UWSM"):
          galago.succeed(AS_YIYU + "systemctl --user set-environment XDG_SESSION_TYPE=wayland WAYLAND_DISPLAY=wayland-1 XDG_CURRENT_DESKTOP=river")
          galago.wait_until_succeeds(f"[ $(grep -c '{VIRTUAL}' /proc/bus/input/devices) = 2 ]")
          for name in KEYBOARDS:
              galago.wait_until_succeeds(f"journalctl -o cat -u makima.service | grep -F '\"{name}\" detected, reading events'")
          time.sleep(2)

      with subtest("both grab the keyboards alone"):
          for machine in [router, galago]:
              note_grabs(machine, "after start")

      results = {}
      MAIN = cases(PS2, "PS/2: ") + cases(USB, "USB: ") + CROSS
      with subtest("both remap both keyboards"):
          for machine in [router, galago]:
              results[machine.name], count = record(machine, MAIN, "main")
              say(f"{machine.name}: {count} virtual keyboards recorded")

      say()
      say("== What the virtual keyboards emitted (v press, ^ release)")
      for case, _ in MAIN:
          say(f"{case}:")
          for name in ["router", "galago"]:
              r = results[name][case]
              say(f"  {name:6} {' '.join(r['presses']) or '(no key)':32} {r['events']}")
          say(f"  {'same' if results['router'][case] == results['galago'][case] else 'DIFFERENT'}")
      say()

      with subtest("router: the console gets the remapped keys"):
          router.succeed(f"openvt -sw -- {READER} 9 >&2 &")
          router.wait_for_file("/tmp/console-ready")
          time.sleep(1)
          typed = [
              ("a", [(PS2, "a", True), (PS2, "a", False)], "61"),
              ("Caps Lock held with a", [(PS2, "caps_lock", True), (PS2, "a", True), (PS2, "a", False), (PS2, "caps_lock", False)], "01"),
              ("Caps Lock with [", [(PS2, "caps_lock", True), (PS2, "bracket_left", True), (PS2, "bracket_left", False), (PS2, "caps_lock", False)], "1b"),
              ("left Control with [", [(PS2, "ctrl", True), (PS2, "bracket_left", True), (PS2, "bracket_left", False), (PS2, "ctrl", False)], "1b"),
              ("right Control with [", [(PS2, "ctrl_r", True), (PS2, "bracket_left", True), (PS2, "bracket_left", False), (PS2, "ctrl_r", False)], "1b"),
              ("Caps Lock held 1 s, then a", [(PS2, "caps_lock", True), 1.0, (PS2, "a", True), (PS2, "a", False), (PS2, "caps_lock", False)], "01"),
              ("USB: a", [(USB, "a", True), (USB, "a", False)], "61"),
              ("USB: Caps Lock with [", [(USB, "caps_lock", True), (USB, "bracket_left", True), (USB, "bracket_left", False), (USB, "caps_lock", False)], "1b"),
              ("Caps Lock on PS/2 with a on USB", [(PS2, "caps_lock", True), (USB, "a", True), (USB, "a", False), (PS2, "caps_lock", False)], "01"),
          ]
          for _, steps, _ in typed:
              run_steps(router, steps)
              time.sleep(0.3)
          router.wait_for_file("/tmp/console-raw")
          got = router.succeed("od -An -tx1 -v /tmp/console-raw").split()
          say("== router: bytes that a raw virtual console read")
          for (case, _, want), byte in zip(typed, got):
              say(f"  {case:34} {byte}  ({'as expected' if byte == want else 'EXPECTED ' + want})")
          say()
          assert got == [want for _, _, want in typed], got

      with subtest("router: still nobody logged in, and makima never restarted after it started"):
          found = sessions(router)
          state = makima_state(router)
          say(f"router at the end: logind sessions {found}, makima {state}")
          assert not [s for s in found if "CLASS=user" in s], found

      write_report()
      with open(os.path.join(os.environ["out"], "results.json"), "w") as f:
          json.dump(results, f, indent=2)

      with subtest("router does what galago does, and what the configuration says"):
          for case, _ in MAIN:
              assert results["router"][case] == results["galago"][case], f"{case}: {results['router'][case]} against {results['galago'][case]}"
          for name in ["router", "galago"]:
              check_expected(name, results[name])
    '';
  };

  /*
    galago's graphical login with and without a session type for makima
    before it.  The three nodes take kwm, UWSM, and makima from galago
    after flake.patch, and log in on tty1 to a bash profile that runs
    `uwsm check may-start` and then the UWSM entry of kwm, as the profile
    of yiyu does with river.  plain keeps the user.conf of galago;
    ttydefault takes the one of router, with
    DefaultEnvironment=XDG_SESSION_TYPE=tty; svcenv keeps the user.conf
    of galago and gives makima.service alone XDG_SESSION_TYPE=tty.  The
    test records makima and the user services before the login, in the
    session, and after the logout, and what a Wayland client gets from
    the keys.
  */
  galagoSession =
    let
      # XDG_SESSION_TYPE and WAYLAND_DISPLAY of every running user service
      serviceEnvs = pkgs.writeShellScript "user-service-envs" ''
        as="setpriv --reuid=yiyu --regid=users --init-groups env HOME=/home/yiyu XDG_RUNTIME_DIR=/run/user/1000"
        $as systemctl --user list-units --no-legend --plain --state=running --type=service |
          while read -r u _; do
            p=$($as systemctl --user show "$u" -p MainPID --value)
            [ "$p" -gt 0 ] 2>/dev/null || continue
            echo "$u $(tr '\0' '\n' </proc/"$p"/environ | grep -E '^(XDG_SESSION_TYPE|WAYLAND_DISPLAY)=' | tr '\n' ' ')"
          done
      '';
    in
    pkgs.testers.runNixOSTest {
      name = "makima-galago-session";

      defaults =
        { config, pkgs, ... }:
        let
          # UWSM entry of kwm, which the kwm module sets up
          kwmEntry = config.programs.uwsm.waylandCompositors.kwm;
        in
        {
          imports = [
            yiyu
            (makimaFrom galago)
          ];

          virtualisation = {
            memorySize = 2048;
            qemu = {
              # The PS/2 keyboard, as galago's own, gets every key
              virtioKeyboard = false;
              # A GPU that wlroots can use, as the sway test of nixpkgs does
              options = [
                "-vga none"
                "-device virtio-gpu-pci"
              ];
            };
          };

          programs.kwm = {
            inherit (galago.programs.kwm) enable withUWSM package;
            extraPackages = [ pkgs.foot ];
          };
          programs.river.package = galago.programs.river.package;
          programs.uwsm.package = galago.programs.uwsm.package;
          systemd.defaultUnit = galago.systemd.defaultUnit;
          fonts.enableDefaultPackages = true;
          environment = {
            systemPackages = [
              pkgs.evtest
              pkgs.wev
            ];
            # The VM has no GL
            variables.WLR_RENDERER = "pixman";
          };

          programs.bash.loginShellInit = ''
            if [ "$(tty)" = /dev/tty1 ] && uwsm check may-start; then
              exec uwsm start -F -- ${kwmEntry.binPath} ${lib.escapeShellArgs kwmEntry.extraArgs}
            fi
          '';

          # User services that start before a login on galago: an agent,
          # sound, and a probe of the environment that services get
          programs.gnupg.agent = {
            enable = true;
            enableSSHSupport = true;
          };
          services.pipewire = {
            enable = true;
            pulse.enable = true;
          };
          systemd.user.services.env-probe = {
            wantedBy = [ "default.target" ];
            script = ''
              env >"$XDG_RUNTIME_DIR/probe-env"
              exec sleep infinity
            '';
          };
        };

      nodes = {
        plain.systemd.user.settings.Manager = galago.systemd.user.settings.Manager;
        ttydefault.systemd.user.settings.Manager = router.systemd.user.settings.Manager;
        # makima alone gets the session type, which it keeps over the one of
        # the user manager, since it copies only the variables that it lacks
        svcenv = {
          systemd.user.settings.Manager = galago.systemd.user.settings.Manager;
          systemd.services.makima.environment.XDG_SESSION_TYPE = "tty";
        };
      };

      skipTypeCheck = true;

      testScript = ''
        ${pyHelpers}

        SYMS = {"Control_L", "Control_R", "Shift_L", "Shift_R", "Alt_L", "Alt_R", "Super_L", "Super_R"}

        nodes = [plain, ttydefault, svcenv]
        NAMES = [machine.name for machine in nodes]
        EARLY = [ttydefault, svcenv]


        def user_units(machine):
            """Active user units, with the PID of an instance name dropped"""
            out = machine.succeed(AS_YIYU + "systemctl --user list-units --no-legend --plain --state=active,failed,activating --type=service,socket,target")
            return sorted(re.sub(r"@[0-9]+\.", "@PID.", line.split()[0]) + " " + line.split()[2] for line in out.strip().splitlines() if line.strip())


        def failed_units(machine):
            return machine.succeed(AS_YIYU + "systemctl --user list-units --no-legend --plain --state=failed").strip()


        def service_session_types(machine):
            """XDG_SESSION_TYPE in the environment of each running user service"""
            return machine.succeed("${serviceEnvs}").strip().splitlines()


        def wev_presses(log):
            """Keys that a Wayland client got, with the modifiers held,
            split into cases by F12"""
            segments = [[]]
            mods = []
            lines = log.splitlines()
            for i, line in enumerate(lines):
                m = re.search(r"depressed: [0-9a-f]+:?(.*)$", line)
                if m:
                    mods = m.group(1).split()
                    continue
                if "wl_keyboard] key:" in line and "state: 1" in line and i + 1 < len(lines):
                    sym = re.search(r"sym: (\S+)", lines[i + 1]).group(1)
                    if sym == "F12":
                        segments.append([])
                    elif sym not in SYMS:
                        segments[-1].append("+".join(mods + [sym]))
            return segments


        start_all()
        results = {}

        with subtest("before the login"):
            for machine in nodes:
                machine.wait_for_unit("multi-user.target")
                machine.wait_for_unit("user@1000.service")
                machine.wait_until_succeeds("[ -s /run/user/1000/probe-env ]")
                # gpg-agent and PipeWire start on demand, as on galago
                machine.succeed(AS_YIYU + "gpg-connect-agent /bye")
                machine.succeed(AS_YIYU + "systemctl --user start pipewire.service wireplumber.service")
            for machine in EARLY:
                machine.wait_until_succeeds(f"grep -q '{VIRTUAL}' /proc/bus/input/devices", timeout=120)
            plain.wait_until_succeeds("journalctl -u makima.service | grep 'Exiting Makima'")
            time.sleep(30)
            for machine in nodes:
                env = user_env(machine)
                state = makima_state(machine)
                say(f"== {machine.name} before the login, 30 s after makima first ran")
                say(f"  user manager: XDG_SESSION_TYPE={env_var(env, 'XDG_SESSION_TYPE')} WAYLAND_DISPLAY={env_var(env, 'WAYLAND_DISPLAY')}")
                say(f"  makima: {state}")
                say(f"  logind sessions: {sessions(machine)}")
                say(f"  failed user units: {failed_units(machine) or 'none'}")
                say("  running user services, with their XDG_SESSION_TYPE and WAYLAND_DISPLAY:")
                for line in service_session_types(machine):
                    say(f"    {line}")
                results[machine.name] = {"before": state}
            say()
            assert env_var(user_env(ttydefault), "XDG_SESSION_TYPE") == "tty"
            assert env_var(user_env(plain), "XDG_SESSION_TYPE") is None
            assert env_var(user_env(svcenv), "XDG_SESSION_TYPE") is None
            for machine in EARLY:
                assert results[machine.name]["before"]["active"] == "active" and results[machine.name]["before"]["virtual"] == 1
            assert results["plain"]["before"]["virtual"] == 0
            for machine in nodes:
                assert not failed_units(machine), failed_units(machine)
            for machine in EARLY:
                note_grabs(machine, "before the login")

        with subtest("the graphical login"):
            for machine in nodes:
                machine.wait_until_tty_matches("1", "login: ")
                machine.send_chars("yiyu\n")
                machine.wait_until_tty_matches("1", "Password: ")
                machine.send_chars("yiyu\n")
            for machine in nodes:
                try:
                    machine.wait_until_succeeds(AS_YIYU + "systemctl --user is-active graphical-session.target", timeout=300)
                except Exception:
                    print(machine.execute("journalctl -b --no-pager -n 300")[1])
                    raise
                machine.wait_until_succeeds(f"grep -q '{VIRTUAL}' /proc/bus/input/devices", timeout=60)
            time.sleep(10)
            for machine in nodes:
                env = user_env(machine)
                state = makima_state(machine)
                results[machine.name]["session"] = state
                results[machine.name]["units"] = user_units(machine)
                say(f"== {machine.name} in the session")
                say(f"  user manager: XDG_SESSION_TYPE={env_var(env, 'XDG_SESSION_TYPE')} WAYLAND_DISPLAY={env_var(env, 'WAYLAND_DISPLAY')} XDG_CURRENT_DESKTOP={env_var(env, 'XDG_CURRENT_DESKTOP')}")
                say(f"  makima: {state}")
                say(f"  logind sessions: {sessions(machine)}")
                say(f"  failed user units: {failed_units(machine) or 'none'}")
                say("  running user services, with their XDG_SESSION_TYPE and WAYLAND_DISPLAY:")
                for line in service_session_types(machine):
                    say(f"    {line}")
                say("  makima.service, as systemd logs it:")
                for line in machine.succeed("journalctl -b -o cat -u makima.service | grep -E 'Running|Warning|unsupported|detected' | sort | uniq -c").strip().splitlines():
                    say(f"    {line}")
                machine.screenshot(f"{machine.name}-session")
                results[machine.name]["session_env"] = {k: env_var(env, k) for k in ["XDG_SESSION_TYPE", "WAYLAND_DISPLAY"]}
                results[machine.name]["session_failed"] = failed_units(machine)
            for name in NAMES[1:]:
                only_plain = sorted(set(results["plain"]["units"]) - set(results[name]["units"]))
                only_this = sorted(set(results[name]["units"]) - set(results["plain"]["units"]))
                say(f"user units active only on plain: {only_plain}; only on {name}: {only_this}")
            say()

        CASES = [c for c in cases(PS2, "") if c[0] in {
            "a", "[", "Caps Lock tapped", "Caps Lock held with a", "Caps Lock held 1 s, then a",
            "Caps Lock with [", "left Control with [", "right Control with [", "left Control with a",
            "Caps Lock with [, then a", "Caps Lock with Shift and [",
        }]

        with subtest("a Wayland client gets the remapped keys"):
            for machine in nodes:
                machine.succeed(AS_YIYU + "systemd-run --user --unit=wev -p StandardOutput=file:/tmp/wev.log -p StandardError=file:/tmp/wev.err ${pkgs.coreutils}/bin/stdbuf -oL ${pkgs.wev}/bin/wev -f wl_keyboard")
                try:
                    machine.wait_until_succeeds("grep -q 'wl_keyboard] enter' /tmp/wev.log", timeout=60)
                except Exception:
                    print(machine.execute("cat /tmp/wev.log /tmp/wev.err; journalctl -b --no-pager -n 100")[1])
                    raise
                time.sleep(1)
                virtual, count = record(machine, CASES, "session")
                time.sleep(1)
                segments = wev_presses(machine.succeed("cat /tmp/wev.log"))
                results[machine.name]["virtual"] = virtual
                results[machine.name]["wev"] = {case: segment for (case, _), segment in zip(CASES, segments[1:])}
                say(f"{machine.name}: {count} virtual keyboards; {len(segments) - 1} cases seen by wev")
            say()
            say("== Keys in the session: evtest on the virtual keyboards, and wev")
            for case, _ in CASES:
                say(f"{case}:")
                for name in NAMES:
                    r = results[name]
                    say(f"  {name:10} {' '.join(r['virtual'][case]['presses']) or '(no key)':24} wev: {' '.join(r['wev'].get(case, ['(missing)'])) or '(no key)'}")
                same = all(results["plain"][k][case] == results[name][k].get(case) for k in ["virtual", "wev"] for name in NAMES[1:])
                say(f"  {'same' if same else 'DIFFERENT'}")
            say()

        with subtest("the logout"):
            for machine in nodes:
                machine.succeed(AS_YIYU + "uwsm stop")
                machine.wait_until_fails(AS_YIYU + "systemctl --user is-active graphical-session.target", timeout=120)
                machine.wait_until_tty_matches("1", "login: ", timeout=120)
            time.sleep(5)
            for machine in nodes:
                env = user_env(machine)
                state = makima_state(machine)
                results[machine.name]["after"] = state
                say(f"== {machine.name} after the logout")
                say(f"  user manager: XDG_SESSION_TYPE={env_var(env, 'XDG_SESSION_TYPE')} WAYLAND_DISPLAY={env_var(env, 'WAYLAND_DISPLAY')}")
                say(f"  makima: {state}")
                say(f"  failed user units: {failed_units(machine) or 'none'}")
                results[machine.name]["after_env"] = env_var(env, "XDG_SESSION_TYPE")
            say()

        write_report()
        with open(os.path.join(os.environ["out"], "results.json"), "w") as f:
            json.dump(results, f, indent=2)

        with subtest("all remap alike in the session, as the configuration says"):
            for case, _ in CASES:
                for k in ["virtual", "wev"]:
                    for name in NAMES[1:]:
                        assert results["plain"][k][case] == results[name][k].get(case), f"{k}, {case}: {results['plain'][k][case]} against {name} {results[name][k].get(case)}"
            for name in NAMES:
                check_expected(name, results[name]["virtual"])
                wev = results[name]["wev"]
                assert wev["Caps Lock held with a"] == ["Control+a"], wev
                assert wev["Caps Lock with ["] == ["Escape"], wev
                assert wev["left Control with ["] == ["Escape"], wev
                assert wev["right Control with ["] == ["Escape"], wev
                assert wev["a"] == ["a"], wev

        with subtest("the session and the user services come up alike"):
            for name in NAMES:
                assert results[name]["session_env"]["XDG_SESSION_TYPE"] == "wayland", results[name]
                assert results[name]["session_env"]["WAYLAND_DISPLAY"], results[name]
                assert not results[name]["session_failed"], results[name]
                assert results[name]["units"] == results["plain"]["units"], (name, results[name]["units"])
                # makima keeps running across the logout, with the process of the session
                assert results[name]["after"]["pid"] == results[name]["session"]["pid"], results[name]
            # makima of ttydefault and svcenv keeps the process that it started at boot
            for machine in EARLY:
                assert results[machine.name]["session"]["pid"] == results[machine.name]["before"]["pid"], results[machine.name]
            assert results["ttydefault"]["after_env"] == "tty"
            assert results["plain"]["after_env"] is None
            assert results["svcenv"]["after_env"] is None
      '';
    };
}
