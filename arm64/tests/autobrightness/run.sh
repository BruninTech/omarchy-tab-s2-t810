#!/usr/bin/env bash
# tests/autobrightness/run.sh — off-device verification suite for the 64-bit
# image's t810-autobrightness (arm64/rootfs/overlay/: the script, its unit,
# /etc/t810/autobrightness.conf; arm64/docs/AUTOBRIGHTNESS.md).
#
# Runs the unittest suite against a fake sysfs tree: no sensor (exit 0 with
# one log line), dark room -> minimum, bright room -> maximum, a step change
# written in steps, no write while the screen is off (brightness 0 and
# bl_power), the user override then the resume, a bad config value falling
# back to the default with a log line, status, and the overlay's files.
#
# Usage: arm64/tests/autobrightness/run.sh (or: cd there && python3 -m unittest)
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
PY=${PYTHON:-python3}

out=$("$PY" -m unittest discover -s "$HERE" -p 'test_*.py' -v 2>&1)
rc=$?
printf '%s\n' "$out"

if [ "$rc" -eq 0 ] && printf '%s\n' "$out" | tail -n 1 | grep -q '^OK'; then
    printf 'ALL TESTS PASSED\n'
    exit 0
fi
printf 'TESTS FAILED\n' >&2
exit 1
