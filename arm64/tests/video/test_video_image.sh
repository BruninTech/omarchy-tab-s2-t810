#!/usr/bin/env bash
# test_video_image.sh — off-device checks of the 64-bit image's hardware video
# decoding (docs/image/VIDEO-DECODE.md, "In the 64-bit image"): what the build
# installs and configures, read from the build's own files.
#   (a) mpv's drop-in, arm64/rootfs/overlay/etc/mpv/t810-video.conf: exactly
#       its four keys and values, mpv options that exist (mpv 0.42.0's
#       --list-options), FFmpeg AVOptions that exist (h264_v4l2m2m's), codecs
#       the MFC decodes
#   (b) configure-omarchy.sh's mpv block, run on a copy of Omarchy's
#       /etc/mpv/mpv.conf: one include= line at the end, idempotent, and a
#       stop when a file is missing
#   (c) the firmware pin: install-mfc.sh's package, file and sha256 (64
#       lowercase hex digits), the same pin in t810-video-check and
#       smoke-check.sh, the refusal on a mismatch, pacman as the only source;
#       the Dockerfile runs the script in the base image, finalize.sh records it
#   (d) packages.extra: gst-plugins-good, a mandatory line; no
#       gst-plugins-bad (h264parse comes from gst-plugins-bad-libs, already
#       a dependency of gtk4: docs/image/VIDEO-DECODE.md)
#   (e) the smoke checks expect what the drop-in says; every script parses
#   (f) the documentation's section
#
# Usage: arm64/tests/video/test_video_image.sh (or arm64/tests/video/run.sh)
# Prints "ok - ..." per group, "PASS" at the end; exit 1 on the first
# failure.  Needs bash 3.2 or later; nothing outside a temporary directory.
# Patterns in single quotes are literal on purpose; fail exits, so A && B || fail is safe.
# shellcheck disable=SC2015,SC2016
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)   # arm64/
top=$(cd -- "$here/.." && pwd)
RF="$here/rootfs"
DROPIN="$RF/overlay/etc/mpv/t810-video.conf"
TOOL="$RF/overlay/usr/local/bin/t810-video-check"
MFC="$RF/install-mfc.sh"
DOC="$top/docs/image/VIDEO-DECODE.md"
for f in "$DROPIN" "$TOOL" "$MFC" "$RF/configure-omarchy.sh" "$RF/Dockerfile" "$RF/finalize.sh" \
         "$RF/smoke-check.sh" "$RF/smoke-check-omarchy" "$RF/packages.extra" "$RF/install-packages.sh" "$DOC"; do
    [ -f "$f" ] || { echo "SETUP ERROR: no $f" >&2; exit 2; }
done

t=$(mktemp -d "${TMPDIR:-/tmp}/t810-video-image.XXXXXX")
trap 'rm -rf "$t"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; [ ! -s "$t/out" ] || { echo "--- output" >&2; cat "$t/out" >&2; }; exit 1; }

# --- (a) the drop-in ------------------------------------------------------------------
# Its settings: every line that is not a comment or blank.
grep -vE '^[[:space:]]*(#|$)' "$DROPIN" > "$t/settings"
cat > "$t/want" <<'EOF'
hwdec=v4l2m2m-copy
hwdec-codecs=h264,vp8,mpeg2video,mpeg4
ytdl-format=bestvideo[vcodec^=avc1][height<=1080]+bestaudio/best
vd-lavc-o=num_output_buffers=6
EOF
diff -u "$t/want" "$t/settings" > "$t/out" || fail "(a) the drop-in's settings are not the four expected lines"
: > "$t/out"
# Option names: mpv 0.42.0-3's (ALARM aarch64, the image's), from
# `mpv --list-options` in the build container on 2026-11-28.
MPV_OPTS=" hwdec hwdec-codecs ytdl-format vd-lavc-o include "
while IFS='=' read -r k _; do
    case "$MPV_OPTS" in *" $k "*) ;; *) fail "(a) $k is not an mpv option this test knows" ;; esac
