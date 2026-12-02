#!/usr/bin/env bash
# arm64/tests/camera-pkgs/run.sh — off-device checks of the 64-bit image's
# camera packages (rootfs/pkg/t810-camera, libcamera, omacam), ported from
# image/pkg/ of the owner's repository for aarch64. Exits 0 only if every
# check passes; the last line is "ALL PASS".
#
# What is checked (no Docker, no build): the three PKGBUILDs parse and say
# aarch64, the image installs the three packages and enables
# t810-camera-tables.service, and no sensor mode table (.seq) or ISP firmware
# file is anywhere in the arm64 tree — the tables are Samsung's data, made on
# the tablet by t810-camera-tables.service at the first boot.
#
# Usage: bash arm64/tests/camera-pkgs/run.sh

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ARM64_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"   # arm64/
ROOTFS="$ARM64_DIR/rootfs"

npass=0 nfail=0
pass() { npass=$((npass + 1)); echo "PASS  $1"; }
fail() { nfail=$((nfail + 1)); echo "FAIL  $1"; }

echo "== the three PKGBUILDs parse and say aarch64"
for p in t810-camera libcamera omacam; do
    if bash -n "$ROOTFS/pkg/$p/PKGBUILD" 2>/dev/null; then
        pass "bash -n pkg/$p/PKGBUILD"
    else
        fail "bash -n pkg/$p/PKGBUILD"
    fi
    if grep -qx 'arch=(aarch64)' "$ROOTFS/pkg/$p/PKGBUILD"; then
        pass "pkg/$p/PKGBUILD says arch=(aarch64)"
    else
        fail "pkg/$p/PKGBUILD does not say arch=(aarch64)"
    fi
done
# The pkgrel moved past the armv7h packages' (the packaging changed: arch).
for pair in 't810-camera 0.2.3 2' 'libcamera 0.7.2 4.2' 'omacam 0.3.3 2'; do
    set -- $pair
    want="$2-$3"
    got="$(sed -n -e 's/^pkgver=//p' -e 's/^pkgrel=\([0-9.]*\).*/\1/p' "$ROOTFS/pkg/$1/PKGBUILD" | paste -sd- -)"
    if [ "$got" != "$want" ] && [ "$(printf '%s\n' "$got" "$want" | sort -V | tail -n1)" = "$got" ]; then
        pass "pkg/$1 $got sorts above the armv7h $want"
    else
        fail "pkg/$1 is $got, want it above the armv7h $want"
    fi
done

echo "== the image installs the three packages and enables the unit"
list_names() { # non-comment package names of a packages.* list
    sed -n 's/^[[:space:]]*\([^#[:space:]][^#[:space:]]*\).*/\1/p' "$1"
}
for n in t810-camera libcamera libcamera-ipa omacam; do
    if list_names "$ROOTFS/packages.mobile" | grep -qx "$n"; then
        pass "packages.mobile installs $n (from [t810-omarchy], pkg/)"
    else
        fail "packages.mobile does not list $n"
    fi
done
if grep -q 'systemctl enable t810-camera-tables.service' "$ROOTFS/configure-omarchy.sh" \
   && grep -q 'systemctl enable t810-camera-tables.service' "$ROOTFS/pkg/t810-camera/t810-camera.install"; then
    pass "the image enables t810-camera-tables.service (configure-omarchy.sh and the package's scriptlet)"
else
    fail "t810-camera-tables.service is not enabled by the image"
fi
if grep -q 't810-camera-tables.service enabled' "$ROOTFS/smoke-check-omarchy"; then
    pass "the smoke check fails unless the unit is enabled"
else
    fail "smoke-check-omarchy does not check the unit"
fi
# omacam's video dependencies, from ALARM, are in packages.extra.
for n in gstreamer gst-plugins-base gst-plugins-good gst-plugins-ugly gst-plugin-pipewire; do
    if list_names "$ROOTFS/packages.extra" | grep -qx "$n"; then
        pass "packages.extra installs $n (omacam's video)"
    else
        fail "packages.extra does not list $n"
    fi
done

echo "== no mode table or ISP firmware anywhere in the arm64 tree"
if [ -z "$(find "$ARM64_DIR" -name '*.seq' -print -quit)" ]; then
    pass "no .seq file under arm64/"
else
    fail "a .seq file is under arm64/: $(find "$ARM64_DIR" -name '*.seq' | head -3)"
fi
if [ -z "$(find "$ROOTFS/pkg" \( -iname '*fimc*' -o -iname '*.bin' -o -iname '*.fw' \) -print -quit)" ]; then
    pass "no ISP firmware file under rootfs/pkg/"
else
    fail "a firmware file is under rootfs/pkg/: $(find "$ROOTFS/pkg" \( -iname '*fimc*' -o -iname '*.bin' -o -iname '*.fw' \))"
fi
if [ -z "$(grep -rn '\.seq' "$ROOTFS/pkg/" | grep -v 't810-camera-tables')" ]; then
    pass "grep -rn '\\.seq' rootfs/pkg/ finds only t810-camera-tables's own names"
else
    fail "a .seq reference outside t810-camera-tables: $(grep -rn '\.seq' "$ROOTFS/pkg/" | grep -v 't810-camera-tables' | head -3)"
fi
# The tables are made on the tablet: the script reads the SYSTEM partition's
# firmware (sha256-checked) and writes /usr/lib/firmware/t810/.
if grep -q '/dev/disk/by-partlabel/SYSTEM' "$ROOTFS/pkg/t810-camera/t810-camera-tables" \
   && grep -q "OUT = '/usr/lib/firmware/t810'" "$ROOTFS/pkg/t810-camera/t810-camera-tables" \
   && grep -q 'FW_SHA256' "$ROOTFS/pkg/t810-camera/t810-camera-tables"; then
    pass "t810-camera-tables makes the tables on the tablet (SYSTEM partition, sha256, /usr/lib/firmware/t810)"
else
    fail "t810-camera-tables no longer reads the tablet's own firmware"
fi

echo "== $npass passed, $nfail failed"
if [ "$nfail" = 0 ]; then
    echo "ALL PASS"
    exit 0
fi
echo "FAILED"
exit 1
