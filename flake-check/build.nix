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

  # galago and router after flake.patch, and before it, with keyd on
  # router and makima without the change of this session on galago
  galago = flake.nixosConfigurations.galago.config;
  router = flake.nixosConfigurations.router.config;
  galagoBefore = base.nixosConfigurations.galago.config;
  routerBefore = base.nixosConfigurations.router.config;

  path = x: builtins.unsafeDiscardStringContext (toString x);
  bool = lib.boolToString;
  same = a: b: if a == b then "identical" else "DIFFERENT";
  sameInfo = a: b: if a == b then "identical" else "differ";
  unitOf = c: path c.systemd.units."makima.service".unit;
  settingsOf = c: { inherit (c.services.makima) enable user devices; };
  makimaOf = c: settingsOf c // { package = path c.services.makima.package.drvPath; };
  patchesOf = c: map (p: path p) (c.services.makima.package.patches or [ ]);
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


    NO_SESSION = "unable to retrieve the session type"
    REINIT = "Reinitializing"
    SYMS = {"Control_L", "Control_R", "Shift_L", "Shift_R", "Alt_L", "Alt_R", "Super_L", "Super_R"}


    def journal_count(machine, text):
        """Lines with the text in the journal of makima since boot"""
        return int(machine.succeed(f"journalctl -b -o cat -u makima.service | grep -c -F -- '{text}' || true").strip())


    def wait_journal(machine, text, n, timeout=60):
        machine.wait_until_succeeds(f"[ $(journalctl -b -o cat -u makima.service | grep -c -F -- '{text}') -ge {n} ]", timeout=timeout)


    def makima_state(machine):
        return {
            "active": machine.succeed("systemctl is-active makima.service || true").strip(),
            "pid": machine.succeed("systemctl show makima.service -p MainPID --value").strip(),
            "restarts": int(machine.succeed("systemctl show makima.service -p NRestarts --value").strip()),
            "exits": journal_count(machine, "Exiting Makima"),
            "no_session": journal_count(machine, NO_SESSION),
            "running_on": journal_count(machine, "Running on"),
            "unsupported": journal_count(machine, "unsupported compositor"),
            "reinit": journal_count(machine, REINIT),
            "virtual": int(machine.succeed(f"grep -c '{VIRTUAL}' /proc/bus/input/devices || true").strip()),
        }


    def say_journal(machine):
        say("  makima.service, as systemd logs it:")
        for line in machine.succeed("journalctl -b -o short-monotonic -u makima.service | grep -E 'Start|Exiting|detected|Running|Warning|Reinitializing|Won.t' || true").strip().splitlines():
            say(f"    {line}")


    def say_env(machine, env):
        say("  user manager: " + " ".join(f"{k}={env_var(env, k)}" for k in ["XDG_SESSION_TYPE", "WAYLAND_DISPLAY", "DISPLAY", "XDG_CURRENT_DESKTOP", "SWAYSOCK"]))


    def failed_units(machine):
        return machine.succeed(AS_YIYU + "systemctl --user list-units --no-legend --plain --state=failed").strip()


    def presses(results):
        return {case: result["presses"] for case, result in results.items()}


    def say_keys(label, results):
        say(f"  keys {label}:")
        for case, result in results.items():
            say(f"    {case:24} {' '.join(result['presses']) or '(no key)':24} {result['events']}")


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


    def start_wev(machine):
        machine.succeed(AS_YIYU + "systemd-run --user --unit=wev -p StandardOutput=file:/tmp/wev.log -p StandardError=file:/tmp/wev.err ${pkgs.coreutils}/bin/stdbuf -oL ${pkgs.wev}/bin/wev -f wl_keyboard")
        try:
            machine.wait_until_succeeds("grep -q 'wl_keyboard] enter' /tmp/wev.log", timeout=60)
        except Exception:
            print(machine.execute("cat /tmp/wev.log /tmp/wev.err; journalctl -b --no-pager -n 100")[1])
            raise


    def login(machine):
        machine.wait_until_tty_matches("1", "login: ")
        machine.send_chars("yiyu\n")
        machine.wait_until_tty_matches("1", "Password: ")
        machine.send_chars("yiyu\n")
        try:
            machine.wait_until_succeeds(AS_YIYU + "systemctl --user is-active graphical-session.target", timeout=300)
            machine.wait_until_succeeds(AS_YIYU + "systemctl --user show-environment | grep -q '^WAYLAND_DISPLAY='", timeout=60)
        except Exception:
            print(machine.execute("journalctl -b --no-pager -n 300")[1])
            raise


    def logout(machine):
        machine.succeed(AS_YIYU + "uwsm stop")
        machine.wait_until_fails(AS_YIYU + "systemctl --user is-active graphical-session.target", timeout=120)
        machine.wait_until_tty_matches("1", "login: ", timeout=120)


    def record_away(machine, case_list, tag):
        """record() on the second virtual console, which keeps the keys
        out of the login prompt on the first"""
        machine.succeed("chvt 2")
        time.sleep(0.5)
        try:
            return record(machine, case_list, tag)
        finally:
            machine.succeed("chvt 1")
            time.sleep(0.5)


    def write_report(name="report.txt"):
        text = "\n".join(report)
        with open(os.path.join(os.environ["out"], name), "w") as f:
            f.write(text + "\n")
  '';

  # Two keyboards of QEMU, the PS/2 one and a USB one on a second console
  twoKeyboards = {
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
  };

  # A VM in which wlroots can draw, as the sway test of nixpkgs does, with
  # the PS/2 keyboard alone
  graphicalVM = {
    virtualisation = {
      memorySize = 2048;
      qemu = {
        virtioKeyboard = false;
        options = [
          "-vga none"
          "-device virtio-gpu-pci"
        ];
      };
    };
    fonts.enableDefaultPackages = true;
    environment = {
      systemPackages = [
        pkgs.evtest
        pkgs.wev
      ];
      # The VM has no GL
      variables.WLR_RENDERER = "pixman";
    };
  };
