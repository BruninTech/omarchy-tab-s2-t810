#!/usr/bin/env bash
# test_t810_video_check.sh — off-device test of the 64-bit image's
# t810-video-check (arm64/rootfs/overlay/usr/local/bin/t810-video-check), the
# check of the MFC hardware video decoder (docs/image/VIDEO-DECODE.md, "In the
# 64-bit image").
#
# The tool runs against a fake root (T810_ROOT: its /sys, /proc, /dev, /etc
# and /usr/lib/firmware) with a PATH of its own: a directory of links to the
# few system tools it needs (sed, awk, grep, ...), and in front of it, per
# case, stubs of lsmod, v4l2-ctl, ffmpeg, mpv, gst-inspect-1.0 and
# gst-launch-1.0 that record their arguments.  No real lsmod, ffmpeg or mpv
# of this machine is ever on PATH.  Every case runs under /bin/sh and, when
# there is one, /bin/dash.
#   (a)  no MFC, no tools: exit 0, a "not present" line for each part
#   (a2) no MFC, the tools there: v4l2-ctl is never called, exit 0
#   (b)  MFC present (lsmod, sysfs, nodes, firmware, CMA, FFmpeg, mpv, GStreamer)
#   (b2) MFC present without lsmod: the module from /sys/module
#   (b3) v4l2-ctl cannot open the decoder node
#   (c)  --bench with stubbed FFmpeg output: fps and CPU seconds of each decode
#   (c2) --bench, the hardware decode fails: exit 1, the software one still runs
#   (c3) --bench without an MFC node: the hardware decode is not run, exit 0
#   (c4) --bench without ffmpeg: exit 0
#   (c5) --bench with GStreamer: the gst-launch decode is run, fps and CPU
#        from its output; without gst-launch-1.0, h264parse or v4l2h264dec,
#        a "not run" line, exit 0; a failed gst-launch: exit 1
#   (d)  usage: --help, unknown arguments, an unreadable FILE
#   (e)  read-only: no sudo, su, runuser, modprobe, no write into the root
#
# Usage: arm64/tests/video/test_t810_video_check.sh (or arm64/tests/video/run.sh)
# Prints "ok - ..." per group, "PASS" at the end; exit 1 on the first
# failure (with the tool's output and the stubs' calls).  Needs bash 3.2 or
# later; nothing outside a temporary directory.
# Patterns in single quotes are literal on purpose; fail exits, so A && B || fail is safe.
# shellcheck disable=SC2015,SC2016
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)   # arm64/
TOOL="$here/rootfs/overlay/usr/local/bin/t810-video-check"
DROPIN="$here/rootfs/overlay/etc/mpv/t810-video.conf"
[ -f "$TOOL" ] || { echo "SETUP ERROR: no $TOOL" >&2; exit 2; }
[ -f "$DROPIN" ] || { echo "SETUP ERROR: no $DROPIN" >&2; exit 2; }

t=$(mktemp -d "${TMPDIR:-/tmp}/t810-video-test.XXXXXX")
cleanup() { chmod -R u+rwx "$t" 2>/dev/null || true; rm -rf "$t"; }
trap cleanup EXIT

SHELLS="/bin/sh"
[ -x /bin/dash ] && SHELLS="$SHELLS /bin/dash"

fail() {
    printf 'not ok - %s\n' "$1" >&2
    echo "--- stdout+stderr ($SH)" >&2; cat "$t/out" >&2 2>/dev/null || true
    echo "--- calls" >&2; cat "$t/calls" >&2 2>/dev/null || true
    exit 1
}

# --- the system tools the script may use, and nothing else --------------------
mkdir -p "$t/sysbin"
for c in sh sed awk grep cat wc tr cut tail head id rm; do
    p=$(command -v "$c") || { echo "SETUP ERROR: no $c" >&2; exit 2; }
    ln -s "$p" "$t/sysbin/$c"
done
if p=$(command -v sha256sum); then ln -s "$p" "$t/sysbin/sha256sum"
elif p=$(command -v shasum); then ln -s "$p" "$t/sysbin/shasum"
else echo "SETUP ERROR: no sha256sum or shasum" >&2; exit 2
fi
sha_of() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
    else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# --- stubs ------------------------------------------------------------------------
