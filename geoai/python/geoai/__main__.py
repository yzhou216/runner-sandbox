# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Commands to learn geoai from a shell, printed without a pager.

``python -m geoai`` prints an overview of the package, ``guide`` prints a
guide, ``check`` describes raster files before a run, and ``skill`` prints
the instructions for AI agents or installs the skill that leads agents to
them.
"""

import argparse
import inspect
import os
import sys

import geoai

from . import _check, _skill


def overview():
    """The package docstring, a line per public name, and the guides."""
    lines = [inspect.getdoc(geoai), ""]
    lines += ["Public names, explained by help(geoai.NAME):", ""]
    for name in geoai.__all__:
        doc = inspect.getdoc(getattr(geoai, name)) or ""
        summary = " ".join(doc.split("\n\n")[0].split())
        lines.append(f"  {name}: {summary}")
    lines += [
        "",
        "Commands, run as python -m geoai COMMAND:",
        "",
        "  guide [NAME]: print a guide, or list the guides",
        "  check FILE...: describe raster files before a run, flagging problems",
        "  skill: print the instructions for AI agents",
        "  skill install: let AI agents find those instructions",
        "  skill uninstall: undo skill install",
        "",
        geoai.guide(),
    ]
    return "\n".join(lines)


def skill(action):
    if action is None:
        print(f"geoai {_skill.version()}, installed in {_skill.python()}.")
        if _skill.outdated():
            print(
                "The installed skill is out of date: update it with"
                f" {_skill.python()} -m geoai skill install"
            )
        print()
        print(_skill.instructions(), end="")
    elif action == "install":
        for path in _skill.install():
            print(f"wrote {path}")
    else:
        for path in _skill.uninstall():
            print(f"removed {path}")


def check(paths):
    try:
        import numpy  # noqa: F401
    except ImportError:
        sys.exit(
            "geoai check needs numpy: install it with"
            f" {_skill.python()} -m pip install numpy"
        )
    # A small budget, so that describing large files keeps few tiles
    os.environ.setdefault("GEOAI_MAX_MEMORY", "2GB")
    _check.check(paths)


def main(arguments=None):
    parser = argparse.ArgumentParser(
        prog="python -m geoai", description=__doc__.split("\n\n")[0]
    )
    commands = parser.add_subparsers(dest="command")
    guide = commands.add_parser("guide", help="print a guide, or list them")
    guide.add_argument("name", nargs="?")
    check_files = commands.add_parser("check", help="describe raster files")
    check_files.add_argument("files", nargs="+")
    agents = commands.add_parser("skill", help="instructions for AI agents")
    agents.add_argument("action", nargs="?", choices=["install", "uninstall"])
    options = parser.parse_args(arguments)
    try:
        if options.command is None:
            print(overview())
        elif options.command == "guide":
            print(geoai.guide(options.name), end="")
        elif options.command == "check":
            check(options.files)
        else:
            skill(options.action)
    except (ValueError, OSError) as error:
        parser.exit(2, f"error: {error}\n")


if __name__ == "__main__":
    main()
