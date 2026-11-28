#!/usr/bin/env bash
# arm64/tests/video/run.sh — off-device suites of the 64-bit image's hardware
# video decoding (the MFC, s5p-mfc; docs/image/VIDEO-DECODE.md, "In the 64-bit
# image"):
#   test_t715_video_check.sh  t715-video-check on fake roots: no MFC, MFC
#                             present, --bench with stubbed FFmpeg output
#   test_video_image.sh       the build's side: mpv's drop-in and its include
#                             line, the firmware pin, gst-plugins-good, the
#                             smoke checks, the documentation
#
# Usage: bash arm64/tests/video/run.sh
# Prints each suite's own output, then PASS/FAIL per suite; the last line is
# "ALL TESTS PASSED" or "TESTS FAILED". Exit 0 only when every suite passes.

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

SUITES=(
    test_t715_video_check.sh
    test_video_image.sh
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
