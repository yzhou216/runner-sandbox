#!/bin/sh
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Fails unless the command in the arguments, which runs greet, greets as it
# should
#
# Usage: tests/run.sh <command>...

set -eu

[ "$("$@")" = 'Hello, world!' ]
[ "$("$@" Nix)" = 'Hello, Nix!' ]