done < "$t/settings"
[ "$(cut -d= -f1 "$t/settings" | sort | uniq -d)" = "" ] || fail "(a) a key appears twice"
# vd-lavc-o: AVOptions of FFmpeg 9.1's h264_v4l2m2m (`ffmpeg -h decoder=h264_v4l2m2m`:
# num_output_buffers, num_capture_buffers, from 2 to INT_MAX).
o=$(sed -n 's/^vd-lavc-o=//p' "$t/settings")
for kv in $(printf '%s' "$o" | tr ',' ' '); do
    k=${kv%%=*} v=${kv#*=}
    case "$k" in num_output_buffers|num_capture_buffers) ;; *) fail "(a) vd-lavc-o: $k is not an h264_v4l2m2m option" ;; esac
    case "$v" in ''|*[!0-9]*) fail "(a) vd-lavc-o: $k=$v is not an integer" ;; esac
    [ "$v" -ge 2 ] || fail "(a) vd-lavc-o: $k=$v is under FFmpeg's minimum of 2"
done
# Codecs: what the MFC v8 decodes (mpv's names), and nothing it does not.
for c in $(sed -n 's/^hwdec-codecs=//p' "$t/settings" | tr ',' ' '); do
    case "$c" in h264|vp8|mpeg1video|mpeg2video|mpeg4|h263|vc1) ;; *) fail "(a) hwdec-codecs: the MFC does not decode $c" ;; esac
done
grep -qE '^ytdl-format=bestvideo\[vcodec\^=avc1\]\[height<=1080\]\+bestaudio/best$' "$t/settings" \
    || fail "(a) ytdl-format is not H.264 up to 1080p"
[ "$(stat -c %a "$DROPIN" 2>/dev/null || stat -f %Lp "$DROPIN")" = 644 ] || fail "(a) the drop-in is not mode 0644"
echo "ok - (a) the drop-in: hwdec=v4l2m2m-copy, the MFC's codecs, avc1 up to 1080p, num_output_buffers=6; known mpv and FFmpeg options"

# --- (b) configure-omarchy.sh's mpv block, on copies ----------------------------------------
awk '/^# --- mpv: hardware decoding on the MFC/ { on = 1 } /^# The image.s language/ { on = 0 } on' \
    "$RF/configure-omarchy.sh" > "$t/block.sh"
[ -s "$t/block.sh" ] || fail "(b) no mpv block in configure-omarchy.sh"
grep -q 'include=/etc/mpv/t810-video.conf' "$t/block.sh" || fail "(b) the block does not write the include= line"
# Its files moved under $t; the include= line's value stays /etc/mpv/t810-video.conf.
sed -e 's|include=/etc/mpv/|T810_INCLUDE_KEEP|g' -e "s|/etc/mpv/|$t/etc/mpv/|g" \
    -e 's|T810_INCLUDE_KEEP|include=/etc/mpv/|g' "$t/block.sh" > "$t/block-t.sh"
grep -q "^mc=$t/etc/mpv/mpv.conf$" "$t/block-t.sh" || fail "(b) the block's mpv.conf path is not mc=/etc/mpv/mpv.conf"
run_block() {
    set +e
    bash -c 'set -euo pipefail
        v="omarchy-settings 4.5.0-3"
        log() { :; }; die() { echo "DIE: $*"; exit 1; }; record() { echo "RECORD: $*"; }
        . "$1"' _ "$t/block-t.sh" > "$t/out" 2>&1
    RC=$?
    set -e
}
mkdir -p "$t/etc/mpv"
cp "$DROPIN" "$t/etc/mpv/t810-video.conf"
# Omarchy's file (omarchy-settings 4.5.0-3), without a final newline to be hard.
printf '# Decode video on the GPU through mpv'"'"'s list of reliable hardware decoders,\n# falling back to software when none applies. ~/.config/mpv/mpv.conf overrides this.\nhwdec=auto-safe' \
    > "$t/etc/mpv/mpv.conf"
run_block
[ "$RC" = 0 ] || fail "(b) the block failed (exit $RC)"
[ "$(tail -n 1 "$t/etc/mpv/mpv.conf")" = 'include=/etc/mpv/t810-video.conf' ] || fail "(b) mpv.conf does not end with the include= line"
grep -qx 'hwdec=auto-safe' "$t/etc/mpv/mpv.conf" || fail "(b) Omarchy's hwdec= line was lost (no final newline)"
awk '/^hwdec=auto-safe$/ { h = NR } /^include=\/etc\/mpv\/t810-video.conf$/ { i = NR } END { exit !(h && i > h) }' "$t/etc/mpv/mpv.conf" \
    || fail "(b) the include= line is not after Omarchy's hwdec="