# Each records "name args..." in $CALLS; behaviour from the environment.
mkdir -p "$t/stubs"
cat > "$t/stubs/lsmod" <<'STUB'
#!/bin/sh
echo "lsmod $*" >> "$CALLS"
echo "Module                  Size  Used by"
if [ "${FAKE_MFC:-0}" = 1 ]; then
    echo "s5p_mfc                86016  0"
    echo "videobuf2_dma_contig    20480  1 s5p_mfc"
fi
echo "brcmfmac              393216  0"
STUB
cat > "$t/stubs/v4l2-ctl" <<'STUB'
#!/bin/sh
echo "v4l2-ctl $*" >> "$CALLS"
if [ "${FAKE_V4L2_FAIL:-0}" = 1 ]; then
    echo "Cannot open device $3, exiting." >&2
    exit 1
fi
printf 'ioctl: VIDIOC_ENUM_FMT\n\tType: Video Output Multiplanar\n\n'
printf "\t[0]: 'H264' (H.264, compressed)\n\t[1]: 'H263' (H.263, compressed)\n"
printf "\t[2]: 'MPG2' (MPEG-2 ES, compressed)\n\t[3]: 'VP80' (VP8, compressed)\n"
STUB
# ffmpeg: -decoders lists the wrappers; a decode prints FFmpeg 9.1's stderr
# (progress lines ended by CR, the final one by LF, -benchmark's lines).
cat > "$t/stubs/ffmpeg" <<'STUB'
#!/bin/sh
echo "ffmpeg $*" >> "$CALLS"
case " $* " in
    *" -decoders "*)
        echo " V....D h264                 H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10"
        echo " V..... h264_v4l2m2m         V4L2 mem2mem H.264 decoder wrapper (codec h264)"
        echo " V..... vp8_v4l2m2m          V4L2 mem2mem VP8 decoder wrapper (codec vp8)"
        exit 0 ;;
esac
case " $* " in
    *" -c:v h264_v4l2m2m "*)
        if [ "${FAKE_HW_FAIL:-0}" = 1 ]; then
            echo "[h264_v4l2m2m @ 0xaaab115edec0] Could not find a valid device" >&2
            echo "Error opening output files: Invalid argument" >&2
            echo "bench: maxrss=55928KiB" >&2
            exit 234
        fi
        printf 'frame=  600 fps= 60 q=-0.0 size=N/A time=00:00:10.00 bitrate=N/A speed=   2x\r' >&2
        printf 'frame= 1800 fps= 60 q=-0.0 Lsize=N/A time=00:00:30.00 bitrate=N/A speed=0.996x elapsed=0:00:30.12    \n' >&2
        printf 'bench: utime=3.900s stime=0.400s rtime=30.120s\nbench: maxrss=61234KiB\n' >&2 ;;
    *)
        printf 'frame= 1200 fps=116 q=-0.0 size=N/A time=00:00:20.00 bitrate=N/A speed=3.9x\r' >&2
        printf 'frame= 1800 fps=116 q=-0.0 Lsize=N/A time=00:00:30.00 bitrate=N/A speed=1.94x elapsed=0:00:15.50    \n' >&2
        printf 'bench: utime=57.100s stime=1.200s rtime=15.500s\nbench: maxrss=212345KiB\n' >&2 ;;
esac
exit 0
STUB
cat > "$t/stubs/mpv" <<'STUB'
#!/bin/sh
echo "mpv $*" >> "$CALLS"
exit 0
STUB
# gst-inspect-1.0 ELEMENT: 0 when the element is one of the two MFC pipeline
# elements and its condition holds (v4l2h264dec needs the MFC, FAKE_MFC;
# h264parse needs FAKE_H264PARSE, set per case: it does not depend on the
# node), 1 otherwise.
cat > "$t/stubs/gst-inspect-1.0" <<'STUB'
#!/bin/sh
echo "gst-inspect-1.0 $*" >> "$CALLS"
case "$1" in
    v4l2h264dec) [ "${FAKE_MFC:-0}" = 1 ] ;;
    h264parse)   [ "${FAKE_H264PARSE:-0}" = 1 ] ;;
    *) return 1 ;;
