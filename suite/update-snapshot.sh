#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Replaces the direnv snapshot with a newer one and commits it:
#
#   suite/update-snapshot.sh SNAPSHOT_DIR [MESSAGE]
#
# Run it from the root of this repository, then `git push`.  direnv's own
# .gitignore ignores /test/config, although upstream tracks
# test/config/direnv/direnvrc, which the shell tests need, so that file is
# added by force.  Other ignored files stay out and are listed.
set -euo pipefail
snapshot=${1%/}
message=${2:-direnv: update snapshot}
[ -f "$snapshot/go.mod" ] || { echo "no go.mod in $snapshot" >&2; exit 2; }

rsync -a --delete --exclude /.git "$snapshot/" direnv/
chmod -R u+w direnv
git add -A direnv
git add -f direnv/test/config/direnv/direnvrc
ignored=$(git ls-files -o -i --exclude-standard direnv)
if [ -n "$ignored" ]; then
  printf 'left out, ignored by .gitignore:\n%s\n' "$ignored" >&2
fi
git commit -q -m "$message"
git log -1 --stat --format='%h %s' | tail -n 3