grep -q '^RECORD: mpv ok .*hwdec=v4l2m2m-copy' "$t/out" || fail "(b) no build record"
cp "$t/etc/mpv/mpv.conf" "$t/once"
run_block
[ "$RC" = 0 ] && cmp -s "$t/once" "$t/etc/mpv/mpv.conf" || fail "(b) a second run changed mpv.conf"
[ "$(grep -c '^include=' "$t/etc/mpv/mpv.conf")" = 1 ] || fail "(b) not exactly one include= line"
rm "$t/etc/mpv/mpv.conf"
run_block
[ "$RC" = 1 ] && grep -q "^DIE: no $t/etc/mpv/mpv.conf" "$t/out" || fail "(b) no stop without Omarchy's mpv.conf"
printf 'hwdec=auto-safe\n' > "$t/etc/mpv/mpv.conf"
rm "$t/etc/mpv/t810-video.conf"
run_block
[ "$RC" = 1 ] && grep -q "^DIE: no $t/etc/mpv/t810-video.conf" "$t/out" || fail "(b) no stop without the drop-in"
: > "$t/out"
echo "ok - (b) configure-omarchy.sh: one include= line after Omarchy's hwdec=, idempotent, stops without either file"

# --- (c) the firmware pin --------------------------------------------------------------------
one() { # VAR FILE: the one value of VAR=... in FILE
    local n
    n=$(grep -c "^$1=" "$2" || true)
    [ "$n" = 1 ] || fail "(c) $1= appears $n times in ${2#"$top"/}"
    sed -n "s/^$1=//p" "$2"
}
pin=$(one FW_SHA256 "$MFC")
printf '%s\n' "$pin" | grep -qxE '[0-9a-f]{64}' || fail "(c) install-mfc.sh's FW_SHA256 is not 64 lowercase hex digits: $pin"
[ "$(one FW_PKG "$MFC")" = linux-firmware-other ] || fail "(c) FW_PKG is not linux-firmware-other"
[ "$(one FW_NAME "$MFC")" = s5p-mfc-v8.fw ] || fail "(c) FW_NAME is not s5p-mfc-v8.fw"
[ "$(one FW_SHA256 "$TOOL")" = "$pin" ] || fail "(c) t810-video-check's pin is not install-mfc.sh's"
grep -qF "[ \"\$sha\" = $pin ]" "$RF/smoke-check.sh" || fail "(c) smoke-check.sh does not check s5p-mfc-v8.fw against the pin"
grep -qF 'sha256sum /usr/lib/firmware/s5p-mfc-v8.fw' "$RF/smoke-check.sh" || fail "(c) smoke-check.sh does not hash the installed file"
# The refusal: a mismatch removes the extracted file and stops; the file is moved in place only after the check.
awk '/if \[ "\$sha" != "\$FW_SHA256" \]; then/ { c = NR } /rm -f "\$FW_DIR\/\$FW_NAME.t810"/ && c && !r { r = NR }
     /die "\$FW_NAME from \$file: sha256/ && r && !d { d = NR } /mv -f "\$FW_DIR\/\$FW_NAME.t810" "\$FW_DIR\/\$FW_NAME"/ { m = NR }
     END { exit !(c && r > c && d > r && m > d) }' "$MFC" || fail "(c) install-mfc.sh does not refuse a mismatch before installing"
grep -q '^set -euo pipefail$' "$MFC" || fail "(c) install-mfc.sh does not stop on errors"
grep -q 'pacman -Swdd --noconfirm "\$FW_PKG"' "$MFC" || fail "(c) the package is not downloaded by pacman (signature checked)"
! grep -nE '(curl|wget|https?://)' "$MFC" || fail "(c) install-mfc.sh has another download path"
! grep -nE 'pacman -S(dd|yu)? --noconfirm|pacman -U' "$MFC" || fail "(c) install-mfc.sh installs the package"
grep -q 'usr/share/licenses/$FW_PKG/LICENSE.s5p-mfc' "$MFC" || fail "(c) the licence is not installed"
# The Dockerfile: a RUN of the base image's stage, with its bind mount.
awk '/^FROM .* AS rootfs-base$/ { b = 1 } /^FROM .* AS rootfs-omarchy$/ { b = 0 }
     b && /source=install-mfc.sh,target=\/t810\/install-mfc.sh/ { m = 1 } b && m && /bash \/t810\/install-mfc.sh$/ { r = 1 }
     END { exit !r }' "$RF/Dockerfile" || fail "(c) the Dockerfile does not run install-mfc.sh in the base image"
