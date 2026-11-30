#!/bin/bash
# spi2-read.sh: the test of docs/hardware/FINGERPRINT.md §7, on the arm64
# daily system.  Is the fingerprint sensor's SPI controller (SPI2,
# 0x14d40000) readable from the normal world?
#
# Reads, never writes.  Each register is one 32-bit load by peek32, in its
# own process, pinned to CPU 0 (an A53).  First the calibration: SPI0, SPI1
# and SPI3, disabled in the device tree, no driver, clocked; they show what an
# open controller in its reset state reads.  Then SPI2, CH_CFG first and
# alone, then the same registers as the calibration.
#
#   spi2-read.sh --check   preconditions only, no register read
#   spi2-read.sh --run     the test (it may reboot the tablet once)
#   spi2-read.sh --after   after an unexpected reboot: what the last log shows
#
# PEEK32 overrides the binary's path (default: peek32 beside this script).
# The log goes to /root/spi2-read-<UTC time>.log, synced before every read,
# so a panic or a hang leaves the last address tried on disk.

set -u

MODE=${1:-}
HERE=$(cd "$(dirname "$0")" && pwd)
SELF=$HERE/$(basename "$0")
PEEK=${PEEK32:-$HERE/peek32}
CLK=/sys/kernel/debug/clk/clk_summary

# CH_CFG MODE_CFG CS_REG INT_EN STATUS PACKET_CNT SWAP_CFG FB_CLK.  Left out:
# CLK_CFG 0x04 (unused on this IP, the clock comes from the CMU), TX_DATA 0x18
# (write-only), RX_DATA 0x1c (a read pops the RX FIFO), PENDING_CLR 0x24
# (write to clear).
OFFS="00 08 0c 10 14 20 28 2c"
CAL="14d20000 14d30000 14d50000"
SPI2=14d40000
CLOCKS="aclk_peric_66 pclk_spi0 pclk_spi1 pclk_spi2 pclk_spi3"