esac
STUB
# gst-launch-1.0: the MFC pipeline's output on stdout, like GStreamer 1.28's
# (fakesink's "last-message = chain" lines, the final "Execution ended after
# H:MM:SS.n"); a failure writes GStreamer's ERROR line to stderr.
cat > "$t/stubs/gst-launch-1.0" <<'STUB'
#!/bin/sh
echo "gst-launch-1.0 $*" >> "$CALLS"
if [ "${FAKE_GST_FAIL:-0}" = 1 ]; then
    echo "ERROR: from element /GstPipeline:pipeline0/GstV4l2H264Dec:v4l2h264dec0: Failed to process frame" >&2
    echo "ERROR: pipeline doesn't want to preroll." >&2
    exit 1
fi
n=0
while [ "$n" -lt "${FAKE_GST_FRAMES:-1800}" ]; do
    printf '/GstPipeline:pipeline0/GstFakeSink:fakesink0: last-message = chain   ******* (fakesink0:sink) (%d bytes, dts: none, pts: 0:00:00.%09d, duration: 0:00:00.033333333, offset: %d, offset_end: %d, flags: 00000000 , meta: none) 0xffffac0057f0\n' 32768 "$n" "$n" $((n + 1))
    n=$((n + 1))
done
echo "Setting pipeline to NULL ..."
echo "Freeing pipeline ..."
printf 'Execution ended after %s\n' "${FAKE_GST_WALL:-0:00:15.500000000}"
exit 0
STUB
chmod 0755 "$t/stubs/"*

# stubdir NAME TOOL...: a PATH directory with only these stubs.
stubdir() {
    local d="$t/path-$1" s
    shift
    rm -rf "$d"
    mkdir -p "$d"
    for s in "$@"; do ln -s "$t/stubs/$s" "$d/$s"; done
    printf '%s' "$d"
}

# --- fake roots -------------------------------------------------------------------
# mkroot DIR none|mfc
mkroot() {
    local r="$1" kind="$2" i
    mkdir -p "$r/proc" "$r/dev" "$r/sys/class/video4linux" "$r/etc"
    printf 'MemTotal:        1873420 kB\nMemFree:          612344 kB\nCmaTotal:         262144 kB\nCmaFree:          201728 kB\n' \
        > "$r/proc/meminfo"
    # A V4L2 node that is not the MFC: the scaler's mem2mem node.
    mkdir -p "$r/sys/class/video4linux/video2"
    echo "exynos-gsc.0-m2m" > "$r/sys/class/video4linux/video2/name"
    : > "$r/dev/video2"
    [ "$kind" = mfc ] || return 0
    mkdir -p "$r/sys/module/s5p_mfc" "$r/sys/devices/platform/soc/152e0000.mfc" \
             "$r/sys/bus/platform/drivers/s5p-mfc"
    echo live > "$r/sys/module/s5p_mfc/initstate"
    for i in bind unbind uevent; do : > "$r/sys/bus/platform/drivers/s5p-mfc/$i"; done
    ln -s ../../../../devices/platform/soc/152e0000.mfc "$r/sys/bus/platform/drivers/s5p-mfc/152e0000.mfc"
    ln -s ../../../../module/s5p_mfc "$r/sys/bus/platform/drivers/s5p-mfc/module"
    mkdir -p "$r/sys/class/video4linux/video0" "$r/sys/class/video4linux/video1"
    echo "s5p-mfc-dec" > "$r/sys/class/video4linux/video0/name"
    echo "s5p-mfc-enc" > "$r/sys/class/video4linux/video1/name"
    : > "$r/dev/video0"
    : > "$r/dev/video1"
    mkdir -p "$r/usr/lib/firmware"
    printf 'not the real MFC firmware\n' > "$r/usr/lib/firmware/s5p-mfc-v8.fw"
    mkdir -p "$r/etc/mpv"
    printf '# Omarchy\nhwdec=auto-safe\n\n# SM-T810\ninclude=/etc/mpv/t810-video.conf\n' > "$r/etc/mpv/mpv.conf"
    cp "$DROPIN" "$r/etc/mpv/t810-video.conf"
}

