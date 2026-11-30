# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# A sway session under UWSM with the makima of galago, which has
# cyber-sushi/makima#67 and #68, without and with the change of this
# session after them.  From the swaySession test of the session
# flake/2026-11-30-makima-session-env of the sandbox, except that UWSM
# starts sway as the session entry that programs.uwsm.waylandCompositors
# writes does, without `-e -D sway`, so that XDG_CURRENT_DESKTOP is
# sway:wlroots.
{
  flakePath,
  prDiff,
}:
let
  flake = builtins.getFlake flakePath;

  # nixpkgs master of flake.lock with the pull requests of patched.nix
  inherit (import "${flake}/patched.nix" flake.inputs) nixpkgs-patched;
  pkgs = import nixpkgs-patched {
    system = "x86_64-linux";
    config = { };
    overlays = [ ];
  };
  inherit (pkgs) lib;

  galago = flake.nixosConfigurations.galago.config;

  # makima of galago, and the same with the change of this session
  makimaWithout = galago.services.makima.package;
  makimaWith = makimaWithout.overrideAttrs (prevAttrs: {
    patches = (prevAttrs.patches or [ ]) ++ [ prDiff ];
  });

  # The user that makima runs as, lingering as t3code makes yiyu linger
  yiyu = {
    users.users.yiyu = {
      isNormalUser = true;
      linger = true;
      password = "yiyu";
    };
  };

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

  /*
    makima has to run with the bindings of `*` from boot, and once UWSM
    has exported the variables of the session, use those of `*::foot`,
    which turn a into b, while foot has the focus (perWindow) or keep
    those of `*` (not perWindow), then go back to the bindings of `*`
    after the logout, all in the process that it started at boot.
  */
  swayUwsm =
    {
      name,
      package,
      perWindow,
    }:
    pkgs.testers.runNixOSTest {
      name = "makima-sway-uwsm-${name}";

      nodes.machine =
        { pkgs, ... }:
        {
          imports = [
            yiyu
            graphicalVM
            # makima of galago, with the package of this test
            {
              services.makima = {
                inherit (galago.services.makima) enable user devices;
                inherit package;
              };
            }
          ];
          services.makima.devices."*::foot".remap = galago.services.makima.devices."*".remap // {
            KEY_A = [ "KEY_B" ];
          };
          systemd.user.settings.Manager = galago.systemd.user.settings.Manager;

          programs.sway.enable = true;
          programs.uwsm = {
            enable = true;
            package = galago.programs.uwsm.package;
          };
          # Only the export of the variables of the session; the sway
          # plugin of UWSM adds SWAYSOCK, which makima asks for the
          # focused window
          environment.etc."sway/config".text = ''
            exec uwsm finalize
          '';
          environment.systemPackages = [ pkgs.foot ];
          # The Exec line of the session entry of sway that
          # programs.uwsm.waylandCompositors.sway would write
          programs.bash.loginShellInit = ''
            if [ "$(tty)" = /dev/tty1 ] && uwsm check may-start; then
              exec uwsm start -F -- /run/current-system/sw/bin/sway
            fi
          '';
        };

      skipTypeCheck = true;

      testScript = ''
        ${pyHelpers}

        PER_WINDOW = ${if perWindow then "True" else "False"}
        CASES = [c for c in cases(PS2, "") if c[0] in {"a", "Caps Lock with [", "left Control with ["}]
        DEFAULT = {"a": ["KEY_A"], "Caps Lock with [": ["KEY_ESC"], "left Control with [": ["KEY_ESC"]}
        FOOT = {"a": ["KEY_B"], "Caps Lock with [": ["KEY_ESC"], "left Control with [": ["KEY_ESC"]}
        IN_FOOT = FOOT if PER_WINDOW else DEFAULT
        RUNNING = "Running on sway, per application bindings enabled."
        UNSUPPORTED = "unsupported compositor: sway:wlroots"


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
        say("== makima ${name}: ${package}, patches ${lib.concatMapStringsSep " " baseNameOf (package.patches or [ ])}")

        with subtest("before the login: the bindings of * from boot"):
            machine.wait_until_succeeds(f"grep -q '{VIRTUAL}' /proc/bus/input/devices", timeout=120)
            time.sleep(16)
            boot = makima_state(machine)
            env = user_env(machine)
            say("== before the login")
            say_env(machine, env)
            say(f"  makima: {boot}")
            say_journal(machine)
            results["before"], _ = record_away(machine, CASES, "before")
            say_keys("before the login", results["before"])
            say()
            assert env_var(env, "XDG_SESSION_TYPE") is None, env
            assert boot["active"] == "active" and boot["virtual"] == 1, boot
            assert boot["restarts"] == 0 and boot["exits"] == 0 and boot["no_session"] == 1, boot

        with subtest("the login: UWSM exports sway:wlroots and makima follows the session"):
            login(machine)
            machine.wait_until_succeeds(AS_YIYU + "systemctl --user show-environment | grep -q '^SWAYSOCK='", timeout=60)
            wait_journal(machine, RUNNING if PER_WINDOW else UNSUPPORTED, 1, timeout=30)
            # Two more reads of the user environment, so that makima has the
            # last of what UWSM exports
            time.sleep(12)
            session = makima_state(machine)
            session_env = user_env(machine)
            say("== in the session")
            say_env(machine, session_env)
            say(f"  makima: {session}")
            say(f"  lines with '{RUNNING}': {journal_count(machine, RUNNING)}, with '{UNSUPPORTED}': {journal_count(machine, UNSUPPORTED)}")
            say_journal(machine)
            say()
            machine.screenshot("session")

        with subtest("foot has the focus"):
            # foot exits with a failure when stopped, so its unit goes away then
            machine.succeed(AS_YIYU + "systemd-run --user --unit=foot -p CollectMode=inactive-or-failed -p StandardOutput=file:/tmp/foot.log -p StandardError=file:/tmp/foot.err ${pkgs.foot}/bin/foot")
            wait_focus("foot")
            time.sleep(1)
            results["foot"], _ = record(machine, CASES, "foot")
            say_keys("with foot focused", results["foot"])

        with subtest("wev has the focus: the bindings of *"):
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
            assert env_var(session_env, "XDG_CURRENT_DESKTOP") == "sway:wlroots", session_env
            assert presses(results["before"]) == DEFAULT, results["before"]
            assert presses(results["foot"]) == IN_FOOT, results["foot"]
            assert presses(results["wev"]) == DEFAULT, results["wev"]
            assert presses(results["foot again"]) == IN_FOOT, results["foot again"]
            assert presses(results["after"]) == DEFAULT, results["after"]
            assert wev["a"] == ["a"] and wev["Caps Lock with ["] == ["Escape"], wev
            for state in [session, after]:
                assert state["pid"] == boot["pid"] and state["restarts"] == 0 and state["exits"] == 0, state
            if PER_WINDOW:
                assert session["running_on"] >= 1 and session["unsupported"] == 0, session
            else:
                assert session["running_on"] == 0 and session["unsupported"] >= 1, session
            assert env_var(env, "XDG_SESSION_TYPE") is None and env_var(env, "WAYLAND_DISPLAY") is None, env
            assert not failed, failed
      '';
    };
in
{
  withoutPr = swayUwsm {
    name = "without";
    package = makimaWithout;
    perWindow = false;
  };
  withPr = swayUwsm {
    name = "with";
    package = makimaWith;
    perWindow = true;
  };
}
