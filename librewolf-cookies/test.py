# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Check how LibreWolf treats t3code at http://localhost:3773.

A local server on port 3773 plays t3code: its /login page sets a cookie and
a localStorage item, and every page reports what fingerprinting resistance
shows it: the window's inner size, which letterboxing rounds; the colour
scheme, which resistance forces to light; and the time zone, which it
forces to UTC.  The system asks for a dark scheme and the job runs in
America/Los_Angeles, so an exempt page sees both.

LibreWolf signs in at http://localhost:3773, at http://localhost:3774 (a
second local service) and at http://127.0.0.1:3773 (the control), leaves
for about:blank so that session restore reloads no page, quits normally,
which runs its clearing on shutdown, and starts again on the same profile.
The script exits 1 when a result differs from what the variant expects:

- before: master's overrides; all origins resisted and cleared.
- after: the candidate overrides; localhost exempt from resistance
  (letterboxing aside) and kept on both ports.
- exception: master's overrides plus a shutdown exception for localhost
  added as Manage Exceptions in Settings adds one; localhost kept.
- policy: master's overrides plus the Cookies.Allow policy; localhost kept.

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
import time

from selenium import webdriver
from selenium.webdriver.firefox.options import Options
from selenium.webdriver.firefox.service import Service

variant, librewolf, geckodriver, profile, out = sys.argv[1:]

PAGE = b"""<!doctype html><meta charset="utf-8"><title>t3</title><script>
if (location.pathname == "/login") localStorage.setItem("t3", "kept");
document.title = JSON.stringify({
  cookie: document.cookie,
  storage: localStorage.getItem("t3"),
  inner: [innerWidth, innerHeight],
  outer: [outerWidth, outerHeight],
  dark: matchMedia("(prefers-color-scheme: dark)").matches,
  timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone,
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


servers = [Server(("::", port), Handler) for port in (3773, 3774)]
for server in servers:
    threading.Thread(target=server.serve_forever, daemon=True).start()

CHROME_STATE = """
const origins = ["http://localhost:3773", "http://127.0.0.1:3773"];
const test = origin => Services.perms.testPermissionFromPrincipal(
  Services.scriptSecurityManager.createContentPrincipalFromOrigin(origin),
  "persist-data-on-shutdown");
const listed = type => Services.perms.getAllByTypes([type])
  .map(p => [p.principal.origin, p.capability, p.expireType]);
return {
  defaultsUrl: Services.prefs.getStringPref(
    "permissions.manager.defaultsUrl", "<unset>"),
  exemptedDomains: Services.prefs.getStringPref(
    "privacy.resistFingerprinting.exemptedDomains", "<unset>"),
  resistFingerprinting: Services.prefs.getBoolPref(
    "privacy.resistFingerprinting", false),
  letterboxing: Services.prefs.getBoolPref(
    "privacy.resistFingerprinting.letterboxing", false),
  verticalTabs: Services.prefs.getBoolPref("sidebar.verticalTabs", false),
  persistPermission: Object.fromEntries(origins.map(o => [o, test(o)])),
  // Sanitizer.sys.mjs keeps data on shutdown only for this type
  persistPermissions: listed("persist-data-on-shutdown"),
  cookiePermissions: listed("cookie"),
};
"""

# What Settings > Cookies and Site Data > Manage Exceptions > Allow does in
# LibreWolf 161, going by Sanitizer.sys.mjs
ADD_EXCEPTION = """
Services.perms.addFromPrincipal(
  Services.scriptSecurityManager.createContentPrincipalFromOrigin(
    "http://localhost:3773"),
  "persist-data-on-shutdown", Services.perms.ALLOW_ACTION);
