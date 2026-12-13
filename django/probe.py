# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Probes what libc and the sandbox do with time zone names.  Vienna is UTC+2
# on 1242446400 (2009-05-16 12:00 UTC), so a working tzset gives 7200.
import os
import sys
import time

zi = sys.argv[1]
ts = 1242446400


def off(tz, **env):
    for k, v in env.items():
        os.environ[k] = v
    if tz is None:
        os.environ.pop("TZ", None)
    else:
        os.environ["TZ"] = tz
    time.tzset()
    r = time.localtime(ts).tm_gmtoff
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


for p in [
    "/usr/share/zoneinfo",
    "/usr/share/zoneinfo/Europe/Vienna",
    "/var/db/timezone",
    "/var/db/timezone/zoneinfo",
    "/var/db/timezone/zoneinfo/Europe/Vienna",
    "/etc/localtime",
    zi + "/Europe/Vienna",
]:
    print("access", p, "->", os.path.realpath(p), access(p))

print("TZ=UTC", off("UTC"))
print("TZ=Europe/Vienna", off("Europe/Vienna"))
print("TZ=Europe/Vienna TZDIR", off("Europe/Vienna", TZDIR=zi))
print("TZ=:Europe/Vienna TZDIR", off(":Europe/Vienna", TZDIR=zi))
print("TZ=abs path", off(zi + "/Europe/Vienna"))
print("TZ=:abs path", off(":" + zi + "/Europe/Vienna"))
print("TZ=posix string", off("CET-1CEST,M3.5.0,M10.5.0/3"))
print("TZ unset", off(None))