fail=0
ok()  { printf 'ok    %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; fail=1; }

check() {
    fail=0
    [ "$(id -u)" = 0 ] && ok "root" || bad "not root"
    [ "$(uname -m)" = aarch64 ] && ok "arm64 kernel $(uname -r)" || bad "not the arm64 port"
    [ -x "$PEEK" ] && ok "peek32 at $PEEK" || bad "no peek32 at $PEEK"
    [ -c /dev/mem ] && ok "/dev/mem" || bad "no /dev/mem"

    # The modem's CP off, as the 32-bit plan required.
    if command -v t715-modem-power >/dev/null 2>&1; then
        cp=$(t715-modem-power status --json 2>/dev/null |
             sed -n 's/.*"cp": *"\([a-z][a-z]*\)".*/\1/p' | head -n 1)
        [ "$cp" = off ] && ok "CP off" || bad "CP is '$cp', not off"
    else
        ok "no modem command"
    fi

    # No driver on any block read, and every block disabled in the DT.
    for b in $CAL $SPI2; do
        if grep -qi "^ *$b-" /proc/iomem; then
            bad "a driver holds $b"
        else
            st=$(tr -d '\0' < /proc/device-tree/soc@0/spi@$b/status 2>/dev/null)
            [ "$st" = disabled ] && ok "spi@$b disabled, no driver" ||
                bad "spi@$b status '$st'"
        fi
    done

    # Every bus clock on, read from the gates by the clock framework: an
    # unclocked block can hang the bus.
    if [ -r "$CLK" ]; then
        for c in $CLOCKS; do
            hw=$(awk -v c="$c" '$1 == c { print $9; exit }' "$CLK")
            [ "$hw" = Y ] && ok "$c on" || bad "$c hardware enable '$hw'"
        done
    else
        bad "no $CLK (debugfs)"
    fi

    # A full hang must end in a reset.
    st=$(cat /sys/class/watchdog/watchdog0/state 2>/dev/null)
    to=$(cat /sys/class/watchdog/watchdog0/timeout 2>/dev/null)
    [ "$st" = active ] && ok "watchdog active, ${to}s" || bad "watchdog '$st'"

    # A reboot must not come at a low battery.
    cap=$(cat /sys/class/power_supply/sm5703-fuelgauge/capacity 2>/dev/null)
    ac=$(cat /sys/class/power_supply/sm5703-charger/online 2>/dev/null)
    if [ "${ac:-0}" = 1 ] || [ "${cap:-0}" -ge 30 ]; then
        ok "power: battery ${cap:-?}%, cable ${ac:-?}"
    else
        bad "battery ${cap:-?}% without a cable"
    fi
    return $fail
}

# --- the test ---------------------------------------------------------------

LOG=
log()     { printf '%s\n' "$*" | tee -a "$LOG"; }
logsync() { log "$@"; sync "$LOG" 2>/dev/null || sync; }

declare -A VAL
# peek BLOCK OFFSET: one read; the value in VAL[BLOCK.OFFSET], or the fault.
peek() {
    local addr out rc
    addr=$(printf '%08x' $((0x$1 + 0x$2)))
    logsync "TRY 0x$addr"
    out=$(taskset -c 0 "$PEEK" "0x$addr" 2>&1)
    rc=$?
    log "$out rc=$rc"
    [ $rc = 0 ] && VAL[$1.$2]=${out##* }
    sleep 0.3
    return $rc
}

restore_sysctls() {
    sysctl -q -w kernel.panic_on_rcu_stall="$O_RCU" kernel.softlockup_panic="$O_SOFT" \
        kernel.hung_task_panic="$O_HUNG" >/dev/null 2>&1
}

verdict() {
    local o s2 nz=0 same=0 differs=0 b first
    for b in $CAL; do
        for o in $OFFS; do [ "${VAL[$b.$o]:-}" != 0x00000000 ] && nz=1; done
    done
    # Does SPI2 equal at least one calibration block at every offset?
    for b in $CAL; do
        first=1
        for o in $OFFS; do [ "${VAL[$SPI2.$o]:-}" = "${VAL[$b.$o]:-}" ] || first=0; done
        [ $first = 1 ] && same=1
    done
    s2=0
    for o in $OFFS; do [ "${VAL[$SPI2.$o]:-}" != 0x00000000 ] && s2=1; done
    for o in $OFFS; do
        [ "${VAL[$SPI2.$o]:-}" = 0x00000000 ] || continue
        for b in $CAL; do [ "${VAL[$b.$o]:-}" != 0x00000000 ] && differs=1; done
    done

    log "--- verdict"
    if [ $same = 1 ] && [ $nz = 1 ]; then
        log "SPI2 reads like an open controller in its reset state, non-zero registers"
        log "included: no hardware lock on reads.  FINGERPRINT.md §6 stays open."
    elif [ $s2 = 0 ] && [ $differs = 1 ]; then
        log "SPI2 reads zero where the open controllers do not: a read-as-zero lock."
        log "FINGERPRINT.md §6 stops here."
    elif [ $nz = 0 ] && [ $s2 = 0 ]; then
        log "Every controller reads zero: reset values and a read-as-zero lock look"
        log "the same.  Inconclusive; telling them apart needs a write and read-back,"
        log "a separate decision."
    else
        log "SPI2 is readable but differs from the open controllers (configured since"
        log "reset?).  No lock on reads; compare the values above."
    fi
}

run() {
    check || { echo "preconditions failed: nothing read"; exit 1; }

    # Keep the tablet awake for the whole run.
    if [ -z "${SPI2_INHIBITED:-}" ]; then
        export SPI2_INHIBITED=1
        exec systemd-inhibit --what=sleep:idle --who=spi2-read \
            --why="FINGERPRINT.md 7 read test" --mode=block /bin/bash "$SELF" --run
    fi

    LOG=/root/spi2-read-$(date -u +%Y%m%dT%H%M%SZ).log
    : > "$LOG"
    sync
    log "spi2-read $(date -u +%FT%TZ) kernel $(uname -r)"

    # A core stuck on the bus becomes a panic, then a reset (kernel.panic
    # reboots after its delay); restored on exit.
    O_RCU=$(sysctl -n kernel.panic_on_rcu_stall)
    O_SOFT=$(sysctl -n kernel.softlockup_panic)
    O_HUNG=$(sysctl -n kernel.hung_task_panic)
    trap restore_sysctls EXIT
    sysctl -q -w kernel.panic_on_rcu_stall=1 kernel.softlockup_panic=1 kernel.hung_task_panic=1
    echo "<6>spi2-read: start" > /dev/kmsg

    log "--- calibration: SPI0, SPI1, SPI3"
    for b in $CAL; do
        for o in $OFFS; do
            if ! peek "$b" "$o"; then
                log "--- verdict"
                log "a calibration block faulted: stop, nothing read on SPI2"
                exit 5
            fi
        done
    done

    log "--- SPI2, CH_CFG alone"
    sleep 1
    if ! peek "$SPI2" 00; then
        log "--- verdict"
        log "SPI2 CH_CFG ends in a bus error: a hardware lock.  FINGERPRINT.md §6 stops here."
        exit 0
    fi
    log "--- SPI2, the other registers"
    for o in $OFFS; do
        [ "$o" = 00 ] && continue
        peek "$SPI2" "$o" || { log "SPI2 +0x$o faulted after a clean CH_CFG"; exit 6; }
    done

    log "--- kernel log since the start"
    dmesg | sed -n '/spi2-read: start/,$p' |
        grep -iE 'abort|serror|unhandled|oops|bus error|rcu|lockup' | tee -a "$LOG"
    verdict
    sync
    log "log: $LOG"
}

after() {
    local last
    last=$(ls -t /root/spi2-read-*.log 2>/dev/null | head -n 1)
    [ -n "$last" ] || { echo "no log"; exit 1; }
    echo "== $last"
    tail -n 5 "$last"
    if tail -n 1 "$last" | grep -q '^TRY '; then
        echo "-- the last read never returned: an SError panic or a hang, so a"
        echo "   hardware lock (the clock was checked on before the read)."
    fi
    echo "-- previous boot's kernel log:"
    journalctl -b -1 -k --no-pager 2>/dev/null |
        grep -iE 'spi2-read|abort|serror|panic|rcu|lockup' | tail -n 20
}

case $MODE in
    --check) check; exit $? ;;
    --run)   run ;;
    --after) after ;;
    *) sed -n '2,20p' "$0"; exit 2 ;;
esac
