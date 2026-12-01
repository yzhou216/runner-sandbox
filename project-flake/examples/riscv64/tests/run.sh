#!/bin/sh
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Fails unless the command in the arguments, which runs rvsum, possibly
# under an emulator such as qemu-riscv64, adds as it should
#
# Usage: tests/run.sh <command>...

set -eu

[ "$("$@")" = 0 ]
[ "$("$@" 1 2 3)" = 6 ]
[ "$("$@" 40 -5)" = 35 ]