# run_tool ROOT PATHDIR [ARGS...]: the tool under $SH; output in $t/out, status in RC.
run_tool() {
    local root="$1" pd="$2"
    shift 2
    : > "$t/calls"
    set +e
    env -i HOME="$t/home" CALLS="$t/calls" PATH="$pd:$t/sysbin" T810_ROOT="$root" \
        FAKE_MFC="${FAKE_MFC:-0}" FAKE_HW_FAIL="${FAKE_HW_FAIL:-0}" FAKE_V4L2_FAIL="${FAKE_V4L2_FAIL:-0}" \
        FAKE_H264PARSE="${FAKE_H264PARSE:-0}" FAKE_GST_FAIL="${FAKE_GST_FAIL:-0}" \
        FAKE_GST_FRAMES="${FAKE_GST_FRAMES:-1800}" FAKE_GST_WALL="${FAKE_GST_WALL:-0:00:15.500000000}" \
        "$SH" "$TOOL" "$@" > "$t/out" 2>&1
    RC=$?
    set -e
}
has()   { grep -qxF -- "$1" "$t/out" || fail "$2: no line '$1'"; }
hasnt() { ! grep -qF -- "$1" "$t/out" || fail "$2: unexpected '$1'"; }
called() { grep -qxF -- "$1" "$t/calls" || fail "$2: no call '$1'"; }

