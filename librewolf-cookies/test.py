# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Check whether LibreWolf keeps the site data of t3code across a restart.

A local server on port 3773 plays t3code: its /login page sets a cookie and
a localStorage item.  LibreWolf signs in at http://localhost:3773 and at
http://127.0.0.1:3773, leaves for about:blank so that session restore
reloads neither page, quits normally, which runs its clearing on shutdown,
and starts again on the same profile.  The script prints what each origin
still has and exits 1 when the result differs from what the variant expects:
"before" expects both origins cleared, every other variant expects
localhost kept and 127.0.0.1 cleared.

Usage: test.py <variant> <librewolf> <geckodriver> <profile> <out-dir>
"""

import glob
import http.server
import json
import os
import shutil
import socket
import sqlite3
import sys
import tempfile
import threading

from selenium import webdriver
from selenium.webdriver.firefox.options import Options
from selenium.webdriver.firefox.service import Service

variant, librewolf, geckodriver, profile, out = sys.argv[1:]

PAGE = b"""<!doctype html><meta charset="utf-8"><title>t3</title><script>
if (location.pathname == "/login") localStorage.setItem("t3", "kept");
document.title = JSON.stringify({
  cookie: document.cookie,
  storage: localStorage.getItem("t3"),
});
</script>"""


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        print(f"server: {self.headers['Host']}{self.path} "
              f"Cookie: {self.headers.get('Cookie')}", flush=True)
        self.send_response(200)
        if self.path == "/login":
            self.send_header(
                "Set-Cookie",
                "t3session=abc; Max-Age=31536000; Path=/; SameSite=Lax")
        self.send_header("Content-Type", "text/html")
        self.end_headers()
        self.wfile.write(PAGE)

    def log_message(self, *args):
        pass


class Server(http.server.ThreadingHTTPServer):
    # Dual stack, so both ::1 and 127.0.0.1 reach it
    address_family = socket.AF_INET6


server = Server(("::", 3773), Handler)
threading.Thread(target=server.serve_forever, daemon=True).start()

CHROME_STATE = """
const origins = ["http://localhost:3773", "http://localhost",
                 "http://127.0.0.1:3773"];
const test = origin => Services.perms.testPermissionFromPrincipal(
  Services.scriptSecurityManager.createContentPrincipalFromOrigin(origin),
  "cookie");
return {
  defaultsUrl: Services.prefs.getStringPref(
    "permissions.manager.defaultsUrl", "<unset>"),
  verticalTabs: Services.prefs.getBoolPref("sidebar.verticalTabs", false),
  sanitizeOnShutdown: Services.prefs.getBoolPref(
    "privacy.sanitize.sanitizeOnShutdown", false),
  cookiesAndStorage: Services.prefs.getBoolPref(
    "privacy.clearOnShutdown_v2.cookiesAndStorage", false),
  cookiePermission: Object.fromEntries(origins.map(o => [o, test(o)])),
  cookiePermissions: Services.perms.all
    .filter(p => p.type == "cookie")
    .map(p => [p.principal.origin, p.capability]),
  // What the sanitizer lists, which may leave out default permissions
  cookiePermissionsByType: Services.perms.getAllByTypes(["cookie"])
    .map(p => [p.principal.origin, p.capability, p.expireType]),
  // Where LibreWolf looks for the overrides file, and why
  globalConfigUrl: Services.prefs.getStringPref(
    "autoadmin.global_config_url", "<unset>"),
  supportsXdg: Services.prefs.getBoolPref("widget.support-xdg-config", null),
  profD: Services.dirsvc.get("ProfD", Ci.nsIFile).path,
  home: Services.env.get("HOME"),
  console: Services.console.getMessageArray()
    .map(m => m.message || String(m))
    .filter(m => /autoconfig|autoadmin|overrides|[.]cfg|prefcalls|permission/i
      .test(m)),
};
"""


def launch(name):
    options = Options()
    options.binary_location = librewolf
    for arg in ("-headless", "-profile", profile):
        options.add_argument(arg)
    # Chrome context, for reading prefs and permissions
    service = Service(executable_path=geckodriver,
                      service_args=["--allow-system-access"],
                      log_output=os.path.join(out, f"geckodriver-{name}.log"))
    return webdriver.Firefox(options=options, service=service)


def visit(driver, url):
    driver.get(url)
    return json.loads(driver.title)


def cookie_rows():
    # Copy the database with its write-ahead log, which a read-only open
    # might not replay
    files = glob.glob(os.path.join(profile, "cookies.sqlite*"))
    if not files:
        return []
    with tempfile.TemporaryDirectory() as tmp:
        for f in files:
            shutil.copy(f, tmp)
        with sqlite3.connect(os.path.join(tmp, "cookies.sqlite")) as db:
            return db.execute(
                "SELECT host, name, value FROM moz_cookies").fetchall()


result = {"variant": variant}

driver = launch("first")
result["first"] = {
    "localhost": visit(driver, "http://localhost:3773/login"),
    "127.0.0.1": visit(driver, "http://127.0.0.1:3773/login"),
}
with driver.context(driver.CONTEXT_CHROME):
    result["first"]["chrome"] = driver.execute_script(CHROME_STATE)
driver.get("about:blank")
driver.quit()
result["cookiesAfterQuit"] = cookie_rows()

driver = launch("second")
result["second"] = {
    "localhost": visit(driver, "http://localhost:3773/"),
    "127.0.0.1": visit(driver, "http://127.0.0.1:3773/"),
}
with driver.context(driver.CONTEXT_CHROME):
    result["second"]["chrome"] = driver.execute_script(CHROME_STATE)
driver.quit()
server.shutdown()

print(json.dumps(result, indent=2))
with open(os.path.join(out, "result.json"), "w") as f:
    json.dump(result, f, indent=2)

kept = {
    origin: {
        "cookie": "t3session=abc" in state["cookie"],
        "storage": state["storage"] == "kept",
    }
    for origin, state in result["second"].items()
    if origin != "chrome"
}
signed_in = result["first"]["localhost"]["cookie"] == "t3session=abc"
expect_kept = variant != "before"
ok = (signed_in
      and kept["localhost"]["cookie"] == expect_kept
      and not kept["127.0.0.1"]["cookie"])
print(f"signed in: {signed_in}; kept after restart: {json.dumps(kept)}; "
      f"expected localhost cookie kept: {expect_kept}; "
      f"{'PASS' if ok else 'FAIL'}")
sys.exit(0 if ok else 1)
