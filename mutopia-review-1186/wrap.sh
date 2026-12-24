#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: wrap.sh DIR
#
# Writes DIR/lilypond, which prints a line with the paper size and the file
# of each run to standard error before running the lilypond on the PATH,
# so that the log of a piece tells the runs of each score and paper size
# apart.  Run it in the shell of nix develop and put DIR first on the PATH.
set -o errexit -o nounset -o pipefail
dir=$1
real=$(command -v lilypond)
mkdir -p -- "$dir"
cat >"$dir/lilypond" <<WRAP
#!/usr/bin/env bash
paper=default
for arg in "\$@"; do
  case \$arg in --define-default=paper-size=*) paper=\${arg#--define-default=paper-size=} ;; esac
done
[[ \$# -eq 0 || \${1:-} == --version ]] || printf '### run paper=%s file=%s\n' "\$paper" "\${@: -1}" >&2
exec $real "\$@"
WRAP
chmod +x -- "$dir/lilypond"
