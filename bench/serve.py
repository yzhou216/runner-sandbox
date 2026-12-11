# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Serve the client builds and collect the lines the pages post.

    serve.py ROOT LOGDIR PORT

Serves ROOT like `python3 -m http.server`, one build per directory.  A POST
to /log?run=ID appends each line of its body to LOGDIR/ID.log, prefixed with
the Unix time at which it arrived.
"""

import functools
import http.server
import pathlib
import re
import sys
import time
import urllib.parse

root, logdir, port = sys.argv[1], pathlib.Path(sys.argv[2]), int(sys.argv[3])
logdir.mkdir(parents=True, exist_ok=True)


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".js": "text/javascript",
    }

    def do_POST(self):
        arrived = time.time()
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        query = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
        run = re.sub(r"[^A-Za-z0-9_.-]", "_", query.get("run", ["none"])[0])
        with open(logdir / f"{run}.log", "a") as log:
            log.writelines(
                f"{arrived:.3f} {line}\n"
                for line in body.decode(errors="replace").splitlines()
            )
        self.send_response(204)
        self.end_headers()

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, format, *args):
        if self.command != "POST":
            super().log_message(format, *args)


http.server.ThreadingHTTPServer(
    ("127.0.0.1", port), functools.partial(Handler, directory=root)
).serve_forever()
