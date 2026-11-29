#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Find graphical libraries in the runtime closures of what router installs.

Closures come from the narinfo files of the binary caches, so nothing is
built.  A path that no cache has falls back to its derivation: its
references are taken to be the input paths that its environment names,
leaving out the build-only inputs, which is weaker evidence.

Usage: closures.py RESULTS DRVS_JSON
"""

import collections
import concurrent.futures
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request

CACHES = [
    "https://cache.nixos.org",
    "https://nix-community.cachix.org",
    "https://yzhou216.cachix.org",
]
STORE = "/nix/store/"

MARKERS = [
    ("libX11", r"^libx11-\d"),
    ("libxcb", r"^libxcb-\d"),
    ("wayland", r"^wayland-\d"),
    ("gtk+3", r"^gtk\+3-\d"),
    ("gtk4", r"^gtk4-\d"),
    ("gtk+2", r"^gtk\+-2\."),
    ("Qt", r"^qt[a-z0-9]*-[56]\.\d|^python3[0-9.]*-(pyqt[56]|pyside[26])-"),
    ("mesa", r"^mesa-\d|^mesa-libgbm|^libgbm-\d"),
    ("libglvnd", r"^libglvnd-\d"),
    ("SDL", r"^(sdl2-compat|sdl3|sdl2)-\d"),
    ("webkitgtk", r"^webkitgtk"),
    ("electron", r"^electron-(unwrapped-)?\d"),
]
RENDER = [
    ("cairo", r"^cairo-\d"),
    ("pango", r"^pango-\d"),
    ("fontconfig", r"^fontconfig-\d"),
    ("freetype", r"^freetype-\d"),
    ("harfbuzz", r"^harfbuzz-\d"),
    ("gdk-pixbuf", r"^gdk-pixbuf-\d"),
    ("librsvg", r"^librsvg-\d"),
    ("pixman", r"^pixman-\d"),
]
AUX = [
    ("libdrm", r"^libdrm-\d"),
    ("vulkan-loader", r"^vulkan-loader-\d"),
    ("libxkbcommon", r"^libxkbcommon-\d"),
    ("libepoxy", r"^libepoxy-\d"),
    ("libva", r"^libva-\d"),
    ("libvdpau", r"^libvdpau-\d"),
    ("alsa-lib", r"^alsa-lib-\d"),
    ("libpulseaudio", r"^libpulseaudio-\d"),
    ("pipewire", r"^pipewire-\d"),
    ("cups", r"^cups-\d"),
    ("libnotify", r"^libnotify-\d"),
    ("libinput", r"^libinput-\d"),
    ("xorg-server", r"^xorg-server-\d"),
]
COMPILED = {
    group: [(label, re.compile(rx, re.I)) for label, rx in table]
    for group, table in (("markers", MARKERS), ("render", RENDER), ("aux", AUX))
}

# Environment keys that only matter while building
BUILD_ONLY = {
    "nativeBuildInputs",
    "propagatedNativeBuildInputs",
    "depsBuildBuild",
    "depsBuildBuildPropagated",
    "depsBuildTarget",
    "depsBuildTargetPropagated",
    "stdenv",
    "builder",
    "args",
    "src",
    "srcs",
    "patches",
}
DEPS_KEY = re.compile(r"(Deps|deps|vendor|Vendor)$")


def norm(p):
    return p if p.startswith(STORE) else STORE + p


def name_of(p):
    return os.path.basename(p)[33:]


def hash_of(p):
    return os.path.basename(p)[:32]


def classify(path, group):
    n = name_of(path)
    return [label for label, rx in COMPILED[group] if rx.search(n)]


def fetch_narinfo(h):
    for cache in CACHES:
        url = f"{cache}/{h}.narinfo"
        for attempt in range(5):
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "graphic-audit"})
                with urllib.request.urlopen(req, timeout=30) as r:
                    text = r.read().decode()
                refs, deriver = [], None
                for line in text.splitlines():
                    if line.startswith("References:"):
                        refs = line.split()[1:]
                    elif line.startswith("Deriver:"):
                        deriver = line.split()[1]
                return cache, [norm(x) for x in refs], deriver
            except urllib.error.HTTPError as e:
                if e.code in (403, 404):
                    break
                time.sleep(1 + attempt)
            except Exception:
                time.sleep(1 + attempt)
    return None, None, None


def load_drvs(path):
    if not path or not os.path.exists(path):
        return {}, {}
    with open(path) as f:
        data = json.load(f)
    if isinstance(data, dict) and isinstance(data.get("derivations"), dict):
        data = data["derivations"]
    drvs, out2drv = {}, {}
    for key, d in data.items():
        dp = norm(key)
        outputs = {}
        for on, o in (d.get("outputs") or {}).items():
            p = o.get("path") if isinstance(o, dict) else None
            if p:
                outputs[on] = norm(p)
                out2drv[norm(p)] = (dp, on)
        inputs = d.get("inputs")
        if isinstance(inputs, dict):
            idrvs, isrcs = inputs.get("drvs", {}), inputs.get("srcs", [])
        else:
            idrvs, isrcs = d.get("inputDrvs", {}), d.get("inputSrcs", [])
        input_drvs = {}
        for k2, v in (idrvs or {}).items():
            outs = v.get("outputs", []) if isinstance(v, dict) else v
            input_drvs[norm(k2)] = list(outs or [])
        env = dict(d.get("env") or {})
        attrs = {}
        if isinstance(env.get("__json"), str):
            try:
                attrs = json.loads(env.pop("__json"))
            except ValueError:
                attrs = {}
        if isinstance(d.get("structuredAttrs"), dict):
            attrs.update(d["structuredAttrs"])
        merged = {**env, **attrs}
        has_src = bool(merged.get("src") or merged.get("srcs"))
        kept = {
            k: v
            for k, v in merged.items()
            if k not in BUILD_ONLY and not (has_src and DEPS_KEY.search(k))
        }
        drvs[dp] = {
            "name": d.get("name") or merged.get("name"),
            "outputs": outputs,
            "input_drvs": input_drvs,
            "input_srcs": [norm(s) for s in isrcs or []],
            "text": json.dumps(kept),
            "has_src": has_src,
        }
    return drvs, out2drv


class Graph:
    def __init__(self, drvs, out2drv):
        self.drvs, self.out2drv = drvs, out2drv
        self.refs, self.src = {}, {}

    def drv_refs(self, path):
        dp, on = self.out2drv[path]
        d = self.drvs[dp]
        cands = list(d["input_srcs"])
        for idp, outs in d["input_drvs"].items():
            idrv = self.drvs.get(idp)
            if idrv:
                cands += [idrv["outputs"][o] for o in outs if o in idrv["outputs"]]
        refs = [c for c in cands if hash_of(c) in d["text"]]
        refs += [p for o, p in d["outputs"].items() if o in ("out", "lib") and p != path]
        return sorted(set(refs) - {path})

    def lookup(self, path):
        cache, refs, _ = fetch_narinfo(hash_of(path))
        if cache:
            return cache, sorted(set(refs) - {path})
        if path in self.out2drv:
            kind = "drv-package" if self.drvs[self.out2drv[path][0]]["has_src"] else "drv-config"
            return kind, self.drv_refs(path)
        return "unknown", []

    def expand(self, roots):
        frontier = [r for r in roots if r and r not in self.refs]
        with concurrent.futures.ThreadPoolExecutor(64) as ex:
            while frontier:
                frontier = [p for p in dict.fromkeys(frontier) if p not in self.refs]
                nxt = []
                for p, (src, refs) in zip(frontier, ex.map(self.lookup, frontier)):
                    self.refs[p], self.src[p] = refs, src
                    nxt += [r for r in refs if r not in self.refs]
                frontier = nxt

    def closure(self, roots):
        """Return the closure of `roots` and the BFS parent of each path"""
        parent = {r: None for r in roots}
        queue = collections.deque(roots)
        while queue:
            p = queue.popleft()
            for r in self.refs.get(p, []):
                if r not in parent:
                    parent[r] = p
                    queue.append(r)
        return parent

    @staticmethod
    def chain(parent, p):
        out = []
        while p is not None:
            out.append(name_of(p))
            p = parent[p]
        return list(reversed(out))

    def analyze(self, roots):
        roots = [r for r in dict.fromkeys(roots) if r]
        parent = self.closure(roots)
        closure = set(parent)
        referrers = collections.defaultdict(list)
        for q in closure:
            for r in self.refs.get(q, []):
                referrers[r].append(q)
        result = {
            "roots": {name_of(r): self.src.get(r) for r in roots},
            "size": len(closure),
            "sources": dict(collections.Counter(self.src.get(p) for p in closure)),
            "notCached": sorted(name_of(p) for p in closure if self.src.get(p) not in CACHES),
            "markers": {},
            "render": {},
            "aux": {},
        }
        for p in sorted(closure, key=name_of):
            for group in ("markers", "render", "aux"):
                for label in classify(p, group):
                    entry = {"path": name_of(p), "fullPath": p}
                    if group == "markers":
                        entry["chain"] = self.chain(parent, p)
                        entry["referrers"] = sorted(name_of(q) for q in referrers[p])
                    result[group].setdefault(label, []).append(entry)
        return result


def collect_items(main, variants, enabled):
    items = []
    for d in main.get("systemPackages", []):
        for p in d["packages"]:
            items.append({"kind": "systemPackages", "file": d["file"], **p})
    for user, pkgs in (main.get("userPackages") or {}).items():
        for p in pkgs:
            items.append({"kind": f"users.users.{user}.packages", "file": None, **p})
    for o in main.get("options", []):
        res = o.get("result") or {}
        pkgs = []
        if "package" in res:
            pkgs = [res["package"]]
        elif "list" in res:
            pkgs = [x for x in res["list"] if isinstance(x, dict) and x.get("outPath")]
        for p in pkgs:
            items.append({"kind": "option", "option": o["option"], "file": o.get("files"), **p})
    for e in enabled or []:
        for po in e.get("packageOptions", []):
            for p in po.get("packages", []):
                items.append(
                    {"kind": "enabled", "enable": e["loc"], "option": po["option"], "file": po.get("files"), **p}
                )
    for group in ("byName", "byExpr"):
        for attr, p in (variants.get(group) or {}).items():
            if p.get("outPath"):
                items.append({"kind": "variant", "attr": attr, **p})
    return items


def item_roots(item):
    paths = item.get("installPaths") or [item.get("outPath")]
    return [p for p in paths if p]


def path_info(roots):
    """Run nix path-info -r against each cache, as a check of the BFS"""
    errors = []
    for cache in CACHES[:2]:
        try:
            r = subprocess.run(
                ["nix", "path-info", "-r", "--store", cache, *roots],
                capture_output=True,
                text=True,
                timeout=600,
            )
        except subprocess.TimeoutExpired:
            errors.append(f"{cache}: timeout")
            continue
        if r.returncode == 0:
            return {"store": cache, "count": len(r.stdout.split())}
        errors.append(f"{cache}: {r.stderr.strip()[-200:]}")
    return {"store": None, "errors": errors}


def why_depends(root, target):
    try:
        r = subprocess.run(
            ["nix", "why-depends", "--store", "https://cache.nixos.org", root, target],
            capture_output=True,
            text=True,
            timeout=240,
        )
        return (r.stdout + r.stderr)[-4000:]
    except subprocess.TimeoutExpired:
        return "timeout"


def load(path, default):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def main():
    out, drvs_path = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None
    main_eval = load(f"{out}/eval-main.json", {})
    variants = load(f"{out}/eval-variants.json", {})
    enabled = load(f"{out}/eval-enabled.json", [])
    drvs, out2drv = load_drvs(drvs_path)
    graph = Graph(drvs, out2drv)

    items = collect_items(main_eval, variants, enabled)
    toplevel = (main_eval.get("toplevel") or {}).get("outPath")
    all_roots = [r for it in items for r in item_roots(it)] + ([toplevel] if toplevel else [])
    t0 = time.time()
    graph.expand(all_roots)
    print(f"expanded {len(graph.refs)} paths in {time.time() - t0:.0f}s", file=sys.stderr)

    analyses = {}
    for it in items:
        key = " ".join(sorted(item_roots(it)))
        if key not in analyses:
            analyses[key] = graph.analyze(item_roots(it))
        it["analysis"] = analyses[key]

    # Cross-check the closures with nix path-info, and explain markers
    # with nix why-depends, for the packages that system-path links
    checked = {}
    with concurrent.futures.ThreadPoolExecutor(8) as ex:
        futs = {}
        for it in items:
            if it["kind"] in ("systemPackages", "option", "variant", "enabled") or it["kind"].startswith("users"):
                key = " ".join(sorted(item_roots(it)))
                if key not in futs:
                    futs[key] = ex.submit(path_info, item_roots(it))
        for key, fut in futs.items():
            checked[key] = fut.result()
    for it in items:
        it["pathInfo"] = checked.get(" ".join(sorted(item_roots(it))))

    whys = {}
    for it in items:
        if it["kind"] != "systemPackages" and it["kind"] != "option":
            continue
        a = it["analysis"]
        for label in ("libX11", "gtk+3", "Qt", "mesa", "wayland", "SDL", "libxcb", "libglvnd"):
            if label in a["markers"] and it["outPath"] and graph.src.get(it["outPath"]) == CACHES[0]:
                target = a["markers"][label][0]["fullPath"]
                key = (it["outPath"], target)
                if key not in whys and len(whys) < 40:
                    whys[key] = why_depends(it["outPath"], target)
                it.setdefault("whyDepends", {})[label] = whys.get(key)
                break

    # Every package in the closure of the system that a configuration
    # derivation (one that no cache has and that has no src) refers to,
    # with the graphical libraries in its closure
    boundary = collections.defaultdict(set)
    top = {}
    if toplevel:
        parent = graph.closure([toplevel])
        for q in parent:
            if graph.src.get(q) == "drv-config":
                for r in graph.refs.get(q, []):
                    if graph.src.get(r) != "drv-config":
                        boundary[r].add(name_of(q))
        top = graph.analyze([toplevel])
        top["boundary"] = []
        for r in sorted(boundary, key=name_of):
            a = graph.analyze([r])
            if a["markers"]:
                top["boundary"].append(
                    {
                        "path": name_of(r),
                        "source": graph.src.get(r),
                        "referencedBy": sorted(boundary[r]),
                        "markers": {k: [e["path"] for e in v] for k, v in a["markers"].items()},
                        "carriers": {
                            k: sorted({c for e in v for c in e["referrers"]}) for k, v in a["markers"].items()
                        },
                        "render": sorted(a["render"]),
                    }
                )

    with open(f"{out}/results.json", "w") as f:
        json.dump({"items": items, "toplevel": top}, f, indent=1)

    with open(f"{out}/results.md", "w") as f:
        f.write("## graphic-audit: router\n\n")
        f.write("| Item | Where | Roots cached in | Graphical libraries (carriers) | Rendering |\n")
        f.write("| --- | --- | --- | --- | --- |\n")
        seen = set()
        for it in items:
            label = it.get("attr") or it.get("name")
            where = it.get("option") or it.get("file") or it["kind"]
            if isinstance(where, list):
                where = ", ".join(where)
            where = re.sub(r"/nix/store/[0-9a-z]{32}-", "", str(where))
            key = (it["kind"], label, where)
            if key in seen:
                continue
            seen.add(key)
            a = it["analysis"]
            marks = "; ".join(
                f"{k} ({', '.join(sorted({c for e in v for c in e['referrers']}))[:120]})"
                for k, v in a["markers"].items()
            )
            roots = ", ".join(sorted({str(v).replace("https://", "") for v in a["roots"].values()}))
            f.write(f"| {it['kind']}: {label} | {where} | {roots} | {marks} | {', '.join(a['render'])} |\n")
        f.write("\n### Packages with graphical libraries that configuration derivations refer to\n\n")
        for b in top.get("boundary", []):
            f.write(f"- {b['path']} ({b['source']}), from {', '.join(b['referencedBy'][:6])}: ")
            f.write("; ".join(f"{k} via {', '.join(v[:4])}" for k, v in b["carriers"].items()) + "\n")


if __name__ == "__main__":
    main()
