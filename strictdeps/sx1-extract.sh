#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: extract.sh <dir with the downloaded run artifacts> [label]
# The directory is the one given to: gh run download <run> -R yzhou216/runner-sandbox -D <dir>
# (it holds results-<batch>/results.tar).  Unpacks each tar once into <dir>/<batch>/results
# and prints, per batch, label and system, the status and the evidence lines before and after.
set -uo pipefail
dir=${1:?directory of downloaded artifacts}
only=${2:-}
for t in "$dir"/results-*/results.tar; do
  [ -e "$t" ] || continue
  b=$(basename "$(dirname "$t")"); b=${b#results-}
  [ -d "$dir/$b/results" ] || { mkdir -p "$dir/$b" && tar -xf "$t" -C "$dir/$b"; }
done
show() { # <logfile> <extended regex> [max lines]
  if [ -s "$1" ]; then sed -E 's/\x1b\[[0-9;]*m//g' "$1" | grep -a -E -- "$2" | cut -c1-220 | head -n "${3:-8}" | sed 's/^/      /'; else echo "      (no file)"; fi
}
for r in "$dir"/*/results; do
  [ -d "$r" ] || continue
  b=$(basename "$(dirname "$r")")
  python3 -I -c 'import json, sys
for k, v in json.load(open(sys.argv[1])).items():
    print("\t".join([k, v["mode"], v["tree"]]))' "$r/info.json" | while IFS=$'\t' read -r label mode tree; do
    [ -z "$only" ] || [ "$only" = "$label" ] || continue
    echo "== $b $label (tree $tree)"
    for side in before after; do
      st=$(awk -F'\t' -v l="$label" -v s="$side" '$1 == l && $2 == s { print $3 }' "$r/status.tsv")
      echo "   $side: ${st:-no-status}"
      log=$r/logs/$label.$side.log
      case $label in
        django-cachalot | shiny)
          show "$log" '^pytest flags:' 1
          show "$log" '^=+ .*(passed|failed|error|no tests ran).* =+$' 2
          echo "      Unknown config option warnings: $(grep -a -c 'Unknown config option' "$log" 2> /dev/null)" ;;
        free5gc-* | kitops | meles)
          show "$log" 'SX1-ARGV go test|^ok |no test files|no Go files|flag provided but not defined|^FAIL|^--- FAIL' 10 ;;
        ms-python)
          show "$r/evidence/$label.$side.file" 'sys\.path|site\.addsitedir|jedi' 12 ;;
        torch-bin)
          show "$r/evidence/$label.$side.drv.json" 'for extra in' 2
          [ -s "$r/evidence/$label.$side.drv.json" ] && grep -a -o 'for extra in[^\\]*' "$r/evidence/$label.$side.drv.json" | head -n 2 | sed 's/^/      /' ;;
        ghui | css-vls | godot-mcp | sourcey | thunderhub)
          show "$log" 'SX1-ARGV npm (ci|install|rebuild|run|pack|prune)|^added [0-9]+ packages|looking for funding' 10 ;;
        lidarr-frontend | grist-core)
          show "$log" 'SX1-ARGV yarn (install|--offline)|yarn (install|run) v' 8 ;;
        aerc | sydbox | gearboy | socket-vmnet)
          show "$log" 'SX1-ARGV make.*(install|bundle)' 6 ;;
        cosmic-files)
          show "$log" 'cargoBuildHook flags|cargoCheckHook flags|error: unexpected argument|^error' 8 ;;
        luacheck)
          show "$r/evidence/$label.$side.file" 'SX1_MARK' 4
          show "$log" 'wrapProgram|error|makeWrapper' 4 ;;
        *) show "$log" 'SX1-ARGV' 8 ;;
      esac
    done
  done
done
