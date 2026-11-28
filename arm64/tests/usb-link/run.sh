#!/usr/bin/env bash
# arm64/tests/usb-link/run.sh — off-device suites of the 64-bit image's USB
# link (arm64/rootfs/overlay/: usb-rndis-setup, /etc/usb-rndis/function,
# NetworkManager's unmanaged file):
#   test_usb_rndis_setup.sh   usb-rndis-setup on a fake configfs that
#                             behaves like the kernel: no carrier until a
#                             host is plugged, no event when one comes.
#                             Each function value's gadget (functions, the
#                             configuration and its links, the OS
#                             descriptors, the interface names), and for
#                             "auto" the bridge usb0 over the two ports
#                             that carries 172.16.42.1 from boot, with a
#                             Mac, a Windows PC, a Linux host, with no
#                             host, and through a second run
#
# Usage: bash arm64/tests/usb-link/run.sh
# Prints each suite's own output, then PASS/FAIL per suite; the last line is
# "ALL TESTS PASSED" or "TESTS FAILED". Exit 0 only when every suite passes.

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

SUITES=(
    test_usb_rndis_setup.sh
)

FAILURES=0
for suite in "${SUITES[@]}"; do
    echo "== $suite"
    if bash "$SCRIPT_DIR/$suite"; then
        printf 'PASS  %s\n' "$suite"
    else
        printf 'FAIL  %s\n' "$suite" >&2
        FAILURES=$((FAILURES + 1))
    fi
done

if [ "$FAILURES" -gt 0 ]; then
    printf 'TESTS FAILED (%d suite(s))\n' "$FAILURES" >&2
    exit 1
fi

printf 'ALL TESTS PASSED\n'
exit 0