"""


def launch(name):
    options = Options()
    options.binary_location = librewolf
    for arg in ("-headless", "-profile", profile):
        options.add_argument(arg)
    # System colour scheme the page should see when exempt
    options.set_preference("ui.systemUsesDarkTheme", 1)
    # Chrome context, for reading prefs and permissions
    service = Service(executable_path=geckodriver,
                      service_args=["--allow-system-access"],
                      log_output=os.path.join(out, f"geckodriver-{name}.log"))
    driver = webdriver.Firefox(options=options, service=service)
    # A size that letterboxing has to round
    driver.set_window_rect(width=1290, height=917)
    return driver


def chrome(driver, script):
    with driver.context(driver.CONTEXT_CHROME):
        return driver.execute_script(script)


# Letterboxing shrinks the browser element inside its stack
BROWSER_SIZE = """
const browser = gBrowser.selectedBrowser;
const stack = browser.parentNode;
return {browser: [browser.clientWidth, browser.clientHeight],
        stack: [stack.clientWidth, stack.clientHeight]};
"""


def visit(driver, url):
    driver.get(url)
    state = json.loads(driver.title)
    # Give letterboxing time to resize the tab
    time.sleep(2)
    state["inner"] = driver.execute_script("return [innerWidth, innerHeight]")
    state["chromeSize"] = chrome(driver, BROWSER_SIZE)
    return state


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
if variant == "exception":
    chrome(driver, ADD_EXCEPTION)
ORIGINS = {
    "localhost": "http://localhost:3773",
    "localhost:3774": "http://localhost:3774",
    "127.0.0.1": "http://127.0.0.1:3773",
}
result["first"] = {
    name: visit(driver, origin + "/login") for name, origin in ORIGINS.items()
}
result["first"]["chrome"] = chrome(driver, CHROME_STATE)
driver.get("about:blank")
driver.quit()
result["cookiesAfterQuit"] = cookie_rows()

driver = launch("second")
result["second"] = {
    name: visit(driver, origin + "/") for name, origin in ORIGINS.items()
}
result["second"]["chrome"] = chrome(driver, CHROME_STATE)
driver.quit()
for server in servers:
    server.shutdown()

print(json.dumps(result, indent=2))
with open(os.path.join(out, "result.json"), "w") as f:
    json.dump(result, f, indent=2)


def resisted(state):
    size = state["chromeSize"]
    return {
        "letterboxed": any(b < s - 2 for b, s in zip(size["browser"],
                                                    size["stack"])),
        "light": not state["dark"],
        "utc": state["timeZone"] in ("UTC", "Etc/UTC", "Atlantic/Reykjavik"),
    }


first, second = result["first"], result["second"]
seen = {
    origin: {
        "resisted": resisted(first[origin]),
        "kept": {
            "cookie": "t3session=abc" in second[origin]["cookie"],
            "storage": second[origin]["storage"] == "kept",
        },
    }
    for origin in ORIGINS
}
expect_exempt = variant == "after"
expect_kept = variant in ("after", "exception", "policy")
localhost = seen["localhost"]
checks = {
    "signed in": first["localhost"]["cookie"] == "t3session=abc",
    "127.0.0.1 resisted": all(seen["127.0.0.1"]["resisted"].values()),
    "127.0.0.1 cleared": not any(seen["127.0.0.1"]["kept"].values()),
    # Letterboxing is only reported: RFPHelper.sys.mjs exempts no site
    "localhost exempt as expected": (
        not (localhost["resisted"]["light"] or localhost["resisted"]["utc"])
        if expect_exempt
        else localhost["resisted"]["light"] and localhost["resisted"]["utc"]),
    "localhost kept as expected": (
        all(localhost["kept"].values()) if expect_kept
        else not any(localhost["kept"].values())),
}
if variant in ("before", "after"):
    checks["localhost:3774 kept as expected"] = (
        seen["localhost:3774"]["kept"]["storage"] == (variant == "after"))
print("seen:", json.dumps(seen))
for name, ok in checks.items():
    print(f"{'PASS' if ok else 'FAIL'}: {name}")
sys.exit(0 if all(checks.values()) else 1)
