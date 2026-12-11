# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Replaces the check phase of an autotools package with make -k check.  When
# the checks fail, it prints the result line of every autotest suite, what
# Guile reports when it loads the uninstalled mailutils bindings (with and
# without DYLD_LIBRARY_PATH), the whole testsuite.log of libmu_scm, and the
# libmu_scm suite run again with DYLD_LIBRARY_PATH set to the uninstalled
# libraries, and then fails the build.
drv:
drv.overrideAttrs {
  checkPhase = ''
    runHook preCheck
    echo "MX1 guile: $(command -v guile) $(guile --version | head -n 1)"
    if make -k -j"$NIX_BUILD_CORES" SHELL="$SHELL" VERBOSE=y check; then
      echo "MX1 make check passed"
      sed -n '/^## Test results/,$p' libmu_scm/tests/testsuite.log | head -n 20 || true
    else
      echo "MX1 make check failed"
      find . -name testsuite.log -not -path '*/testsuite.dir/*' | sort | while read -r f; do
        echo "MX1 result $f: $(grep -a -E '^(ERROR: |All [0-9]+ tests|[0-9]+ tests? |[0-9]+ failed)' "$f" | tr '\n' ' ')"
      done
      echo "MX1 libs"
      ls -l libmailutils/.libs libmu_scm/.libs | grep -a -E '\.(dylib|so|la)' || true
      grep -a -H '^dlname=' libmailutils/libmailutils.la libmu_scm/libmu_scm.la || true
      if command -v otool > /dev/null; then otool -L libmu_scm/.libs/libmu_scm.dylib || true; fi
      root=$PWD
      probe='(use-modules ((mailutils mailutils))) (display "MX1 loaded") (newline)'
      echo "MX1 guile load"
      (cd libmu_scm/tests && MAILUTILS_SCM_LIBRARY_ROOT=$root TZ=0 guile -q --no-auto-compile -L .. -c "$probe") 2>&1 | head -n 60 || true
      dyld=$(find "$root" -type d -name .libs | tr '\n' ':')
      echo "MX1 guile load with DYLD_LIBRARY_PATH"
      (cd libmu_scm/tests && DYLD_LIBRARY_PATH=$dyld MAILUTILS_SCM_LIBRARY_ROOT=$root TZ=0 guile -q --no-auto-compile -L .. -c "$probe") 2>&1 | head -n 60 || true
      echo "MX1 testsuite.log of libmu_scm"
      cat libmu_scm/tests/testsuite.log || true
      echo "MX1 libmu_scm suite with DYLD_LIBRARY_PATH"
      DYLD_LIBRARY_PATH=$dyld make -C libmu_scm/tests check 2>&1 | tail -n 15 || true
      exit 1
    fi
    runHook postCheck
  '';
}
