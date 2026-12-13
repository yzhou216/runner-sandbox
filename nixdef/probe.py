# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Probes what the Darwin build sandbox lets a build see.  "all <zoneinfo>"
# checks paths, time zones, loopback over IPv4-mapped addresses and
# "dumpcap -D"; "net <mode>" runs one loopback check.  Vienna is UTC+2 on
# 1242446400 (2009-05-16 12:00 UTC), so a working tzset gives 7200.
import os
import shutil
import socket
import subprocess
import sys
import time

TS = 1242446400


def off(tz, **env):
    for k, v in env.items():
        os.environ[k] = v
    if tz is None:
        os.environ.pop("TZ", None)
    else:
        os.environ["TZ"] = tz
    time.tzset()
    r = time.localtime(TS).tm_gmtoff
    for k in env:
        os.environ.pop(k, None)
    return r


def access(p):
    try:
        if os.path.isdir(p):
            return "dir %d entries" % len(os.listdir(p))
        with open(p, "rb") as f:
            return "file %d bytes" % len(f.read())
    except OSError as e:
        return "ERR %s" % e


def net(mode):
    fam, srv, dst = {
        "v4": (socket.AF_INET, "127.0.0.1", "127.0.0.1"),
        "mapped": (socket.AF_INET, "127.0.0.1", "::ffff:127.0.0.1"),
        "v6": (socket.AF_INET6, "::1", "::1"),
    }[mode]
    try:
        s = socket.socket(fam, socket.SOCK_STREAM)
        s.bind((srv, 0))
        s.listen(1)
        port = s.getsockname()[1]
    except OSError as e:
        return "server ERR %s" % e
    cfam = socket.AF_INET6 if ":" in dst else socket.AF_INET
    try:
        c = socket.socket(cfam, socket.SOCK_STREAM)
        c.settimeout(5)
        c.connect((dst, port))
        c.close()
        return "OK"
    except OSError as e:
        return "client ERR %s" % e


if sys.argv[1] == "net":
    print("net", sys.argv[2], net(sys.argv[2]))
    sys.exit(0)

zi = sys.argv[2]
for p in [
    "/usr/share/zoneinfo",
    "/usr/share/zoneinfo/Europe/Vienna",
    "/var/db/timezone",
    "/private/var/db/timezone",
    "/var/db/timezone/zoneinfo/Europe/Vienna",
    "/private/var/db/timezone/zoneinfo/Europe/Vienna",
    "/etc/localtime",
    "/usr/share/icu",
    "/etc/protocols",
    "/etc/services",
    "/private/etc/protocols",
    "/private/etc/services",
    "/etc/ssl/openssl.cnf",
    "/private/etc/ssl/openssl.cnf",
    "/etc/ssl/cert.pem",
    zi + "/Europe/Vienna",
]:
    print("access", p, "->", os.path.realpath(p), access(p))
try:
    print("readlink /etc/localtime", os.readlink("/etc/localtime"))
except OSError as e:
    print("readlink /etc/localtime ERR", e)
try:
    icu = [f for f in os.listdir("/usr/share/icu") if f.endswith(".dat")]
    for f in icu:
        print("access icu", f, access("/usr/share/icu/" + f))
except OSError as e:
    print("list /usr/share/icu ERR", e)

for f, a in [("getprotobyname tcp", lambda: socket.getprotobyname("tcp")), ("getservbyname http", lambda: socket.getservbyname("http", "tcp"))]:
    try:
        print(f, a())
    except OSError as e:
        print(f, "ERR", e)

print("TZ=UTC", off("UTC"))
print("TZ=Europe/Vienna", off("Europe/Vienna"))
print("TZ=:Europe/Vienna", off(":Europe/Vienna"))
print("TZ=Europe/Vienna TZDIR", off("Europe/Vienna", TZDIR=zi))
print("TZ=abs path", off(zi + "/Europe/Vienna"))
print("TZ unset (host zone is Asia/Tokyo, 32400)", off(None))

for m in ["v4", "mapped", "v6"]:
    print("net", m, net(m))

d = shutil.which("dumpcap")
if d:
    r = subprocess.run([d, "-D"], capture_output=True, text=True)
    print("dumpcap -D rc", r.returncode, (r.stdout + r.stderr).strip()[:300])
