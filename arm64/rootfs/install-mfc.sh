#!/bin/bash
# install-mfc.sh — the firmware of the Exynos 5433's hardware video codec
# (MFC v8, kernel driver s5p-mfc), as install-wifi.sh does the Wi-Fi's:
#   - s5p-mfc-v8.fw: the one file of ALARM's signed linux-firmware-other
#     package that s5p-mfc loads on this SoC (mfc_drvdata_v8_5433), at the
#     first open of its V4L2 nodes, from /usr/lib/firmware/.  pacman downloads
#     the package and checks its signature; the package itself is not
#     installed (the image ships no firmware package).  Pinned by sha256: the
#     build stops on any other file.  The pin is the file of
#     linux-firmware-other 20261124-1 (2026-11-28), the same bytes as
#     linux-firmware upstream's s5p-mfc-v8.fw; a later package with the same
#     file passes, one that changes the file stops the build until the pin is
#     reviewed (t810-video-check and smoke-check.sh carry the same pin).
#   - LICENSE.s5p-mfc, Samsung's redistribution terms for the file (WHENCE:
#     "Redistributable. See LICENSE.s5p-mfc"), from the same package, at the
#     package's own path.
# Records, for finalize.sh and the MANIFEST:
#   /usr/share/t810-arm64/build/mfc.tsv   step, status, detail
# docs/image/VIDEO-DECODE.md ("In the 64-bit image").
set -euo pipefail

FW_PKG=linux-firmware-other
FW_NAME=s5p-mfc-v8.fw
FW_SHA256=172f80840891c51c2c1e66f93eef35ce15c6c738a0050f1e26da9c6f9908fe5d
FW_DIR=/usr/lib/firmware
CACHE=/var/cache/pacman/pkg
B=/usr/share/t810-arm64/build

die() { printf 'install-mfc: %s\n' "$*" >&2; exit 1; }

mkdir -p "$B"
: > "$B/mfc.tsv"

# --- firmware, from the signed package ------------------------------------------
# -w: download only (the signature is checked); -dd: no dependency is
# looked at (the package has none today).
file="$(pacman -Sdd --print --print-format '%f' "$FW_PKG")" || die "$FW_PKG is not in the sync databases"
ver="$(pacman -Sdd --print --print-format '%v' "$FW_PKG")"
repo="$(pacman -Sdd --print --print-format '%r' "$FW_PKG")"
pacman -Swdd --noconfirm "$FW_PKG"
[ -f "$CACHE/$file" ] || die "pacman did not download $file"
install -d -m 0755 "$FW_DIR"
bsdtar -xOf "$CACHE/$file" "usr/lib/firmware/$FW_NAME" > "$FW_DIR/$FW_NAME.t810" \
    || { rm -f "$FW_DIR/$FW_NAME.t810"; die "no usr/lib/firmware/$FW_NAME in $file"; }
sha="$(sha256sum "$FW_DIR/$FW_NAME.t810" | cut -d' ' -f1)"
if [ "$sha" != "$FW_SHA256" ]; then
    rm -f "$FW_DIR/$FW_NAME.t810"
    die "$FW_NAME from $file: sha256 $sha, expected $FW_SHA256"
fi
mv -f "$FW_DIR/$FW_NAME.t810" "$FW_DIR/$FW_NAME"
chmod 0644 "$FW_DIR/$FW_NAME"
printf 'firmware: %s\tok\tfrom %s/%s %s (signed; the package is not installed), %s bytes, sha256 %s\n' \
    "$FW_NAME" "$repo" "$FW_PKG" "$ver" "$(wc -c < "$FW_DIR/$FW_NAME")" "$sha" > "$B/mfc.tsv"

# --- its licence, from the same package ---------------------------------------------
LIC="usr/share/licenses/$FW_PKG/LICENSE.s5p-mfc"
install -d -m 0755 "/${LIC%/*}"
bsdtar -xOf "$CACHE/$file" "$LIC" > "/$LIC" || die "no $LIC in $file"
[ -s "/$LIC" ] || die "$LIC is empty in $file"
chmod 0644 "/$LIC"
printf 'licence: /%s\tok\tfrom %s %s\n' "$LIC" "$FW_PKG" "$ver" >> "$B/mfc.tsv"
rm -f "$CACHE/$file" "$CACHE/$file.sig"   # 13 MiB that serve no more

echo "install-mfc: $FW_NAME ($FW_PKG $ver, sha256 ok)"
