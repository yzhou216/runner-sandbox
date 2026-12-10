# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Compare locked versions of selected crates with crates.io.

Prints a Markdown table with, for each crate, the versions in the given
Cargo.lock, the newest release that is semver-compatible with each, and the
newest release overall, read from the sparse index.  It then lists the
requirements on Bevy crates of recent lightyear releases.
"""

import json
import sys
import tomllib
import urllib.request

CRATES = ["bevy", "lightyear", "wasm-bindgen", "serde", "rand", "getrandom", "clap"]


def index_path(name):
    name = name.lower()
    if len(name) <= 2:
        return f"{len(name)}/{name}"
    if len(name) == 3:
        return f"3/{name[0]}/{name}"
    return f"{name[:2]}/{name[2:4]}/{name}"


def releases(name):
    url = f"https://index.crates.io/{index_path(name)}"
    request = urllib.request.Request(url, headers={"User-Agent": "version-report"})
    with urllib.request.urlopen(request, timeout=30) as response:
        return [json.loads(line) for line in response.read().decode().splitlines() if line]


def parse(version):
    core = version.split("+")[0]
    pre = "-" in core
    return tuple(int(part) for part in core.split("-")[0].split(".")), pre


def compatible(a, b):
    """Whether b is semver-compatible with a, as Cargo's caret requirement"""
    if a[0] != 0:
        return a[0] == b[0]
    if a[1] != 0:
        return b[0] == 0 and a[1] == b[1]
    return b[:3] == a[:3]


def main(lock_path):
    with open(lock_path, "rb") as lock_file:
        lock = tomllib.load(lock_file)
    print("| Crate | Locked | Newest compatible | Newest |")
    print("| --- | --- | --- | --- |")
    index = {}
    for name in CRATES:
        index[name] = [
            r for r in releases(name) if not r["yanked"] and not parse(r["vers"])[1]
        ]
        stable = sorted(index[name], key=lambda r: parse(r["vers"])[0])
        newest = stable[-1]["vers"]
        locked = sorted(
            (p["version"] for p in lock["package"] if p["name"] == name),
            key=lambda v: parse(v)[0],
        )
        compat = []
        for version in locked:
            base = parse(version)[0]
            same = [r["vers"] for r in stable if compatible(base, parse(r["vers"])[0])]
            compat.append(same[-1] if same else "?")
        print(f"| {name} | {', '.join(locked)} | {', '.join(compat)} | {newest} |")

    print()
    print("Bevy requirement of the newest lightyear releases:")
    print()
    for release in sorted(index["lightyear"], key=lambda r: parse(r["vers"])[0])[-8:]:
        bevy = sorted({d["req"] for d in release["deps"] if d["name"].startswith("bevy")})
        print(f"- lightyear {release['vers']}: bevy crates {', '.join(bevy) or 'none'}")


if __name__ == "__main__":
    main(sys.argv[1])