grep -q 'table "\$B/mfc.tsv"' "$RF/finalize.sh" || fail "(c) finalize.sh does not put mfc.tsv in the MANIFEST"
echo "ok - (c) the firmware pin: linux-firmware-other's s5p-mfc-v8.fw, sha256 $pin, the same in the tool and the smoke check; refused on a mismatch; pacman only; in the base image"

# --- (d) packages.extra ------------------------------------------------------------------------
# install-packages.sh's list_entries, with the name only.
sed -n 's/^[[:space:]]*\([^#[:space:]][^#[:space:]]*\)[[:space:]]*\(#[[:space:]]*\(.*\)\)\{0,1\}$/\1/p' "$RF/packages.extra" > "$t/extra"
grep -qx 'gst-plugins-good' "$t/extra" || fail "(d) gst-plugins-good is not a mandatory line of packages.extra"
[ "$(grep -cx 'gst-plugins-good' "$t/extra")" = 1 ] || fail "(d) gst-plugins-good listed twice"
grep -qx 'gst-plugins-bad' "$t/extra" && fail "(d) gst-plugins-bad is listed: h264parse comes from gst-plugins-bad-libs, which gtk4 already pulls in; gst-plugins-bad adds 24 packages, 5.2 MiB downloaded, 24.4 MiB installed, and does not carry h264parse on Arch Linux ARM"
grep -q 'list_entries() {' "$RF/install-packages.sh" || fail "(d) install-packages.sh's list_entries changed: update this test"
echo "ok - (d) packages.extra: gst-plugins-good (mandatory), no gst-plugins-bad (h264parse is in gst-plugins-bad-libs, already there)"

# --- (e) the smoke checks, and every script parses ----------------------------------------------
want=$(sed -n "s/^want='\(.*\)'$/\1/p" "$RF/smoke-check-omarchy")
exp="t810-mpv hwdec=$(sed -n 's/^hwdec=//p' "$t/settings") codecs=$(sed -n 's/^hwdec-codecs=//p' "$t/settings") o=$(sed -n 's/^vd-lavc-o=//p' "$t/settings") ytdl=$(sed -n 's/^ytdl-format=//p' "$t/settings")"
[ "$want" = "$exp" ] || fail "(e) smoke-check-omarchy expects '$want', the drop-in says '$exp'"
grep -qF "[ \"\$(tail -n 1 \"\$mc\" 2>/dev/null)\" = 'include=/etc/mpv/t810-video.conf' ]" "$RF/smoke-check-omarchy" \
    || fail "(e) smoke-check-omarchy does not check the include= line"
grep -q 'libgstvideo4linux2.so' "$RF/smoke-check-omarchy" || fail "(e) smoke-check-omarchy does not check GStreamer's video4linux2 plugin"
grep -q '/usr/local/bin/t810-video-check' "$RF/smoke-check.sh" || fail "(e) smoke-check.sh does not run t810-video-check"
for f in "$MFC" "$RF/configure-omarchy.sh" "$RF/finalize.sh" "$RF/smoke-check.sh"; do
    bash -n "$f" || fail "(e) bash -n ${f#"$top"/}"
done
bash -n "$RF/smoke-check-omarchy" || fail "(e) bash -n smoke-check-omarchy"
sh -n "$TOOL" || fail "(e) sh -n t810-video-check"
echo "ok - (e) the smoke checks expect the drop-in's values, the firmware pin and the tool; the scripts parse"

# --- (f) the documentation -----------------------------------------------------------------------
sec=$(awk '/^## In the 64-bit image$/ { on = 1; next } on && /^## / { on = 0 } on' "$DOC")
[ -n "$sec" ] || fail "(f) no '## In the 64-bit image' section in docs/image/VIDEO-DECODE.md"
for w in t810-video-check s5p-mfc-v8.fw linux-firmware-other "$pin" /etc/mpv/t810-video.conf gst-plugins-good --bench; do
    printf '%s\n' "$sec" | grep -qF -- "$w" || fail "(f) the section does not mention $w"
done
echo "ok - (f) docs/image/VIDEO-DECODE.md: the 64-bit image's section"

echo PASS
