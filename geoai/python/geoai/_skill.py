# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Instructions for AI agents, and the skill that leads agents to them.

The instructions are installed with the package, so they always match its
version.  Agents find skills only in folders of their own, so ``install``
writes a small skill there that names this Python and tells the agent to
print the instructions with ``python -m geoai skill``.  The skill follows
the Agent Skills format (https://agentskills.io).
"""

import re
import shlex
import sys
from importlib import metadata, resources
from pathlib import Path

# Skill folders in the home directory: the shared one, which most agents
# read, and Claude Code's, which links to it
SHARED = Path(".agents", "skills", "geoai")
LINKS = (Path(".claude", "skills", "geoai"),)

# Mark of a skill file written by `install`, which may replace or remove it
MARK = "Written by `python -m geoai skill install`"

# Licensing comment that opens the instructions
_HEADER = re.compile(r"\A<!--.*?-->\s*", re.DOTALL)

# Description on one line, since some agents read only the simplest YAML
# At most 200 characters, the limit of claude.ai, and without ": ", which
# would end the YAML value in the skill file's front matter
_DESCRIPTION = (
    "Read, sample, summarize, and compute with GeoTIFF rasters in geoai,"
    " such as values at places, statistics per province, maps, and hazard"
    " classes.  Use for any question about .tif files or hazard maps."
)

_SKILL = """\
---
name: geoai
description: {description}
---

<!-- {mark} of geoai {version}; run it again to update this file. -->

# geoai

geoai computes natural-hazard rasters from GeoTIFF files in Python.  Its
instructions are installed with it, so they match its version.  Before you
use geoai, run this command and follow what it prints:

```sh
{python} -m geoai skill
```

If the command fails because that Python or geoai no longer exists, the
environment that geoai was installed in has been removed.  Tell the user,
and ask before installing geoai again, on macOS or Linux with:

```sh
curl -sSf https://codeberg.org/yiyu/geoai/raw/branch/master/install.sh | sh
```
"""


def python():
    """This Python, quoted for a shell."""
    return shlex.quote(sys.executable)


def version():
    try:
        return metadata.version("geoai")
    except metadata.PackageNotFoundError:
        return "unknown"


def instructions():
    """Instructions for agents, with the commands naming this Python."""
    text = (resources.files("geoai") / "skill.md").read_text(encoding="utf-8")
    return _HEADER.sub("", text).replace("PYTHON", python())


def skill():
    """Text of the skill file that ``install`` writes."""
    return _SKILL.format(
        description=_DESCRIPTION, mark=MARK, version=version(), python=python()
    )


def install(home=None):
    """Write the skill into the agents' folders under ``home``, and return
    the paths written.

    A folder is replaced only if it holds a skill that ``install`` wrote, so
    a skill of the user's own is never overwritten.
    """
    shared, links = _folders(home)
    foreign = [
        folder for folder in (shared, *links) if _exists(folder) and not _ours(folder)
    ]
    if foreign:
        raise FileExistsError(
            "not replacing skills that geoai did not write: "
            + ", ".join(map(str, foreign))
        )
    written = [_write(shared)]
    for link in links:
        _remove(link)
        link.parent.mkdir(parents=True, exist_ok=True)
        try:
            link.symlink_to(shared, target_is_directory=True)
            written.append(link)
        except OSError:
            # Windows allows links only to some users: copy the file instead
            written.append(_write(link))
    return written


def uninstall(home=None):
    """Remove the skill that ``install`` wrote, and return the paths
    removed."""
    shared, links = _folders(home)
    removed = []
    for folder in (*links, shared):
        if _exists(folder) and _ours(folder):
            _remove(folder)
            removed.append(folder)
    return removed


def outdated(home=None):
    """Whether an installed skill differs from the one ``install`` would
    write, as after an upgrade of geoai."""
    path = _folders(home)[0] / "SKILL.md"
    return (
        path.is_file()
        and _ours(path.parent)
        and path.read_text(encoding="utf-8") != skill()
    )


def _folders(home):
    home = Path.home() if home is None else Path(home)
    return home / SHARED, tuple(home / link for link in LINKS)


def _exists(folder):
    return folder.exists() or folder.is_symlink()


def _ours(folder):
    """Whether ``folder`` is a skill that ``install`` wrote, or a link to
    one."""
    path = folder / "SKILL.md"
    try:
        return MARK in path.read_text(encoding="utf-8")
    except OSError:
        return False


def _write(folder):
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / "SKILL.md"
    path.write_text(skill(), encoding="utf-8")
    return path


def _remove(folder):
    """Remove a link, or the skill file in ``folder`` and then the folder if
    nothing else is in it."""
    if folder.is_symlink():
        folder.unlink()
    elif folder.exists():
        (folder / "SKILL.md").unlink(missing_ok=True)
        try:
            folder.rmdir()
        except OSError:
            pass
