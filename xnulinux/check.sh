rc=0; err=$(insmod "$(ko fix fki)" $carve 2>&1) || rc=$?#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# In the VM (vm.nix): one case of the test, from xnucase= on the command line.
#   lpa2  QEMU's max CPU, whose LPA2 this kernel uses
#   pie   QEMU's max CPU with arm64.nolva: S1PIE alone
#   n2    Neoverse-N2, which has neither
# In lpa2 and pie the fixed fki.ko refuses to load with its message, and
# HEAD's loads and fails in xnu.ko as it did before.  In n2 the fixed modules
# boot PureDarwin to its shell and halt it.
set -uo pipefail
case=$(sed -n 's/.*xnucase=\([a-z0-9]*\).*/\1/p' /proc/cmdline)
out=/out
log() { echo "check: $*" | tee -a "$out/check.log"; }
fail() { log "FAIL: $*"; dmesg > "$out/dmesg.txt"; exit 1; }
ko() { find -L "/etc/xnulinux/$1" -name "$2.ko*" | head -1; }
carve="carve_base=0x140000000 carve_mb=3584"

dmesg -n 1
log "case $case, Linux $(uname -r), $(cat /proc/cmdline)"
dmesg | grep -a -E 'CPU features: detected|Virtual address|LPA2|S1PIE' | tee "$out/features.txt"

# The fixed fki.ko
dmesg -C
rc=0; insmod "$(ko fix fki)" $carve 2> "$out/insmod-fix-fki.txt" || rc=$?
dmesg | grep -a 'fki:' | tee "$out/fix-fki-dmesg.txt"
log "insmod of the fixed fki.ko: $rc, $err"
case $case in
  lpa2)
    [ "$rc" != 0 ] || fail "the fixed fki.ko loaded"
    grep -F '52-bit addresses (FEAT_LPA2)' "$out/fix-fki-dmesg.txt" >/dev/null || fail "no LPA2 message";;
  pie)
    [ "$rc" != 0 ] || fail "the fixed fki.ko loaded"
    grep -F '(FEAT_S1PIE) is on' "$out/fix-fki-dmesg.txt" >/dev/null || fail "no S1PIE message";;
  n2)
    [ "$rc" = 0 ] || fail "the fixed fki.ko did not load";;
  *) fail "no case";;
esac

uuid=$(cat /etc/xnulinux/root-uuid)
cp --sparse=always /etc/xnulinux/pd.img /var/tmp/pd.img && chmod 644 /var/tmp/pd.img
: > /var/tmp/console-in; : > /var/tmp/xnu-input; : > /var/tmp/xnu-fb.raw; truncate -s 1M /var/tmp/xnu-keystore.bin
echo e > /proc/irq/default_smp_affinity
for f in /proc/irq/*/smp_affinity; do echo e > "$f" 2>/dev/null || true; done
xnu() {	# xnu TREE: xnu.ko of TREE, run detached
  systemd-run --unit=xnulinux insmod "$(ko "$1" xnu)" mode=3 cpus=1 ram_mb=3072 image=xnu/kc-free.bin \
    disk=/var/tmp/pd.img root_uuid="$uuid" boot_uuid="$uuid" preboot_uuid="$uuid" console_in=/var/tmp/console-in \
    input_in=/var/tmp/xnu-input fb_dump=/var/tmp/xnu-fb.raw keystore=/var/tmp/xnu-keystore.bin \
    'bootargs="amfi_get_out_of_my_way=1 lp-sip0=2050 bt-transport-override=10 -v"'
}
console() { dmesg | sed -n 's/^.*fki: darwin console: //p'; }
wait_for() {	# wait_for SECONDS COMMAND...
  local deadline=$((SECONDS + $1)); shift
  until "$@" >/dev/null 2>&1; do [ $SECONDS -lt $deadline ] || return 1; sleep 5; done
}
on_console() { console | grep -F -- "$1"; }

if [ "$case" = n2 ]; then
  dmesg -C
  xnu fix
  start=$SECONDS
  wait_for 3600 on_console "root@localhost" || { console > "$out/console.txt"; fail "no shell prompt"; }
  log "shell prompt $((SECONDS - start)) s after insmod xnu.ko"
  sleep 30
  for eol in '\n' '\r'; do
    printf "uname -a; echo done-\$((6*7))$eol" >> /var/tmp/console-in
    wait_for 120 on_console "done-42" && break
  done
  on_console "done-42" || { console > "$out/console.txt"; fail "the shell did not answer"; }
  printf "sync; halt$eol" >> /var/tmp/console-in
  wait_for 900 sh -c "dmesg | grep -a 'the hosted system halted'" || fail "no halt"
  wait_for 300 sh -c "! systemctl is-active -q xnulinux"
  console > "$out/console.txt"
  dmesg > "$out/dmesg.txt"
  log "PureDarwin answered on the console and halted"
  exit 0
fi

# HEAD's modules: as before the fix
dmesg -C
insmod "$(ko head fki)" $carve || fail "HEAD's fki.ko did not load"
log "HEAD's fki.ko loaded"
xnu head
case $case in
  lpa2) symptom="no L1 table for the top window";;
  pie) symptom="Unable to handle kernel write to read-only memory";;
esac
wait_for 900 sh -c "dmesg | grep -a -F '$symptom'" || fail "HEAD: no '$symptom'"
sleep 10
dmesg > "$out/dmesg.txt"
dmesg | grep -a -E 'fki|xnu|Unable|ESR|FSC|Internal error|pc :|lr :' | grep -av 'darwin console' | tail -n 40
log "HEAD: $symptom"
