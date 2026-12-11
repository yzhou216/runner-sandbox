# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Replaces the check phase of an autotools package with make -k check.  When
# the checks fail, it prints the result line of every autotest suite, what
# Guile reports when it loads the uninstalled mailutils bindings (with and
# without DYLD_LIBRARY_PATH), the whole testsuite.log of every failed suite,
# and the libmu_scm suite run again with DYLD_LIBRARY_PATH set to the
# uninstalled libraries, and then fails the build.  Mode "fix" also adds a
# preCheck that exports DYLD_LIBRARY_PATH to the uninstalled libraries; mode
# "fix2" instead adds libmu_dotmail and libmu_mailer to the libraries that
# mailutils.scm loads first, and loads the installed module after install.
{ mode }:
drv:
drv.overrideAttrs (
  o:
  {
    checkPhase = ''
      runHook preCheck
      echo "MX1 mode ${mode}, DYLD_LIBRARY_PATH=''${DYLD_LIBRARY_PATH:-}"
      echo "MX1 guile: $(command -v guile || true)"
      if make -k -j"$NIX_BUILD_CORES" SHELL="$SHELL" VERBOSE=y check; then
        echo "MX1 make check passed"
        find . -name testsuite.log -not -path '*/testsuite.dir/*' | sort | while read -r f; do
          echo "MX1 result $f: $(grep -a -E '^(ERROR: |All [0-9]+ tests|[0-9]+ tests? |[0-9]+ failed)' "$f" | tr '\n' ' ')"
        done
      else
        echo "MX1 make check failed"
        failed=()
        while read -r f; do
          echo "MX1 result $f: $(grep -a -E '^(ERROR: |All [0-9]+ tests|[0-9]+ tests? |[0-9]+ failed)' "$f" | tr '\n' ' ')"
          if grep -a -q 'failed unexpectedly' "$f"; then failed+=("$f"); fi
        done < <(find . -name testsuite.log -not -path '*/testsuite.dir/*' | sort)
        root=$PWD
        dyld=$(find "$root" -type d -name .libs | tr '\n' ':')
        if [ -e libmu_scm/libmu_scm.la ]; then
          probe='(use-modules ((mailutils mailutils))) (display "MX1 loaded") (newline)'
          echo "MX1 guile load"
          (cd libmu_scm/tests && MAILUTILS_SCM_LIBRARY_ROOT=$root TZ=0 guile -q --no-auto-compile -L .. -c "$probe") 2>&1 | tail -n 5 || true
          echo "MX1 guile load with DYLD_LIBRARY_PATH"
          (cd libmu_scm/tests && DYLD_LIBRARY_PATH=$dyld MAILUTILS_SCM_LIBRARY_ROOT=$root TZ=0 guile -q --no-auto-compile -L .. -c "$probe") 2>&1 | tail -n 5 || true
        fi
        for f in "''${failed[@]}"; do
          echo "MX1 testsuite.log $f"
          cat "$f" || true
        done
        if [ -e libmu_scm/libmu_scm.la ]; then
          echo "MX1 libmu_scm suite with DYLD_LIBRARY_PATH"
          DYLD_LIBRARY_PATH=$dyld make -C libmu_scm/tests check 2>&1 | tail -n 15 || true
        fi
        exit 1
      fi
      runHook postCheck
    '';
  }
  // (
    if mode == "fix" then
      {
        preCheck = (o.preCheck or "") + ''
          export DYLD_LIBRARY_PATH="$(find "$PWD" -type d -name .libs | paste -sd : -)"
        '';
      }
    else if mode == "fix2" then
      {
        postPatch = (o.postPatch or "") + ''
          substituteInPlace libmu_scm/mailutils/mailutils.scm.in \
            --replace-fail '(cons "libproto/mbox"    "libmu_mbox")' \
              '(cons "libproto/mbox"    "libmu_mbox") (cons "libproto/dotmail" "libmu_dotmail") (cons "libproto/mailer"  "libmu_mailer")'
        '';
        postInstall = (o.postInstall or "") + ''
          scm=$(find "$out" -path '*/mailutils/mailutils.scm' | head -n 1)
          echo "MX1 installed $scm"
          grep -a -n 'cons "lib' "$scm" || true
          GUILE_LOAD_PATH="$(dirname "$(dirname "$scm")")''${GUILE_LOAD_PATH:+:$GUILE_LOAD_PATH}" \
            guile -q --no-auto-compile -c '(use-modules ((mailutils mailutils))) (display "MX1 installed loaded") (newline)' 2>&1 | tail -n 5 || true
        '';
      }
    else
      { }
  )
)
