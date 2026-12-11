# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Print the sizes of each build's client_bg.wasm as JSON lines.

    sizes.py SITES

For every directory in SITES: the raw size, the size compressed with gzip -9
and with brotli -q 11, and the bytes in each WebAssembly section.
"""

import gzip
import json
import pathlib
import subprocess
import sys

NAMES = {
    1: "type", 2: "import", 3: "function", 4: "table", 5: "memory",
    6: "global", 7: "export", 8: "start", 9: "element", 10: "code",
    11: "data", 12: "datacount", 13: "tag",
}


def leb(data, pos):
    value = shift = 0
    while True:
        byte = data[pos]
        pos += 1
        value |= (byte & 0x7F) << shift
        shift += 7
        if byte < 0x80:
            return value, pos


def sections(data):
    assert data[:4] == b"\0asm", "not a WebAssembly module"
    pos, found = 8, {}
    while pos < len(data):
        kind = data[pos]
        size, start = leb(data, pos + 1)
        name = NAMES.get(kind, str(kind))
        if kind == 0:
            length, at = leb(data, start)
            name = "custom:" + data[at:at + length].decode(errors="replace")
        found[name] = found.get(name, 0) + size
        pos = start + size
    return found


for site in sorted(pathlib.Path(sys.argv[1]).iterdir()):
    data = (site / "client_bg.wasm").read_bytes()
    brotli = subprocess.run(
        ["brotli", "-q", "11", "-c", str(site / "client_bg.wasm")],
        check=True, capture_output=True,
    ).stdout
    print(json.dumps({
        "variant": site.name,
        "raw": len(data),
        "gzip": len(gzip.compress(data, compresslevel=9)),
        "brotli": len(brotli),
        "js_raw": (site / "client.js").stat().st_size,
        "sections": sections(data),
    }), flush=True)
