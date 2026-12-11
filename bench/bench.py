# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Measure milestone-2 client builds and servers in browsers under Xvfb.

    bench.py PHASE...

PHASE is firefox, server, chromium or memory.  The environment names the inputs:

    BENCH_WWW        one client build per directory, served at /<name>/
    BENCH_BIN        server-dev and server-release
    BENCH_OUT        where results go
    BENCH_VARIANTS   builds measured in Firefox, in order
    BENCH_CHROMIUM   builds measured in Chrome
    BENCH_SERVER_CLIENT  the build the server phase's clients run
    BENCH_REPS, BENCH_LOADS, BENCH_SECONDS

A load run opens a fresh browser profile at a build and records when the
page reported each probe mark and when the screen first showed the board
and a piece, both in milliseconds since navigation started.  A session run
waits for the first piece, then presses the same keys for BENCH_SECONDS and
records the frame times the page reported and the processor time of the
browser's processes and of the game server.  Results go to
BENCH_OUT/results.jsonl, one line per run.
"""

import datetime
import json
import os
import pathlib
import re
import signal
import statistics
import subprocess
import sys
import tempfile
import threading
import time

WWW = pathlib.Path(os.environ["BENCH_WWW"])
BIN = pathlib.Path(os.environ["BENCH_BIN"])
OUT = pathlib.Path(os.environ["BENCH_OUT"])
VARIANTS = os.environ.get("BENCH_VARIANTS", "dev").split()
CHROMIUM = os.environ.get("BENCH_CHROMIUM", "dev").split()
SERVER_CLIENT = os.environ.get("BENCH_SERVER_CLIENT", VARIANTS[-1])
REPS = int(os.environ.get("BENCH_REPS", "2"))
LOADS = int(os.environ.get("BENCH_LOADS", "3"))
SECONDS = float(os.environ.get("BENCH_SECONDS", "60"))
DISPLAY = os.environ["DISPLAY"]
HERE = pathlib.Path(__file__).resolve().parent
TICK = os.sysconf("SC_CLK_TCK")
PAGES = OUT / "pages"
RUNS = OUT / "runs"
TMP = pathlib.Path(tempfile.mkdtemp(prefix="bench-"))

# Window size and the part of it that holds the main board
W, H = 1024, 1080
X0, X1, Y0, Y1 = 300, 716, 200, 1040

# Keys every half second: move and rotate, and hold at 20 s and 40 s
KEYS = ["Left", "Left", "Up", "Right", "Right", "Up"]

FIREFOX_PREFS = {
    "browser.aboutwelcome.enabled": False,
    "browser.shell.checkDefaultBrowser": False,
    "browser.startup.homepage_override.mstone": "ignore",
    "browser.sessionstore.resume_from_crash": False,
    "browser.tabs.warnOnClose": False,
    "browser.translations.automaticallyPopup": False,
    "datareporting.policy.dataSubmissionPolicyBypassNotification": True,
    "datareporting.policy.firstRunURL": "",
    "datareporting.healthreport.uploadEnabled": False,
    "toolkit.telemetry.reportingpolicy.firstRun": False,
    "app.update.disabledForTesting": True,
    # Full-resolution performance.now() for the frame probes
    "privacy.reduceTimerPrecision": False,
}


def say(message):
    print(f"{time.strftime('%H:%M:%S')} {message}", flush=True)


def xdotool(*args):
    return subprocess.run(
        ["xdotool", *map(str, args)], capture_output=True, text=True
    ).stdout


def screenshot(path, x=0, width=W):
    subprocess.Popen(
        ["ffmpeg", "-loglevel", "error", "-y", "-f", "x11grab",
         "-video_size", f"{width}x{H}", "-i", f"{DISPLAY}+{x},0",
         "-frames:v", "1", str(path)]
    )


def save_png(path, frame):
    subprocess.run(
        ["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo",
         "-pix_fmt", "rgb24", "-video_size", f"{W}x{H}", "-i", "-",
         str(path)],
        input=frame, check=False,
    )


# Processes


def proc_info(pid):
    try:
        stat = pathlib.Path(f"/proc/{pid}/stat").read_text()
        status = pathlib.Path(f"/proc/{pid}/status").read_text()
        cmdline = pathlib.Path(f"/proc/{pid}/cmdline").read_bytes().split(b"\0")
    except OSError:
        return None
    comm = stat[stat.index("(") + 1:stat.rindex(")")]
    fields = stat[stat.rindex(")") + 2:].split()
    rss = re.search(r"VmRSS:\s+(\d+)", status)
    kind = next(
        (arg.decode().split("=", 1)[1] for arg in cmdline
         if arg.startswith(b"--type=")),
        None,
    )
    return {
        "comm": f"{comm} ({kind})" if kind else comm,
        "ppid": int(fields[1]),
        "ticks": int(fields[11]) + int(fields[12]),
        "rss_kb": int(rss.group(1)) if rss else 0,
    }


def descendants(roots):
    parents = {}
    for entry in pathlib.Path("/proc").iterdir():
        if entry.name.isdigit() and (info := proc_info(entry.name)):
            parents.setdefault(info["ppid"], []).append(int(entry.name))
    found, todo = set(), list(roots)
    while todo:
        pid = todo.pop()
        if pid not in found:
            found.add(pid)
            todo.extend(parents.get(pid, []))
    return found


def snapshot(pids):
    return {pid: info for pid in pids if (info := proc_info(pid))}


def cpu_by_comm(before, after, seconds):
    """Percent of one core per process name between two snapshots."""
    used = {}
    for pid, info in after.items():
        start = before.get(pid, {"ticks": 0})["ticks"]
        used[info["comm"]] = used.get(info["comm"], 0) + info["ticks"] - start
    return {comm: round(100 * ticks / TICK / seconds, 1)
            for comm, ticks in sorted(used.items())}


# Page logs


def page(run):
    """Probe lines a page posted: origin, marks, frames and errors."""
    path = PAGES / f"{run}.log"
    result = {"origin": None, "marks": {}, "frames": [], "errors": [],
              "console": 0}
    if not path.exists():
        return result
    for line in path.read_text(errors="replace").splitlines():
        arrived, _, text = line.partition(" ")
        words = text.split()
        if text.startswith("bench origin"):
            result["origin"] = float(words[2])
        elif text.startswith("bench mark"):
            result["marks"].setdefault(words[2], float(words[3]))
        elif text.startswith("bench frames"):
            fields = dict(word.split("=", 1) for word in words[3:])
            result["frames"].append({
                "at": float(words[2]),
                **{key: [None if v == "-" else float(v)
                         for v in fields[key].split(",")]
                   for key in ("dt", "main", "work")},
            })
        elif text.startswith("bench error") or text.startswith("console error"):
            result["errors"].append(text[:500])
        elif text.startswith("console"):
            result["console"] += 1
    return result


def wait_for(predicate, timeout, step=0.2):
    deadline = time.time() + timeout
    while time.time() < deadline:
        if predicate():
            return True
        time.sleep(step)
    return False


def stats(values):
    values = sorted(v for v in values if v is not None)
    if not values:
        return {}
    at = lambda q: values[min(len(values) - 1, int(len(values) * q))]
    return {"n": len(values), "mean": round(statistics.fmean(values), 3),
            "p50": at(0.5), "p95": at(0.95), "p99": at(0.99),
            "max": values[-1]}


# Screen watcher


def masks(channel, table):
    return int.from_bytes(channel.translate(table), "big")


DARK = bytes(1 if v < 40 else 0 for v in range(256))
BRIGHT = bytes(1 if v > 150 else 0 for v in range(256))
STRONG = bytes(1 if v > 200 else 0 for v in range(256))
WEAK = bytes(1 if v < 140 else 0 for v in range(256))


def detect(frame):
    """Count dark, white and colored pixels on every other row of the board.

    White pixels on a dark board are the tile labels and the text, which the
    first rendered frame shows; colored pixels are tiles of a piece.
    """
    region = b"".join(
        frame[(y * W + X0) * 3:(y * W + X1) * 3] for y in range(Y0, Y1, 2)
    )
    r, g, b = region[0::3], region[1::3], region[2::3]
    dark = (masks(r, DARK) & masks(g, DARK) & masks(b, DARK)).bit_count()
    bright = (masks(r, BRIGHT) & masks(g, BRIGHT) & masks(b, BRIGHT)).bit_count()
    colored = (
        (masks(r, STRONG) | masks(g, STRONG) | masks(b, STRONG))
        & (masks(r, WEAK) | masks(g, WEAK) | masks(b, WEAK))
    ).bit_count()
    mostly_dark = dark > 0.6 * len(r)
    return mostly_dark and bright >= 500, mostly_dark and colored >= 300


class Watcher(threading.Thread):
    """Grab the first window's area 10 times a second until the board and a
    piece have shown."""

    def __init__(self):
        super().__init__(daemon=True)
        self.board = self.piece = None
        self.stopped = False
        self.grab = subprocess.Popen(
            ["ffmpeg", "-loglevel", "error", "-f", "x11grab", "-framerate", "10",
             "-video_size", f"{W}x{H}", "-i", f"{DISPLAY}+0,0",
             "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
            stdout=subprocess.PIPE,
        )
        self.start()

    def run(self):
        size = W * H * 3
        while not self.stopped and not (self.board and self.piece):
            frame = self.grab.stdout.read(size)
            at = time.time()
            if len(frame) < size:
                break
            board, piece = detect(frame)
            if board and not self.board:
                self.board = (at, frame)
            if piece and not self.piece:
                self.piece = (at, frame)
        self.grab.kill()

    def stop(self):
        self.stopped = True
        self.join(timeout=5)
        self.grab.kill()


# Programs


class GameServer:
    def __init__(self, build, env=None, name=None):
        self.log_path = OUT / "servers" / f"{name or build}.log"
        self.log_path.parent.mkdir(parents=True, exist_ok=True)
        self.log = open(self.log_path, "w")
        self.proc = subprocess.Popen(
            [str(BIN / f"server-{build}"), "--config", str(TMP / "config.json")],
            stdout=self.log, stderr=subprocess.STDOUT,
            env={**os.environ, **(env or {})}, cwd=TMP,
        )
        time.sleep(2)
        assert self.proc.poll() is None, f"server-{build} exited"

    def connections(self):
        return self.log_path.read_text(errors="replace").count(") connected")

    def stop(self):
        self.proc.send_signal(signal.SIGINT)
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            self.proc.wait()
        self.log.close()


class Browser:
    def __init__(self, kind, run, url, x=0, known=(), console_stdout=False):
        self.kind, self.run, self.x = kind, run, x
        self.dir = RUNS / run
        self.dir.mkdir(parents=True, exist_ok=True)
        home = pathlib.Path(tempfile.mkdtemp(prefix=f"{kind}-", dir=TMP))
        if kind == "firefox":
            prefs = {**FIREFOX_PREFS,
                     "devtools.console.stdout.content": console_stdout}
            (home / "user.js").write_text("".join(
                f"user_pref({json.dumps(k)}, {json.dumps(v)});\n"
                for k, v in prefs.items()))
            (home / "xulstore.json").write_text(json.dumps({
                "chrome://browser/content/browser.xhtml": {"main-window": {
                    "screenX": str(x), "screenY": "0", "width": str(W),
                    "height": str(H), "sizemode": "normal"}}}))
            command = ["firefox", "--no-remote", "--new-instance",
                       "--profile", str(home), url]
            pattern = "firefox"
        else:
            command = [
                "google-chrome", f"--user-data-dir={home}", "--no-first-run",
                "--no-default-browser-check", "--disable-search-engine-choice-screen",
                "--password-store=basic", "--no-sandbox", "--test-type",
                f"--window-position={x},0", f"--window-size={W},{H}",
                "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist",
                "--enable-logging=stderr", "--v=0", url]
            pattern = "chrome|Chrome"
        self.log = open(self.dir / f"{kind}.log", "w")
        self.launched = time.time()
        self.proc = subprocess.Popen(command, stdout=self.log,
                                     stderr=subprocess.STDOUT,
                                     start_new_session=True)
        self.window = None

        def found():
            ids = set(xdotool("search", "--onlyvisible", "--class", pattern).split())
            new = sorted(ids - set(known))
            if new:
                self.window = new[0]
            return bool(new)

        assert wait_for(found, 60), f"no window for {run}"
        xdotool("windowsize", self.window, W, H)
        xdotool("windowmove", self.window, x, 0)

    def pids(self):
        return descendants([self.proc.pid])

    def focus(self):
        xdotool("mousemove", "--window", self.window, W // 2, 600, "click", 1)
        xdotool("windowfocus", "--sync", self.window)

    def close(self):
        pids = self.pids()
        for sig in (signal.SIGTERM, signal.SIGKILL):
            for pid in pids:
                try:
                    os.kill(pid, sig)
                except ProcessLookupError:
                    pass
            if sig == signal.SIGTERM:
                try:
                    self.proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    pass
        self.proc.wait()
        self.log.close()
        time.sleep(1)


def url(variant, run, console):
    return (f"http://127.0.0.1:8000/{variant}/?run={run}"
            + ("&console=1" if console else ""))


def record(result):
    with open(OUT / "results.jsonl", "a") as out:
        out.write(json.dumps(result) + "\n")
    say(json.dumps({k: v for k, v in result.items()
                    if k not in ("frames", "cpu", "samples", "updates")}))


def has_piece(run):
    return lambda: "first-piece" in page(run)["marks"]


# Runs


def load_run(kind, variant, rep, number):
    run = f"{kind}-{variant}-r{rep}-load{number}"
    watcher = Watcher()
    browser = Browser(kind, run, url(variant, run, True), console_stdout=True)
    reached = wait_for(lambda: has_piece(run)() and watcher.piece, 90)
    time.sleep(1.5)
    watcher.stop()
    browser.close()
    result = page(run)
    origin = result["origin"]
    shown = {}
    for name, seen in (("board", watcher.board), ("piece", watcher.piece)):
        if seen and origin:
            shown[name] = round(seen[0] * 1000 - origin, 1)
            if number == 1 and rep == 1:
                save_png(RUNS / run / f"{name}.png", seen[1])
    record({
        "type": "load", "kind": kind, "variant": variant, "rep": rep,
        "load": number, "run": run, "reached": bool(reached),
        "startup_ms": round(origin - browser.launched * 1000, 1) if origin else None,
        "marks": result["marks"], "shown": shown, "errors": result["errors"],
        "console_lines": result["console"],
    })


def play(browsers, seconds, shots=()):
    """Press the keys of the script, each to every browser in turn."""
    start = time.time()
    shots = list(shots)
    for i in range(int(seconds * 2)):
        at = start + i * 0.5
        while shots and shots[0][0] <= at - start:
            shots.pop(0)[1]()
        time.sleep(max(0.0, at - time.time()))
        key = "x" if i in (40, 80) else KEYS[i % len(KEYS)]
        for browser in browsers:
            if len(browsers) > 1:
                xdotool("windowfocus", "--sync", browser.window)
            xdotool("key", key)
    time.sleep(max(0.0, start + seconds - time.time()))
    for _, shot in shots:
        shot()


def frame_stats(result, t0, t1):
    """Frame statistics from the batches the page reported in [t0, t1]."""
    origin = result["origin"]
    batches = [b for b in result["frames"]
               if origin and t0 * 1000 <= origin + b["at"] <= t1 * 1000]
    dt = [v for b in batches for v in b["dt"]]
    out = {key: stats([v for b in batches for v in b[key]])
           for key in ("dt", "main", "work")}
    out["frames"] = len(dt)
    out["fps"] = round(1000 * len(dt) / sum(dt), 2) if dt else None
    return out


def session_run(kind, variant, rep, server):
    run = f"{kind}-{variant}-r{rep}-session"
    browser = Browser(kind, run, url(variant, run, False))
    reached = wait_for(has_piece(run), 90)
    time.sleep(2)
    browser.focus()
    time.sleep(1)
    watched = browser.pids() | {server.proc.pid}
    before, t0 = snapshot(watched), time.time()
    shot = lambda name: lambda: screenshot(RUNS / run / f"{name}.png")
    play([browser], SECONDS, [(5, shot("05s")), (30, shot("30s")), (SECONDS, shot("end"))])
    after, t1 = snapshot(browser.pids() | {server.proc.pid}), time.time()
    time.sleep(1.5)
    browser.close()
    result = page(run)
    browser_after = {p: i for p, i in after.items() if p != server.proc.pid}
    cpu = cpu_by_comm(before, browser_after, t1 - t0)
    server_cpu = cpu_by_comm(before, {server.proc.pid: after[server.proc.pid]}, t1 - t0)
    record({
        "type": "session", "kind": kind, "variant": variant, "rep": rep,
        "run": run, "reached": bool(reached), "seconds": round(t1 - t0, 2),
        **frame_stats(result, t0, t1),
        "cpu": cpu, "cpu_total": round(sum(cpu.values()), 1),
        "server_cpu": sum(server_cpu.values()),
        "rss_max_kb": max((i["rss_kb"] for i in browser_after.values()), default=0),
        "errors": result["errors"],
    })


def browser_phase(kind, variants, reps, loads):
    for rep in range(1, reps + 1):
        for variant in (variants if rep % 2 else variants[::-1]):
            server = GameServer("dev", name=f"{kind}-{variant}-r{rep}")
            try:
                for number in range(1, loads + 1):
                    load_run(kind, variant, rep, number)
                session_run(kind, variant, rep, server)
            except Exception as error:  # Keep going with the other builds
                record({"type": "error", "kind": kind, "variant": variant,
                        "rep": rep, "error": repr(error)})
            finally:
                server.stop()


def server_run(mode, env, build, clients):
    name = f"server-{mode}-{build}-{clients}c"
    server = GameServer(build, env, name=name)
    browsers, runs = [], []
    try:
        for k in range(clients):
            run = f"{name}-client{k}"
            runs.append(run)
            browsers.append(Browser("firefox", run, url(SERVER_CLIENT, run, False),
                                    x=k * W, known=[b.window for b in browsers]))
        reached = wait_for(lambda: all(has_piece(r)() for r in runs), 120)
        time.sleep(2)
        for browser in browsers:
            browser.focus()
        time.sleep(1)
        pid = server.proc.pid
        offset = server.log_path.stat().st_size
        before, t0 = snapshot([pid]), time.time()
        rss = []
        sampler_done = threading.Event()

        def sample():
            while not sampler_done.wait(5):
                if info := proc_info(pid):
                    rss.append(info["rss_kb"])

        sampler = threading.Thread(target=sample, daemon=True)
        sampler.start()
        play(browsers, SECONDS, [(SECONDS, lambda: screenshot(
            OUT / "servers" / f"{name}.png", 0, W * clients))])
        after, t1 = snapshot([pid]), time.time()
        sampler_done.set()
        status = pathlib.Path(f"/proc/{pid}/status").read_text()
        with open(server.log_path, errors="replace") as log:
            log.seek(offset)
            lines = [re.sub(r"\x1b\[[0-9;]*m", "", line) for line in log
                     if "bench server" in line]
        windows = [dict((k, float(v)) for k, v in re.findall(r"(\w+)=([\d.]+)", line))
                   for line in lines]
        updates = sum(w["updates"] for w in windows)
        ticks = sum(w["ticks"] for w in windows)
        weighted = lambda key, count: (
            round(sum(w[key] * w[count] for w in windows) / max(1, sum(w[count] for w in windows)), 2))
        record({
            "type": "server", "mode": mode, "build": build, "clients": clients,
            "reached": bool(reached), "connections": server.connections(),
            "seconds": round(t1 - t0, 2),
            "cpu": sum(cpu_by_comm(before, after, t1 - t0).values()),
            "rss_kb_max": max(rss, default=0),
            "hwm_kb": int(re.search(r"VmHWM:\s+(\d+)", status).group(1)),
            "updates_per_s": round(updates / (5 * max(1, len(windows))), 1),
            "update_mean_us": weighted("updates_mean_us", "updates"),
            "update_p99_us_max": max((w["updates_p99_us"] for w in windows), default=None),
            "ticks_per_s": round(ticks / (5 * max(1, len(windows))), 1),
            "tick_mean_us": weighted("ticks_mean_us", "ticks"),
            "tick_p99_us_max": max((w["ticks_p99_us"] for w in windows), default=None),
            "tick_max_us": max((w["ticks_max_us"] for w in windows), default=None),
            "windows": len(windows),
            "errors": [e for r in runs for e in page(r)["errors"]],
        })
    except Exception as error:
        record({"type": "error", "mode": mode, "build": build,
                "clients": clients, "error": repr(error)})
    finally:
        for browser in browsers:
            browser.close()
        server.stop()


def server_phase():
    for mode, env in (("busy", {}), ("wait1ms", {"BENCH_WAIT_MS": "1"})):
        for clients in (1, 3):
            for build in ("dev", "release"):
                server_run(mode, env, build, clients)


def memory_run(mode, env, build, clients, seconds=180):
    """Sample the server's resident memory every 2 s from its start."""
    name = f"memory-{mode}-{build}-{clients}c"
    started = time.time()
    server = GameServer(build, env, name=name)
    pid = server.proc.pid
    browsers, samples = [], []
    done = threading.Event()

    def sample():
        while not done.is_set():
            if info := proc_info(pid):
                samples.append([round(time.time() - started, 1), info["rss_kb"]])
            done.wait(2)

    sampler = threading.Thread(target=sample, daemon=True)
    sampler.start()
    try:
        for k in range(clients):
            run = f"{name}-client{k}"
            browsers.append(Browser("firefox", run, url(SERVER_CLIENT, run, False),
                                    x=k * W, known=[b.window for b in browsers]))
        if browsers:
            wait_for(lambda: all(has_piece(b.run)() for b in browsers), 120)
            for browser in browsers:
                browser.focus()
            play(browsers, max(0, started + seconds - time.time()))
        else:
            time.sleep(max(0, started + seconds - time.time()))
        done.set()
        sampler.join()
        status = pathlib.Path(f"/proc/{pid}/status").read_text()
        updates, total = [], 0
        for line in server.log_path.read_text(errors="replace").splitlines():
            line = re.sub(r"\x1b\[[0-9;]*m", "", line)
            stamp = re.search(r"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?)Z", line)
            count = re.search(r"bench server updates=(\d+)", line)
            if stamp and count:
                when = datetime.datetime.fromisoformat(stamp.group(1)[:26]).replace(
                    tzinfo=datetime.timezone.utc).timestamp()
                total += int(count.group(1))
                updates.append([round(when - started, 1), total])
        record({
            "type": "memory", "mode": mode, "build": build, "clients": clients,
            "connections": server.connections(), "samples": samples,
            "updates": updates,
            "hwm_kb": int(re.search(r"VmHWM:\s+(\d+)", status).group(1)),
        })
    except Exception as error:
        record({"type": "error", "mode": mode, "build": build,
                "clients": clients, "error": repr(error)})
    finally:
        done.set()
        for browser in browsers:
            browser.close()
        server.stop()


