#!/usr/bin/env bash
# Phase 1 — sauvegarde des partitions depuis TWRP (root), en LECTURE SEULE.
#
# - Les images sont lues par `dd if=<partition>` côté tablette et transmises par
#   `adb exec-out` : rien n'est écrit sur la tablette.
# - Chaque image est vérifiée : SHA-256 calculé sur la tablette = SHA-256 sur le Mac.
# - Tout part dans $PRIVATE_DIR (hors dépôt) : EFS et m9kefs contiennent l'IMEI.
# - Seuls les blobs non personnels utiles au portage sont copiés dans dumps/.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PRIVATE_DIR="${PRIVATE_DIR:-$HOME/t810-private}"
OUT="$PRIVATE_DIR/backups/$(date +%Y%m%d-%H%M%S)"
BYNAME=/dev/block/platform/15540000.dwmmc0/by-name

: "${ANDROID_SERIAL:?ANDROID_SERIAL doit désigner la tablette (adb devices -l)}"
export ANDROID_SERIAL

state="$(adb get-state 2>/dev/null || true)"
dev="$(adb shell getprop ro.product.device 2>/dev/null | tr -d '\r')"
uid="$(adb shell id -u 2>/dev/null | tr -d '\r')"
if [ "$state" != "recovery" ] || [ "$uid" != "0" ]; then
  echo "ABANDON : il faut TWRP (état=$state, uid=$uid)" >&2; exit 1
fi
case "$dev" in gts210wifi) ;; *) echo "ABANDON : appareil '$dev' inattendu" >&2; exit 1 ;; esac

# Partitions sauvegardées. SYSTEM (3 Go) permet de revenir à Android plus tard.
# SM-T810 est Wi-Fi seul (aucune partition modem/RADIO/m9kefs).
PARTS="EFS PERSISTENT PERSDATA PARAM CARRIER BOTA0 BOTA1 BOOT DNT SYSTEM"
[ "${SKIP_SYSTEM:-0}" = 1 ] && PARTS="${PARTS% SYSTEM}"

mkdir -p "$OUT"
: > "$OUT/SHA256SUMS"
for p in $PARTS; do
  if ! adb shell "test -b $BYNAME/$p" ; then echo "  $p : absent, ignoré"; continue; fi
  printf "  %-11s " "$p"
  adb exec-out "dd if=$BYNAME/$p bs=1048576 2>/dev/null" > "$OUT/$p.img"
  remote="$(adb shell "sha256sum $BYNAME/$p" | tr -d '\r' | awk '{print $1}')"
  if command -v sha256sum >/dev/null 2>&1; then
    local_sum="$(sha256sum "$OUT/$p.img" | awk '{print $1}')"
  else
    local_sum="$(shasum -a 256 "$OUT/$p.img" | awk '{print $1}')"
  fi
  size="$(stat -c %s "$OUT/$p.img" 2>/dev/null || stat -f %z "$OUT/$p.img")"
  if [ "$remote" != "$local_sum" ]; then
    echo "ÉCHEC sha256 (tablette=$remote mac=$local_sum)"; exit 1
  fi
  echo "$local_sum  $p.img" >> "$OUT/SHA256SUMS"
  echo "OK $size octets"
done

echo "Infos noyau TWRP (pas le noyau d'origine)"
adb shell 'cat /proc/iomem' 2>/dev/null | tr -d '\r' > "$OUT/twrp_iomem.txt" || true
adb shell 'cat /proc/cmdline' 2>/dev/null | tr -d '\r' > "$OUT/twrp_cmdline.txt" || true
adb exec-out 'cat /proc/config.gz' > "$OUT/twrp_config.gz" 2>/dev/null || true
chmod -R go-rwx "$PRIVATE_DIR"

# Blobs non personnels utiles au portage (noyau + ramdisk + PARAM d'origine)
mkdir -p "${T810_DUMPS_DIR:-$ROOT/dumps}/stock"
cp "$OUT/BOOT.img" "${T810_DUMPS_DIR:-$ROOT/dumps}/stock/boot.img"
grep -E " BOOT\.img$" "$OUT/SHA256SUMS" > "${T810_DUMPS_DIR:-$ROOT/dumps}/stock/SHA256SUMS"

echo "Sauvegardes : $OUT"
