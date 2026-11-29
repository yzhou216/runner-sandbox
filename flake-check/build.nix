# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Derivations of the candidate that no flake attribute names, for lines
# @<name> of flake-check/build; none by default.
{ flakePath }:
let
  flake = builtins.getFlake flakePath;
in
{
  inherit (flake) outPath;
}