def memory_phase():
    busy, wait = {}, {"BENCH_WAIT_MS": "1"}
    for mode, env, build, clients in (
        ("busy", busy, "dev", 0), ("busy", busy, "release", 0),
        ("busy", busy, "dev", 1), ("busy", busy, "release", 1),
        ("wait1ms", wait, "dev", 1),
    ):
        memory_run(mode, env, build, clients)


def main():
    for path in (PAGES, RUNS):
        path.mkdir(parents=True, exist_ok=True)
    # The deterministic bag, for the server and every build of the client
    config = json.dumps({
        "bag": "Deterministic", "animate_title": True,
        "server_addr": "127.0.0.1", "server_port": 1337,
        "replication_interval_ms": 16})
    for directory in [TMP, *filter(pathlib.Path.is_dir, WWW.iterdir())]:
        (directory / "config.json").write_text(config)
    web = subprocess.Popen(
        [sys.executable, str(HERE / "serve.py"), str(WWW), str(PAGES), "8000"],
        stderr=open(OUT / "http.log", "w"))
    time.sleep(1)
    try:
        for phase in sys.argv[1:]:
            say(f"phase {phase}")
            if phase == "firefox":
                browser_phase("firefox", VARIANTS, REPS, LOADS)
            elif phase == "chromium":
                browser_phase("chrome", CHROMIUM, 1, 2)
            elif phase == "server":
                server_phase()
            elif phase == "memory":
                memory_phase()
    finally:
        web.kill()


if __name__ == "__main__":
    main()