mkdir -p "$t/home"
mkroot "$t/none" none
mkroot "$t/mfc" mfc
NONE="$t/none"
MFC="$t/mfc"
FW_SUM=$(sha_of "$MFC/usr/lib/firmware/s5p-mfc-v8.fw")
PIN=$(sed -n 's/^FW_SHA256=\([0-9a-f]*\)$/\1/p' "$TOOL")
[ ${#PIN} = 64 ] || { echo "SETUP ERROR: no FW_SHA256 pin in $TOOL" >&2; exit 2; }
ALL=$(stubdir all lsmod v4l2-ctl ffmpeg mpv gst-inspect-1.0 gst-launch-1.0)
NOLSMOD=$(stubdir nolsmod v4l2-ctl ffmpeg mpv gst-inspect-1.0 gst-launch-1.0)
NOFFMPEG=$(stubdir noffmpeg lsmod v4l2-ctl mpv gst-inspect-1.0 gst-launch-1.0)
NOGSTLAUNCH=$(stubdir nogstlaunch lsmod v4l2-ctl ffmpeg mpv gst-inspect-1.0)
NOTHING=$(stubdir nothing)
printf 'not a real video\n' > "$t/clip.mp4"

for SH in $SHELLS; do
    tag="[$SH]"

    # (a) no MFC, no tools
    FAKE_MFC=0 run_tool "$NONE" "$NOTHING"
    [ "$RC" = 0 ] || fail "(a)$tag exit $RC, expected 0"
    has "lsmod: not present (kmod); reading $NONE/sys/module" "(a)$tag"
    has "module: s5p_mfc not present (not loaded)" "(a)$tag"
    has "driver: s5p-mfc not present ($NONE/sys/bus/platform/drivers/s5p-mfc)" "(a)$tag"
    has "firmware: $NONE/usr/lib/firmware/s5p-mfc-v8.fw not present" "(a)$tag"
    has "nodes: no V4L2 node named s5p-mfc (not present)" "(a)$tag"
    has "decoder formats: not present (no s5p-mfc-dec node)" "(a)$tag"
    has "CMA: CmaFree 201728 kB (197 MiB) of CmaTotal 262144 kB (256 MiB)" "(a)$tag"
    has "ffmpeg: not present" "(a)$tag"
    has "mpv: not present" "(a)$tag"
    has "gst-inspect-1.0: not present (gstreamer)" "(a)$tag"
    hasnt "h264parse" "(a)$tag no gstreamer line at all"
    hasnt "exynos-gsc" "(a)$tag the scaler node is not the MFC"
    [ ! -s "$t/calls" ] || fail "(a)$tag a tool was called"
    # No /proc/meminfo at all: still exit 0.
    mv "$NONE/proc/meminfo" "$NONE/proc/meminfo.off"
    FAKE_MFC=0 run_tool "$NONE" "$NOTHING"
    mv "$NONE/proc/meminfo.off" "$NONE/proc/meminfo"
    [ "$RC" = 0 ] || fail "(a)$tag no meminfo: exit $RC"
    has "CMA: not present (no CmaTotal/CmaFree in $NONE/proc/meminfo)" "(a)$tag no meminfo"
    echo "ok - (a)$tag no MFC, no tools: exit 0, a 'not present' line for each part"

    # (a2) no MFC, the tools there: lsmod is read, v4l2-ctl is not called.
    FAKE_MFC=0 run_tool "$NONE" "$ALL"
    [ "$RC" = 0 ] || fail "(a2)$tag exit $RC"
    has "module: s5p_mfc not present (not loaded)" "(a2)$tag"
    hasnt "lsmod: not present" "(a2)$tag"
    has "decoder formats: not present (no s5p-mfc-dec node)" "(a2)$tag"
    has "ffmpeg: V4L2 mem2mem decoders: h264_v4l2m2m vp8_v4l2m2m" "(a2)$tag"
    has "gstreamer: v4l2h264dec not present (no MFC decoder node, or no gst-plugins-good)" "(a2)$tag"
    has "gstreamer: h264parse not present (no gst-plugins-bad-libs)" "(a2)$tag"
    called "lsmod " "(a2)$tag"
    ! grep -q '^v4l2-ctl' "$t/calls" || fail "(a2)$tag v4l2-ctl called without an MFC node"
    ! grep -q '^ffmpeg .*-i ' "$t/calls" || fail "(a2)$tag a decode ran without --bench"
    echo "ok - (a2)$tag no MFC, tools present: lsmod read, v4l2-ctl not called, exit 0"

    # (b) MFC present (and h264parse: it does not depend on the node)
    FAKE_MFC=1 FAKE_H264PARSE=1 run_tool "$MFC" "$ALL"
    [ "$RC" = 0 ] || fail "(b)$tag exit $RC"
    has "module: s5p_mfc loaded (size 86016, used by 0)" "(b)$tag"
    has "driver: s5p-mfc bound to 152e0000.mfc" "(b)$tag"
    has "firmware: $MFC/usr/lib/firmware/s5p-mfc-v8.fw, 26 bytes, sha256 $FW_SUM (NOT the image's pin $PIN)" "(b)$tag"
    has "node: $MFC/dev/video0: s5p-mfc-dec" "(b)$tag"
    has "node: $MFC/dev/video1: s5p-mfc-enc" "(b)$tag"
    hasnt "exynos-gsc" "(b)$tag the scaler node is not listed"
    called "v4l2-ctl --list-formats-out -d $MFC/dev/video0" "(b)$tag"
    [ "$(grep -c '^v4l2-ctl' "$t/calls")" = 1 ] || fail "(b)$tag v4l2-ctl called more than once (the encoder node?)"
    grep -qxF "$(printf '    \t%s' "[0]: 'H264' (H.264, compressed)")" "$t/out" || fail "(b)$tag the decoder's formats are not printed, indented"
    has "CMA: CmaFree 201728 kB (197 MiB) of CmaTotal 262144 kB (256 MiB)" "(b)$tag"
    has "mpv: $MFC/etc/mpv/mpv.conf includes $MFC/etc/mpv/t810-video.conf: hwdec=v4l2m2m-copy hwdec-codecs=h264,vp8,mpeg2video,mpeg4" "(b)$tag"
    has "gstreamer: v4l2h264dec present (gst-plugins-good's video4linux2 plugin, on the MFC node)" "(b)$tag"
    has "gstreamer: h264parse present (gst-plugins-bad-libs, the image's since gtk4)" "(b)$tag"
    hasnt "overrides it" "(b)$tag no user mpv config"
    # The same with the user's own hwdec= in ~/.config/mpv/mpv.conf.
    mkdir -p "$t/home/.config/mpv"
    printf 'hwdec=no\n' > "$t/home/.config/mpv/mpv.conf"
    FAKE_MFC=1 run_tool "$MFC" "$ALL"
    rm -rf "$t/home/.config"
    has "mpv: $t/home/.config/mpv/mpv.conf sets hwdec=no, which overrides it" "(b)$tag user override"
    # Omarchy's mpv.conf without the include= line.
    cp "$MFC/etc/mpv/mpv.conf" "$t/mpv.conf.keep"
    printf 'hwdec=auto-safe\n' > "$MFC/etc/mpv/mpv.conf"
    FAKE_MFC=1 run_tool "$MFC" "$ALL"
    cp "$t/mpv.conf.keep" "$MFC/etc/mpv/mpv.conf"
    has "mpv: present, $MFC/etc/mpv/mpv.conf does not include $MFC/etc/mpv/t810-video.conf (hwdec as mpv.conf says)" "(b)$tag no include"
    echo "ok - (b)$tag MFC present: module, driver, firmware sha256, both nodes, formats of the decoder only, CMA, FFmpeg, mpv, GStreamer"

    # (b2) no lsmod: the module from /sys/module
    FAKE_MFC=1 run_tool "$MFC" "$NOLSMOD"
    [ "$RC" = 0 ] || fail "(b2)$tag exit $RC"
    has "lsmod: not present (kmod); reading $MFC/sys/module" "(b2)$tag"
    has "module: s5p_mfc loaded ($MFC/sys/module/s5p_mfc/initstate: live)" "(b2)$tag"
    rm "$MFC/sys/module/s5p_mfc/initstate"
    FAKE_MFC=1 run_tool "$MFC" "$NOLSMOD"
    echo live > "$MFC/sys/module/s5p_mfc/initstate"
    has "module: s5p_mfc built into the kernel" "(b2)$tag built in"
    echo "ok - (b2)$tag no lsmod: loaded or built in, from /sys/module"

    # (b3) v4l2-ctl cannot open the node (no access to it)
    chmod 000 "$MFC/dev/video0"
    FAKE_MFC=1 FAKE_V4L2_FAIL=1 run_tool "$MFC" "$ALL"
    chmod 0644 "$MFC/dev/video0"
    [ "$RC" = 0 ] || fail "(b3)$tag exit $RC"
    has "v4l2-ctl --list-formats-out -d $MFC/dev/video0 failed: Cannot open device $MFC/dev/video0, exiting." "(b3)$tag"
    if [ "$(id -u)" != 0 ]; then
        grep -q "cannot open $MFC/dev/video0 (not in the video group?)$" "$t/out" || fail "(b3)$tag no video-group hint"
    fi
    echo "ok - (b3)$tag v4l2-ctl fails: the error and the video-group hint, exit 0"

    # (c) --bench with stubbed FFmpeg output
    FAKE_MFC=1 run_tool "$MFC" "$ALL" --bench "$t/clip.mp4"
    [ "$RC" = 0 ] || fail "(c)$tag exit $RC"
    has "== bench: $t/clip.mp4 ==" "(c)$tag"
    has "hardware (h264_v4l2m2m): 1800 frames in 30.12 s: 59.8 fps, CPU 4.30 s (user 3.90, system 0.40)" "(c)$tag"
    has "software (FFmpeg's default decoder): 1800 frames in 15.50 s: 116.1 fps, CPU 58.30 s (user 57.10, system 1.20)" "(c)$tag"
    called "ffmpeg -hide_banner -nostdin -benchmark -c:v h264_v4l2m2m -i $t/clip.mp4 -an -f null -" "(c)$tag"
    called "ffmpeg -hide_banner -nostdin -benchmark -i $t/clip.mp4 -an -f null -" "(c)$tag"
    [ "$(grep -c '^ffmpeg .* -i ' "$t/calls")" = 2 ] || fail "(c)$tag not exactly two decodes"
    # the read-only part ran first
    has "node: $MFC/dev/video0: s5p-mfc-dec" "(c)$tag"
    # --bench=FILE is the same
    FAKE_MFC=1 run_tool "$MFC" "$ALL" "--bench=$t/clip.mp4"
    [ "$RC" = 0 ] || fail "(c)$tag --bench=FILE exit $RC"
    has "hardware (h264_v4l2m2m): 1800 frames in 30.12 s: 59.8 fps, CPU 4.30 s (user 3.90, system 0.40)" "(c)$tag --bench=FILE"
    echo "ok - (c)$tag --bench: fps and CPU seconds of the MFC and the software decodes"

    # (c2) the hardware decode fails
    FAKE_MFC=1 FAKE_HW_FAIL=1 run_tool "$MFC" "$ALL" --bench "$t/clip.mp4"
    [ "$RC" = 1 ] || fail "(c2)$tag exit $RC, expected 1"
    has "hardware (h264_v4l2m2m): FAILED (ffmpeg exit 234): Error opening output files: Invalid argument" "(c2)$tag"
    has "software (FFmpeg's default decoder): 1800 frames in 15.50 s: 116.1 fps, CPU 58.30 s (user 57.10, system 1.20)" "(c2)$tag"
    echo "ok - (c2)$tag --bench, the MFC decode fails: FAILED with FFmpeg's error, the software decode still runs, exit 1"

    # (c3) no MFC node: the hardware decode is not run
    FAKE_MFC=0 run_tool "$NONE" "$ALL" --bench "$t/clip.mp4"
    [ "$RC" = 0 ] || fail "(c3)$tag exit $RC"
    has "hardware (h264_v4l2m2m): not run, no s5p-mfc-dec node (not present)" "(c3)$tag"
    has "software (FFmpeg's default decoder): 1800 frames in 15.50 s: 116.1 fps, CPU 58.30 s (user 57.10, system 1.20)" "(c3)$tag"
    ! grep -q 'h264_v4l2m2m -i' "$t/calls" || fail "(c3)$tag the hardware decode ran"
    echo "ok - (c3)$tag --bench without an MFC node: software only, exit 0"

    # (c4) no ffmpeg
    FAKE_MFC=1 run_tool "$MFC" "$NOFFMPEG" --bench "$t/clip.mp4"
    [ "$RC" = 0 ] || fail "(c4)$tag exit $RC"
    has "ffmpeg: not present" "(c4)$tag"
    has "bench: ffmpeg not present" "(c4)$tag"
    ! grep -q '^gst-launch-1.0' "$t/calls" || fail "(c4)$tag gst-launch ran without ffmpeg"
    echo "ok - (c4)$tag --bench without ffmpeg: 'not present', exit 0"

    # (c5) the GStreamer decode: run when both elements are present, fps and
    # CPU seconds from gst-launch's stdout and /proc sampling (a stub cannot
    # fill /proc: the CPU comes out as the sampled ticks, 0 with the stub).
    FAKE_MFC=1 FAKE_H264PARSE=1 FAKE_GST_FRAMES=1800 FAKE_GST_WALL=0:00:15.500000000 \
        run_tool "$MFC" "$ALL" --bench "$t/clip.mp4"
    [ "$RC" = 0 ] || fail "(c5)$tag exit $RC"
    grep -qE '^gstreamer \(h264parse ! v4l2h264dec\): 1800 frames in 15\.50 s: 116\.1 fps, CPU 0\.0[0-9] s$' "$t/out" \
        || fail "(c5)$tag missing expected GStreamer line in $(cat "$t/out")"
    called "gst-launch-1.0 -v filesrc location=$t/clip.mp4 ! qtdemux ! h264parse ! v4l2h264dec ! fakesink silent=false sync=false" "(c5)$tag"
    [ "$(grep -c '^gst-launch-1.0' "$t/calls")" = 1 ] || fail "(c5)$tag gst-launch called more than once"
    # The read-only part reported the same elements first.
    has "gstreamer: h264parse present (gst-plugins-bad-libs, the image's since gtk4)" "(c5)$tag"
    # No h264parse: not run, exit 0, and gst-launch is not called.
    FAKE_MFC=1 FAKE_H264PARSE=0 run_tool "$MFC" "$ALL" --bench "$t/clip.mp4"
    [ "$RC" = 0 ] || fail "(c5)$tag no h264parse: exit $RC"
    has "gstreamer (h264parse ! v4l2h264dec): not run, h264parse not present" "(c5)$tag"
    ! grep -q '^gst-launch-1.0 ' "$t/calls" || fail "(c5)$tag gst-launch ran without h264parse"
    # No v4l2h264dec (no MFC node): not run too.
    FAKE_MFC=0 FAKE_H264PARSE=1 run_tool "$MFC" "$ALL" --bench "$t/clip.mp4"
    [ "$RC" = 0 ] || fail "(c5)$tag no v4l2h264dec: exit $RC"
    has "gstreamer (h264parse ! v4l2h264dec): not run, v4l2h264dec not present (no MFC decoder node, or no gst-plugins-good)" "(c5)$tag"
    ! grep -q '^gst-launch-1.0 ' "$t/calls" || fail "(c5)$tag gst-launch ran without the MFC node"
    # No gst-launch-1.0 at all.
    FAKE_MFC=1 FAKE_H264PARSE=1 run_tool "$MFC" "$NOGSTLAUNCH" --bench "$t/clip.mp4"
    [ "$RC" = 0 ] || fail "(c5)$tag no gst-launch: exit $RC"
    has "gstreamer (h264parse ! v4l2h264dec): not run, gst-launch-1.0 not present" "(c5)$tag"
    # A failed pipeline: FAILED with GStreamer's error line, exit 1.
    FAKE_MFC=1 FAKE_H264PARSE=1 FAKE_GST_FAIL=1 run_tool "$MFC" "$ALL" --bench "$t/clip.mp4"
    [ "$RC" = 1 ] || fail "(c5)$tag gst-launch failed: exit $RC, expected 1"
    has "gstreamer (h264parse ! v4l2h264dec): FAILED (gst-launch exit 1): ERROR: from element /GstPipeline:pipeline0/GstV4l2H264Dec:v4l2h264dec0: Failed to process frame" "(c5)$tag"
    echo "ok - (c5)$tag --bench with GStreamer: the MFC pipeline run when both elements are there, 'not run' and exit 0 without them, FAILED and exit 1 on a decode error"

    # (d) usage
    run_tool "$NONE" "$NOTHING" --help
    [ "$RC" = 0 ] && grep -q '^Usage: t810-video-check \[--bench FILE\]$' "$t/out" || fail "(d)$tag --help"
    run_tool "$NONE" "$NOTHING" --frobnicate
    [ "$RC" = 2 ] || fail "(d)$tag unknown argument: exit $RC, expected 2"
    run_tool "$NONE" "$NOTHING" --bench
    [ "$RC" = 2 ] || fail "(d)$tag --bench without FILE: exit $RC, expected 2"
    run_tool "$NONE" "$ALL" --bench "$t/no-such-file.mp4"
    [ "$RC" = 2 ] || fail "(d)$tag --bench on a missing FILE: exit $RC, expected 2"
    grep -qF "cannot read '$t/no-such-file.mp4'" "$t/out" || fail "(d)$tag no message for a missing FILE"
    [ ! -s "$t/calls" ] || fail "(d)$tag a tool ran on a usage error"
    echo "ok - (d)$tag usage: --help 0, unknown argument 2, --bench without a readable FILE 2"
done

# (e) read-only: nothing that needs or takes root, nothing written into the root.
! grep -nE '(^|[^a-z-])(sudo|su|runuser|pkexec|modprobe|insmod|rmmod)( |$)' "$TOOL" \
    || fail "(e) the tool calls a root or module command"
! grep -nE '>[[:space:]]*"?\$R' "$TOOL" || fail "(e) the tool writes into the root"
before=$(cd "$MFC" && find . -print | sort | cksum)
SH=/bin/sh FAKE_MFC=1 run_tool "$MFC" "$ALL" --bench "$t/clip.mp4"
after=$(cd "$MFC" && find . -print | sort | cksum)
[ "$before" = "$after" ] || fail "(e) the fake root changed during a run"
sh -n "$TOOL" || fail "(e) sh -n"
[ ! -x /bin/dash ] || dash -n "$TOOL" || fail "(e) dash -n"
head -n 1 "$TOOL" | grep -qx '#!/bin/sh' || fail "(e) not a /bin/sh script"
[ -x "$TOOL" ] || fail "(e) the tool is not executable in the overlay"
echo "ok - (e) read-only: no root or module command, the fake root unchanged, parses under sh and dash"

echo PASS
