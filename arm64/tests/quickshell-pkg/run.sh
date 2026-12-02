#!/usr/bin/env bash
# arm64/tests/quickshell-pkg/run.sh — off-device checks of the 64-bit image's
# quickshell rebuild (rootfs/pkg/quickshell), the package that replaces
# ALARM's quickshell 0.3.2-1 (built against Qt 6.12.0, while the image's
# qt6-base is newer; quickshell links Qt's private API). Exits 0 only if
# every check passes; the last line is "ALL PASS".
#
# What is checked (no Docker, no build): the PKGBUILD parses, says aarch64,
# pins Arch's source by sha256, records where it came from (Arch's packaging
# repository, tag 0.3.2-1, commit), and its pkgrel sorts above ALARM's 1;
# the image installs it (packages.mobile, from [t810-omarchy] only), the
# smoke check fails unless the installed one is ours and was built against
# the installed qt6-base, and docs/ROOTFS.md lists it.
#
# Usage: bash arm64/tests/quickshell-pkg/run.sh

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ARM64_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"   # arm64/
ROOTFS="$ARM64_DIR/rootfs"
PKGBUILD="$ROOTFS/pkg/quickshell/PKGBUILD"

npass=0 nfail=0
pass() { npass=$((npass + 1)); echo "PASS  $1"; }
fail() { nfail=$((nfail + 1)); echo "FAIL  $1"; }

echo "== pkg/quickshell/PKGBUILD parses, says aarch64, pins Arch's source"
if bash -n "$PKGBUILD" 2>/dev/null; then
    pass "bash -n pkg/quickshell/PKGBUILD"
else
    fail "bash -n pkg/quickshell/PKGBUILD"
fi
if grep '^arch=' "$PKGBUILD" | grep -q 'aarch64'; then
    pass "pkg/quickshell/PKGBUILD's arch=() lists aarch64 ($(sed -n 's/^arch=//p' "$PKGBUILD"))"
else
    fail "pkg/quickshell/PKGBUILD's arch=() does not list aarch64"
fi
# The upstream version is the one ALARM ships (0.3.2), the pkgrel above ALARM's 1.
got="$(sed -n -e 's/^pkgver=//p' -e 's/^pkgrel=\([0-9.]*\).*/\1/p' "$PKGBUILD" | paste -sd- -)"
if [ "$(printf '%s\n' "$got" | sed -n 's/^\([0-9.]*\)-.*/\1/p')" = 0.3.2 ] \
   && [ "$(printf '%s\n' "$got" "0.3.2-1" | sort -V | tail -n1)" = "$got" ]; then
    pass "pkg/quickshell is $got: pkgver 0.3.2 as ALARM's, pkgrel above ALARM's 0.3.2-1"
else
    fail "pkg/quickshell is $got, want pkgver 0.3.2 with a pkgrel above 0.3.2-1"
fi
# Arch's pin of the v0.3.2 source archive, and the source is that archive.
if grep -q "archive/v\$pkgver.tar.gz" "$PKGBUILD" \
   && grep -qx "sha256sums=('f14115a73c9fff6aa6399f924b632e88c3ce2cead2657f814a7825341f35baad')" "$PKGBUILD"; then
    pass "the source is the v0.3.2 archive, pinned by Arch's sha256 f14115a7..."
else
    fail "pkg/quickshell/PKGBUILD does not pin Arch's sha256 of the v0.3.2 archive"
fi
# Where the PKGBUILD came from: Arch's packaging repository, tag 0.3.2-1, commit.
if grep -q 'gitlab.archlinux.org/archlinux/packaging/packages/quickshell' "$PKGBUILD" \
   && grep -q 'tag 0.3.2-1, commit 341378af3c7a59abd642842b61a2831f89220ae9' "$PKGBUILD"; then
    pass "the header records Arch's packaging repo, tag 0.3.2-1, commit 341378af"
else
    fail "the header does not record the source tag and commit"
fi

echo "== the image installs it, from [t810-omarchy] only"
list_names() { # non-comment package names of a packages.* list
    sed -n 's/^[[:space:]]*\([^#[:space:]][^#[:space:]]*\).*/\1/p' "$1"
}
if list_names "$ROOTFS/packages.mobile" | grep -qx quickshell; then
    pass "packages.mobile installs quickshell (from [t810-omarchy], pkg/)"
else
    fail "packages.mobile does not list quickshell"
fi
if grep -q '\[ "\$repo" = t810-omarchy \]' "$ROOTFS/install-mobile.sh"; then
    pass "install-mobile.sh installs packages.mobile only from [t810-omarchy]"
else
    fail "install-mobile.sh no longer requires [t810-omarchy] for the list"
fi
if grep -qx 'quickshell' <<< "$(sed -n 's/^required="\(.*\)"/\1/p' "$ROOTFS/install-packages.sh" | tr ' ' '\n')"; then
    pass "install-packages.sh still requires quickshell (Omarchy's base list)"
else
    fail "install-packages.sh's required list lost quickshell"
fi

echo "== the smoke check fails unless it is ours, runs, and matches qt6-base"
if grep -q "^expect_version quickshell '0" "$ROOTFS/smoke-check-omarchy" \
   && grep -qF '0\.3\.2-1\.1' "$ROOTFS/smoke-check-omarchy"; then
    pass "smoke-check-omarchy pins quickshell 0.3.2-1.1 (ours, not ALARM's 0.3.2-1)"
else
    fail "smoke-check-omarchy does not pin quickshell 0.3.2-1.1"
fi
if grep -q 'version "quickshell --version" quickshell --version' "$ROOTFS/smoke-check-omarchy"; then
    pass "smoke-check-omarchy runs quickshell --version"
else
    fail "smoke-check-omarchy no longer runs quickshell --version"
fi
if grep -q 'built against' "$ROOTFS/smoke-check-omarchy" \
   && grep -q 'qt6-base' "$ROOTFS/smoke-check-omarchy" \
   && grep -q -- '--private-check-compat' "$ROOTFS/smoke-check-omarchy"; then
    pass "smoke-check-omarchy checks the Qt quickshell was built against equals the installed qt6-base"
else
    fail "smoke-check-omarchy does not check quickshell's build Qt against qt6-base"
fi

echo "== docs/ROOTFS.md lists the image's own package"
if grep -q 'pkg/quickshell' "$ARM64_DIR/docs/ROOTFS.md"; then
    pass "docs/ROOTFS.md mentions pkg/quickshell"
else
    fail "docs/ROOTFS.md does not mention pkg/quickshell"
fi

echo "== $npass passed, $nfail failed"
if [ "$nfail" = 0 ]; then
    echo "ALL PASS"
    exit 0
fi
echo "FAILED"
exit 1