in
{
  /*
    What makima, keyd, and the user manager get on each machine before
    and after flake.patch.  The build fails unless galago keeps its
    settings of makima and gains one patch of the package, router runs
    the makima of galago in place of keyd, and no user.conf changes.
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
          echo "galago makima settings, before and after: ${same (settingsOf galagoBefore) (settingsOf galago)}"
          echo "galago makima package, before and after: ${sameInfo (makimaOf galagoBefore).package (makimaOf galago).package}"
          echo "galago makima source, before and after: ${same (path galagoBefore.services.makima.package.src) (path galago.services.makima.package.src)}"
          echo "galago makima patches before: ${toString (patchesOf galagoBefore)}"
          echo "galago makima patches after:  ${toString (patchesOf galago)}"
          echo "galago makima.service, before and after: ${sameInfo (unitOf galagoBefore) (unitOf galago)}"
          echo "router and galago makima settings and package, after: ${same (makimaOf router) (makimaOf galago)}"
          echo "router and galago makima.service, after: ${same (unitOf router) (unitOf galago)}"
          echo "galago user.conf, before and after: ${same (userConf galagoBefore) (userConf galago)}"
          echo "router user.conf, before and after: ${same (userConf routerBefore) (userConf router)}"
          echo "router and galago user.conf, after: ${same (userConf router) (userConf galago)}"
          echo ${lib.escapeShellArg "makima of router and galago: ${builtins.toJSON (makimaOf router)}"}
          echo "makima.service of router: ${unitOf router}"
          for v in galagoUserConfBefore galagoUserConf routerUserConfBefore routerUserConf; do
            echo "--- $v"
            printf '%s\n' "''${!v}"
          done
        } | tee $out/report.txt
        if grep -q DIFFERENT $out/report.txt; then exit 1; fi
        ${lib.optionalString (!router.services.makima.enable || router.services.keyd.enable) "exit 1"}
        ${lib.optionalString (
          builtins.length (patchesOf galago) != builtins.length (patchesOf galagoBefore) + 1
        ) "exit 1"}
        if printf '%s\n' "$routerUserConf" | grep -q DefaultEnvironment; then exit 1; fi
      '';

  /*
    router after flake.patch, headless: no graphical session, nobody
    logged in, yiyu lingering, and no session type in user.conf, in the
    unit, or in the user manager.  makima has to start at boot, keep its
    process, grab the PS/2 and the USB keyboard of QEMU, and remap them
    on the console and on its virtual keyboards.
  */
  routerConsole = pkgs.testers.runNixOSTest {
    name = "makima-router-console";

    nodes.router =
      { pkgs, ... }:
      {
        imports = [
          yiyu
          twoKeyboards
          (makimaFrom router)
        ];
        systemd.user.settings.Manager = router.systemd.user.settings.Manager;
        environment.systemPackages = [ pkgs.evtest ];
      };

    # QMPSession.send is typed for flat string arguments
    skipTypeCheck = true;

    testScript = ''
      ${pyHelpers}

      READER = "${consoleReader}"

      start_all()
      router.wait_until_succeeds(f"grep -q '{USB_KBD}' /proc/bus/input/devices")
      router.wait_until_succeeds("grep -q 'QEMU QEMU USB Mouse' /proc/bus/input/devices")

      with subtest("makima starts at boot and keeps running, with no session type anywhere"):
          router.wait_for_unit("multi-user.target")
          router.wait_for_unit("user@1000.service")
          router.wait_until_succeeds(f"[ $(grep -c '{VIRTUAL}' /proc/bus/input/devices) = 2 ]", timeout=120)
          for name in KEYBOARDS:
              router.wait_until_succeeds(f"journalctl -o cat -u makima.service | grep -F '\"{name}\" detected, reading events'")
          # Three reads of the user environment after the user manager is up
          time.sleep(16)
          boot = makima_state(router)
          env = user_env(router)
          conf = router.succeed("cat /etc/systemd/user.conf")
          unit_env = router.succeed("systemctl show makima.service -p Environment --value").strip()
          say("== router after boot")
          say(f"  makima: {boot}")
          say_journal(router)
          say("  user@1000.service " + router.succeed("systemctl show user@1000.service -p ActiveEnterTimestampMonotonic --value").strip()
              + " us, makima.service " + router.succeed("systemctl show makima.service -p ExecMainStartTimestampMonotonic --value").strip() + " us after boot")
          say_env(router, env)
          say("  /etc/systemd/user.conf: " + conf.replace("\n", " | "))
          say(f"  environment of makima.service: {unit_env}")
          found = sessions(router)
          say(f"  logind sessions: {found}")
          say()
          for var in ["XDG_SESSION_TYPE", "WAYLAND_DISPLAY", "DISPLAY", "XDG_CURRENT_DESKTOP"]:
              assert env_var(env, var) is None, env
              assert var not in unit_env, unit_env
          assert "DefaultEnvironment" not in conf, conf
          assert boot["active"] == "active" and boot["virtual"] == 2, boot
          assert boot["restarts"] == 0 and boot["exits"] == 0, boot
          # Reinitializations at boot come from udev; one that follows the
          # session prints the session it finds
          assert boot["no_session"] == 1 and boot["running_on"] == 0 and boot["unsupported"] == 0, boot
          assert not [s for s in found if "CLASS=user" in s], found

      with subtest("makima grabs the keyboards alone"):
          note_grabs(router, "after boot")

      MAIN = cases(PS2, "PS/2: ") + cases(USB, "USB: ") + CROSS
      with subtest("makima remaps both keyboards"):
          results, count = record(router, MAIN, "main")
          say(f"== What the {count} virtual keyboards emitted (v press, ^ release)")
          for case, _ in MAIN:
              r = results[case]
              say(f"  {case:34} {' '.join(r['presses']) or '(no key)':24} {r['events']}")
          say()

      with subtest("the console gets the remapped keys"):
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
          say("== Bytes that a raw virtual console read")
          for (case, _, want), byte in zip(typed, got):
              say(f"  {case:34} {byte}  ({'as expected' if byte == want else 'EXPECTED ' + want})")
          say()

      with subtest("still nobody logged in, and makima kept its process"):
          found = sessions(router)
          end = makima_state(router)
          say(f"== router at the end: logind sessions {found}, makima {end}")
          say()

      write_report()
      with open(os.path.join(os.environ["out"], "results.json"), "w") as f:
          json.dump(results, f, indent=2)

      with subtest("everything as the configuration says"):
          check_expected("router", results)
          assert got == [want for _, _, want in typed], got
          assert not [s for s in found if "CLASS=user" in s], found
          assert end["pid"] == boot["pid"] and end["restarts"] == 0, end
          assert end["no_session"] == 1 and end["reinit"] == boot["reinit"], end

      with subtest("keys reach the keyboard of their console, with makima stopped"):
          router.succeed("systemctl stop makima.service")
          check_routing(router)
    '';
  };

  /*
    A sway session under UWSM, with the makima of galago and bindings for
    foot alone: `*::foot` takes the bindings of `*` and turns a into b.
    makima has to run with the bindings of `*` from boot, switch to those
    of foot while foot has the focus once UWSM has exported the variables
    of the session, and go back to the bindings of `*` after the logout,
    all in the process that it started at boot.
  */
  swaySession = pkgs.testers.runNixOSTest {
    name = "makima-sway-session";

    nodes.machine =
      { pkgs, ... }:
      {
        imports = [
          yiyu
          graphicalVM
          (makimaFrom galago)
        ];
        services.makima.devices."*::foot".remap = galago.services.makima.devices."*".remap // {
          KEY_A = [ "KEY_B" ];
        };
        systemd.user.settings.Manager = galago.systemd.user.settings.Manager;

        programs.sway.enable = true;
        programs.uwsm.enable = true;
        # Only the export of the variables of the session; the sway plugin
        # of UWSM adds SWAYSOCK, which makima asks for the focused window
        environment.etc."sway/config".text = ''
          exec uwsm finalize
        '';
        environment.systemPackages = [ pkgs.foot ];
        # The sway plugin of UWSM sets XDG_CURRENT_DESKTOP to sway:wlroots
        # unless the desktop names are exclusive, and makima 0.10.3
        # recognizes sway only by the whole value
        programs.bash.loginShellInit = ''
          if [ "$(tty)" = /dev/tty1 ] && uwsm check may-start; then
            exec uwsm start -e -D sway -F -- /run/current-system/sw/bin/sway
          fi
        '';
      };

    skipTypeCheck = true;

    testScript = ''
      ${pyHelpers}

      CASES = [c for c in cases(PS2, "") if c[0] in {"a", "Caps Lock with [", "left Control with ["}]
      DEFAULT = {"a": ["KEY_A"], "Caps Lock with [": ["KEY_ESC"], "left Control with [": ["KEY_ESC"]}
      FOOT = {"a": ["KEY_B"], "Caps Lock with [": ["KEY_ESC"], "left Control with [": ["KEY_ESC"]}


      def swaymsg(args):
          sock = env_var(user_env(machine), "SWAYSOCK")
          return machine.succeed(AS_YIYU + f"SWAYSOCK={sock} swaymsg {args}")


      def focused_app():
          stack = [json.loads(swaymsg("-t get_tree"))]
          while stack:
              node = stack.pop()
              if node.get("focused"):
                  return node.get("app_id")
              stack += node.get("nodes", []) + node.get("floating_nodes", [])
          return None


      def wait_focus(app_id):
          for _ in range(60):
              if focused_app() == app_id:
                  return
              time.sleep(1)
          raise Exception(f"{app_id} never got the focus; {focused_app()} has it")


      start_all()
      results = {}
      machine.wait_for_unit("multi-user.target")
      machine.wait_for_unit("user@1000.service")

      with subtest("before the login: the bindings of * from boot"):
          machine.wait_until_succeeds(f"grep -q '{VIRTUAL}' /proc/bus/input/devices", timeout=120)
          time.sleep(16)
          boot = makima_state(machine)
          env = user_env(machine)
          say("== before the login")
          say_env(machine, env)
          say(f"  makima: {boot}")
          say_journal(machine)
          note_grabs(machine, "before the login")
          results["before"], _ = record_away(machine, CASES, "before")
          say_keys("before the login", results["before"])
          say()
          assert env_var(env, "XDG_SESSION_TYPE") is None, env
          assert boot["active"] == "active" and boot["virtual"] == 1, boot
          assert boot["restarts"] == 0 and boot["exits"] == 0 and boot["no_session"] == 1, boot

      with subtest("the login: makima follows the session of sway"):
          login(machine)
          machine.wait_until_succeeds(AS_YIYU + "systemctl --user show-environment | grep -q '^SWAYSOCK='", timeout=60)
          wait_journal(machine, "Running on sway, per application bindings enabled.", 1, timeout=30)
          # Two more reads of the user environment, so that makima has the
          # last of what UWSM exports
          time.sleep(12)
          session = makima_state(machine)
          env = user_env(machine)
          say("== in the session")
          say_env(machine, env)
          say(f"  makima: {session}")
          say_journal(machine)
          say()
          machine.screenshot("session")

      with subtest("foot has the focus: the bindings of *::foot"):
          # foot exits with a failure when stopped, so its unit goes away then
          machine.succeed(AS_YIYU + "systemd-run --user --unit=foot -p CollectMode=inactive-or-failed -p StandardOutput=file:/tmp/foot.log -p StandardError=file:/tmp/foot.err ${pkgs.foot}/bin/foot")
          wait_focus("foot")
          time.sleep(1)
          results["foot"], _ = record(machine, CASES, "foot")
          say_keys("with foot focused", results["foot"])

      with subtest("wev has the focus: the bindings of * again"):
          start_wev(machine)
          wait_focus("wev")
          time.sleep(1)
          results["wev"], _ = record(machine, CASES, "wev")
          say_keys("with wev focused", results["wev"])
          time.sleep(1)
          segments = wev_presses(machine.succeed("cat /tmp/wev.log"))
          wev = {case: segment for (case, _), segment in zip(CASES, segments[1:])}
          say(f"  wev got: {wev}")

      with subtest("foot gets the focus back"):
          swaymsg("""-- '[app_id="foot"]' focus""")
          wait_focus("foot")
          time.sleep(1)
          results["foot again"], _ = record(machine, CASES, "foot-again")
          say_keys("with foot focused again", results["foot again"])
          machine.screenshot("foot")
          say()

      with subtest("the logout: the bindings of * again"):
          # The clients would fail when sway goes away
          machine.succeed(AS_YIYU + "systemctl --user stop foot.service wev.service")
          n = journal_count(machine, NO_SESSION)
          logout(machine)
          wait_journal(machine, NO_SESSION, n + 1, timeout=30)
          time.sleep(6)
          after = makima_state(machine)
          env = user_env(machine)
          say("== after the logout")
          say_env(machine, env)
          say(f"  makima: {after}")
          say_journal(machine)
          results["after"], _ = record_away(machine, CASES, "after")
          say_keys("after the logout", results["after"])
          failed = failed_units(machine)
          say(f"  failed user units: {failed or 'none'}")
          say()

      write_report()
      with open(os.path.join(os.environ["out"], "results.json"), "w") as f:
          json.dump(results, f, indent=2)

      with subtest("each phase used the bindings it should, in the process of boot"):
          assert presses(results["before"]) == DEFAULT, results["before"]
          assert presses(results["foot"]) == FOOT, results["foot"]
          assert presses(results["wev"]) == DEFAULT, results["wev"]
          assert presses(results["foot again"]) == FOOT, results["foot again"]
          assert presses(results["after"]) == DEFAULT, results["after"]
          assert wev["a"] == ["a"] and wev["Caps Lock with ["] == ["Escape"], wev
          for state in [session, after]:
              assert state["pid"] == boot["pid"] and state["restarts"] == 0 and state["exits"] == 0, state
          assert session["running_on"] >= 1, session
          assert env_var(env, "XDG_SESSION_TYPE") is None and env_var(env, "WAYLAND_DISPLAY") is None, env
          assert not failed, failed
    '';
  };

  /*
    galago's graphical login: kwm under UWSM, which makima does not
    support for bindings per window, with galago's user.conf, kwm, UWSM,
    and makima after flake.patch.  The node logs in on tty1 to a bash
    profile that runs `uwsm check may-start` and then the UWSM entry of
    kwm, as the profile of yiyu does with river.  makima has to run from
    boot, keep its bindings in the session and after the logout, and
    keep its process throughout; a Wayland client has to get the
    remapped keys.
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

      nodes.galago =
        { config, pkgs, ... }:
        let
          # UWSM entry of kwm, which the kwm module sets up
          kwmEntry = config.programs.uwsm.waylandCompositors.kwm;
        in
        {
          imports = [
            yiyu
            graphicalVM
            (makimaFrom galago)
          ];
          systemd.user.settings.Manager = galago.systemd.user.settings.Manager;

          programs.kwm = {
            inherit (galago.programs.kwm) enable withUWSM package;
            extraPackages = [ pkgs.foot ];
          };
          programs.river.package = galago.programs.river.package;
          programs.uwsm.package = galago.programs.uwsm.package;
          systemd.defaultUnit = galago.systemd.defaultUnit;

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

      skipTypeCheck = true;

      testScript = ''
        ${pyHelpers}

        CASES = [c for c in cases(PS2, "") if c[0] in {
            "a", "[", "Caps Lock tapped", "Caps Lock held with a", "Caps Lock held 1 s, then a",
            "Caps Lock with [", "left Control with [", "right Control with [", "left Control with a",
            "Caps Lock with [, then a", "Caps Lock with Shift and [",
        }]


        def service_session_types(machine):
            """XDG_SESSION_TYPE in the environment of each running user service"""
            return machine.succeed("${serviceEnvs}").strip().splitlines()


        start_all()
        results = {}
        galago.wait_for_unit("multi-user.target")
        galago.wait_for_unit("user@1000.service")

        with subtest("before the login"):
            galago.wait_until_succeeds("[ -s /run/user/1000/probe-env ]")
            # gpg-agent and PipeWire start on demand, as on galago
            galago.succeed(AS_YIYU + "gpg-connect-agent /bye")
            galago.succeed(AS_YIYU + "systemctl --user start pipewire.service wireplumber.service")
            galago.wait_until_succeeds(f"grep -q '{VIRTUAL}' /proc/bus/input/devices", timeout=120)
            time.sleep(30)
            boot = makima_state(galago)
            env = user_env(galago)
            say("== before the login, 30 s after makima first ran")
            say_env(galago, env)
            say(f"  makima: {boot}")
            say_journal(galago)
            say(f"  logind sessions: {sessions(galago)}")
            failed = failed_units(galago)
            say(f"  failed user units: {failed or 'none'}")
            say("  running user services, with their XDG_SESSION_TYPE and WAYLAND_DISPLAY:")
            for line in service_session_types(galago):
                say(f"    {line}")
            note_grabs(galago, "before the login")
            results["before"], _ = record_away(galago, CASES, "before")
            say_keys("before the login", results["before"])
            say()
            assert env_var(env, "XDG_SESSION_TYPE") is None, env
            assert boot["active"] == "active" and boot["virtual"] == 1, boot
            assert boot["restarts"] == 0 and boot["exits"] == 0 and boot["no_session"] == 1, boot
            assert not failed, failed
            check_expected("before the login", results["before"])

        with subtest("the graphical login"):
            login(galago)
            wait_journal(galago, "unsupported compositor", 1, timeout=30)
            time.sleep(12)
            session = makima_state(galago)
            env = user_env(galago)
            say("== in the session")
            say_env(galago, env)
            say(f"  makima: {session}")
            say_journal(galago)
            say(f"  logind sessions: {sessions(galago)}")
            session_failed = failed_units(galago)
            say(f"  failed user units: {session_failed or 'none'}")
            say("  running user services, with their XDG_SESSION_TYPE and WAYLAND_DISPLAY:")
            for line in service_session_types(galago):
                say(f"    {line}")
            galago.screenshot("session")
            session_env = {k: env_var(env, k) for k in ["XDG_SESSION_TYPE", "WAYLAND_DISPLAY", "XDG_CURRENT_DESKTOP"]}

        with subtest("a Wayland client gets the remapped keys"):
            start_wev(galago)
            time.sleep(1)
            results["session"], count = record(galago, CASES, "session")
            time.sleep(1)
            segments = wev_presses(galago.succeed("cat /tmp/wev.log"))
            wev = {case: segment for (case, _), segment in zip(CASES, segments[1:])}
            say(f"== Keys in the session: {count} virtual keyboards; {len(segments) - 1} cases seen by wev")
            for case, _ in CASES:
                r = results["session"][case]
                say(f"  {case:28} {' '.join(r['presses']) or '(no key)':24} wev: {' '.join(wev.get(case, ['(missing)'])) or '(no key)'}")
            say()

        with subtest("the logout"):
            # wev would fail when the compositor goes away
            galago.succeed(AS_YIYU + "systemctl --user stop wev.service")
            n = journal_count(galago, NO_SESSION)
            logout(galago)
            wait_journal(galago, NO_SESSION, n + 1, timeout=30)
            time.sleep(6)
            after = makima_state(galago)
            env = user_env(galago)
            say("== after the logout")
            say_env(galago, env)
            say(f"  makima: {after}")
            say_journal(galago)
            failed = failed_units(galago)
            say(f"  failed user units: {failed or 'none'}")
            results["after"], _ = record_away(galago, CASES, "after")
            say_keys("after the logout", results["after"])
            say()

        write_report()
        with open(os.path.join(os.environ["out"], "results.json"), "w") as f:
            json.dump(results, f, indent=2)

        with subtest("the same bindings throughout, in the process of boot"):
            for phase in ["session", "after"]:
                check_expected(phase, results[phase])
                assert presses(results[phase]) == presses(results["before"]), (phase, results[phase])
            assert wev["Caps Lock held with a"] == ["Control+a"], wev
            assert wev["Caps Lock with ["] == ["Escape"], wev
            assert wev["left Control with ["] == ["Escape"], wev
            assert wev["right Control with ["] == ["Escape"], wev
            assert wev["a"] == ["a"], wev
            assert session_env["XDG_SESSION_TYPE"] == "wayland" and session_env["WAYLAND_DISPLAY"], session_env
            assert not session_failed and not failed, (session_failed, failed)
            for state in [session, after]:
                assert state["pid"] == boot["pid"] and state["restarts"] == 0 and state["exits"] == 0, state
            assert session["unsupported"] >= 1 and session["running_on"] == 0, session
            assert env_var(env, "XDG_SESSION_TYPE") is None and env_var(env, "WAYLAND_DISPLAY") is None, env
      '';
    };
}
