#!/usr/bin/env bash
# test_t715_android_firstrun.sh: off-device test of t715-android-firstrun
# (rootfs/overlay-omarchy/usr/local/bin/t715-android-firstrun), the set-up
# for a person who opened Waydroid's app entry on a tablet where Android is
# not set up yet.
#
# Runs the script on this machine with PATH stand-ins for sudo,
# xdg-terminal-exec, foot and notify-send, and the script's own hooks
# (T715_ANDROID_CFG, T715_ANDROID_FIRSTRUN_SETUP, and its hooks for the
# launcher names) pointed into a temporary directory.  Verifies:
#   - with waydroid.cfg it says Android is set up and exits 0 (nothing runs)
#   - in a terminal: answer y runs `t715-android-setup all --gapps`, n and
#     an empty answer run it without the flag; "Press Enter" waits
#   - the set-up failing: the exit code is shown, the exit is non-zero
#   - without a terminal: it starts itself again through xdg-terminal-exec,
#     or `foot -e` when that is missing
#   - with neither launcher: notify-send gets the command, exit 1
#
# The script asks its question and waits for Enter only when stdin is a
# terminal ([ -t 0]), so those cases run under a pseudo-terminal made with
# python3's pty module (test-only); nothing in the script is bypassed.
# Needs bash 3.2 or later and python3; works on macOS and Linux.  Nothing
# outside a temporary directory.
#
# Usage: bash arm64/tests/android/test_t715_android_firstrun.sh
# Prints "ok - ..." per group, "PASS" at the end; exit 1 on the first
# failure (with what the stubs collected).
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../rootfs" && pwd)
FR="$here/overlay-omarchy/usr/local/bin/t715-android-firstrun"
[ -f "$FR" ] || { echo "SETUP ERROR: no $FR" >&2; exit 2; }

t=$(mktemp -d "${TMPDIR:-/tmp}/t715-android-firstrun-test.XXXXXX")
cleanup() { rm -rf "$t"; }
trap cleanup EXIT

fail() {
    printf 'not ok - %s\n' "$1" >&2
    echo "--- calls" >&2; cat "$t/calls" 2>/dev/null || true
    echo "--- output" >&2; cat "$t/out" 2>/dev/null || true
    echo "--- stderr" >&2; cat "$t/err" 2>/dev/null || true
    exit 1
}

# --- stand-ins ------------------------------------------------------------------
# Every stand-in writes "name:arguments" to one log ($CALLS).  sudo then runs
# the command it was given (a stand-in that only logged would prove that
# sudo was asked, not that the set-up ran); the set-up stand-in exits with
# T715_TEST_SETUP_RC.
mkdir -p "$t/bin"
CALLS="$t/calls"
export T715_TEST_CALLS="$CALLS"

stub() { # stub NAME
    printf '#!/bin/sh\nprintf "%%s:%%s\\n" "%s" "$*" >> "$T715_TEST_CALLS"\nexit 0\n' "$1" > "$t/bin/$1"
    chmod +x "$t/bin/$1"
}
stub xdg-terminal-exec
stub foot
stub notify-send
printf '#!/bin/sh\nprintf "sudo:%%s\\n" "$*" >> "$T715_TEST_CALLS"\nexec "$@"\n' > "$t/bin/sudo"
chmod +x "$t/bin/sudo"
printf '#!/bin/sh\nprintf "setup:%%s\\n" "$*" >> "$T715_TEST_CALLS"\nexit "${T715_TEST_SETUP_RC:-0}"\n' > "$t/setup"
chmod +x "$t/setup"

reset() {
    rm -rf "$t/wd" "$t/elsewhere" "$t/bin-notify" "$t/bin-hook" "$t/bin-empty"
    mkdir -p "$t/wd" "$t/bin-empty"
    : > "$CALLS"
    : > "$t/out"
    : > "$t/err"
    RUN_ENV=()
    SETUP_RC=0
    TERMINAL_HOOK=xdg-terminal-exec
    FOOT_HOOK=foot
    SUDO_HOOK=
    NOTIFY_HOOK=
}

# The environment of a run, in the array RUN_ENV (as arguments for `env`;
# an array, so a path with a space in it survives).  The launcher names are
# hooks too; SUDO_HOOK and NOTIFY_HOOK, when set, replace `sudo` and
# `notify-send` by name (the script's own T715_ANDROID_FIRSTRUN_SUDO and
# T715_ANDROID_FIRSTRUN_NOTIFY), which is how those two are exercised.
set_run_env() { # set_run_env LAUNCHER-DIR
    RUN_ENV=(
        "PATH=$1:/usr/bin:/bin" "HOME=$t"
        "T715_ANDROID_CFG=$t/wd/waydroid.cfg"
        "T715_ANDROID_FIRSTRUN_SETUP=$t/setup"
        "T715_TEST_CALLS=$CALLS"
        "T715_TEST_SETUP_RC=$SETUP_RC"
        "T715_ANDROID_FIRSTRUN_TERMINAL=$TERMINAL_HOOK"
        "T715_ANDROID_FIRSTRUN_FOOT=$FOOT_HOOK"
    )
    [ -z "$SUDO_HOOK" ] || RUN_ENV+=("T715_ANDROID_FIRSTRUN_SUDO=$SUDO_HOOK")
    [ -z "$NOTIFY_HOOK" ] || RUN_ENV+=("T715_ANDROID_FIRSTRUN_NOTIFY=$NOTIFY_HOOK")
}

# run_no_tty: stdin is /dev/null, never a terminal (an app entry's case).
run_no_tty() { # run_no_tty LAUNCHER-DIR
    RC=0
    set_run_env "$1"
    env "${RUN_ENV[@]}" \
        "$FR" < /dev/null > "$t/out" 2> "$t/err" || RC=$?
}

# run_tty ANSWER [LAUNCHER-DIR]: run the script under a pseudo-terminal,
# type ANSWER at the question and Enter at "Press Enter to close" (once it
# is on the terminal), as a person would.  The terminal's output goes to
# $t/out, and the exit code follows it as a last line "RC=n".  The script's
# environment (set_run_env, with $t/bin first on the PATH unless another
# directory is given) follows the script's path on python's command line.
run_tty() {
    set_run_env "${2:-$t/bin}"
    python3 - "$FR" "$t" "${#RUN_ENV[@]}" "${RUN_ENV[@]}" "$1" <<'PY' > "$t/out"
import os, pty, select, sys, time

script, t, nenv = sys.argv[1], sys.argv[2], int(sys.argv[3])
env = {}
for item in sys.argv[4:4 + nenv]:
    k, v = item.split("=", 1)
    env[k] = v
answer = sys.argv[4 + nenv]
pid, fd = pty.fork()
if pid == 0:
    os.execve(script, [script], env)
out = bytearray()
answered = False
closed = False
deadline = time.monotonic() + 30
while True:
    if time.monotonic() > deadline:
        os.kill(pid, 9)
        sys.stderr.write("run_tty: timed out\n")
        break
    r, _, _ = select.select([fd], [], [], 0.1)
    if r:
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        out += chunk
    if not answered and b"With Google Play? [y/N] " in out:
        os.write(fd, (answer + "\n").encode())
        answered = True
    elif answered and not closed and b"Press Enter to close" in out:
        os.write(fd, b"\n")
        closed = True
_, status = os.waitpid(pid, 0)
sys.stdout.write(out.decode("utf-8", "replace").replace("\r\n", "\n"))
sys.stdout.write("\nRC=%d\n" % os.waitstatus_to_exitcode(status))
PY
    # The exit code travels on the last line of $t/out (a negative one means
    # the child was killed: the run timed out).
    RC=$(sed -n '$p' "$t/out")
    RC=${RC#RC=}
    case "$RC" in
        '' | *[!0-9]*) fail "run_tty did not end with an exit code (got '$RC')" ;;
    esac
    sed -i.bak '$d' "$t/out" && rm -f "$t/out.bak"
}

# run_tty_holding: type "y", then wait a second without typing more; prints
# whether the script is still running at that point (then it is killed).
run_tty_holding() {
    set_run_env "$t/bin"
    python3 - "$FR" "$t" "${#RUN_ENV[@]}" "${RUN_ENV[@]}" <<'PY' > "$t/out"
import os, pty, select, sys, time

script, t, nenv = sys.argv[1], sys.argv[2], int(sys.argv[3])
env = {}
for item in sys.argv[4:4 + nenv]:
    k, v = item.split("=", 1)
    env[k] = v
pid, fd = pty.fork()
if pid == 0:
    os.execve(script, [script], env)
deadline = time.monotonic() + 10
typed = False
out = bytearray()
while time.monotonic() < deadline:
    r, _, _ = select.select([fd], [], [], 0.1)
    if r:
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        out += chunk
    # Type once the question is on the terminal.
    if not typed and b"With Google Play?" in out:
        os.write(fd, b"y\n")
        typed = True
        typed_at = time.monotonic()
    if typed and time.monotonic() - typed_at > 1.0:
        break
# One question to waitpid, and its answer kept: a second call would find
# the child already reaped.
reaped, status = os.waitpid(pid, os.WNOHANG)
alive = reaped == 0
if alive:
    os.kill(pid, 9)
    os.waitpid(pid, 0)
sys.stdout.write(out.decode("utf-8", "replace").replace("\r\n", "\n"))
sys.stdout.write("\nSTILL_RUNNING=%s\n" % ("yes" if alive else "no"))
PY
}

# --- (a) waydroid.cfg exists: already set up -------------------------------------
reset
: > "$t/wd/waydroid.cfg"
run_no_tty "$t/bin"
[ "$RC" = 0 ] || fail "(a) with waydroid.cfg exits 0 (got $RC)"
grep -q 'already set up' "$t/out" || fail "(a) says Android is already set up (got: $(cat "$t/out"))"
[ "$(wc -l < "$t/out" | tr -d ' ')" = 1 ] || fail "(a) prints one line"
[ ! -s "$t/err" ] || fail "(a) writes nothing to stderr"
[ ! -s "$CALLS" ] || fail "(a) nothing is run (got: $(cat "$CALLS"))"
echo "ok - already set up: one line, exit 0, nothing run"

# --- (b) in a terminal: the answer picks --gapps or not ---------------------------
reset
SETUP_RC=0
run_tty y
[ "$RC" = 0 ] || fail "(b1) answer y exits 0 (got $RC)"
[ "$(cat "$CALLS")" = "sudo:$t/setup all --gapps
setup:all --gapps" ] || fail "(b1) answer y runs the set-up with --gapps (got: $(cat "$CALLS"))"
grep -q '^Android is set up. Start it from the Android tile in the quick settings\.$' "$t/out" \
    || fail "(b1) prints the success line (got: $(cat "$t/out"))"
grep -q 'With Google Play? \[y/N\]' "$t/out" || fail "(b1) prints the question"
grep -q 'about 1.1 GB' "$t/out" || fail "(b1) prints the download size without Google Play (got: $(cat "$t/out"))"
grep -q 'about 1.3 GB with Google Play' "$t/out" || fail "(b1) prints the download size with Google Play (got: $(cat "$t/out"))"
grep -q 'sudo asks for your PIN' "$t/out" || fail "(b1) says sudo asks for the PIN"
grep -q '^Android is not set up yet\.$' "$t/out" || fail "(b1) says Android is not set up yet"
grep -q 'Press Enter to close' "$t/out" || fail "(b1) prints 'Press Enter to close'"

reset
SETUP_RC=0
run_tty n
[ "$RC" = 0 ] || fail "(b2) answer n exits 0 (got $RC)"
[ "$(cat "$CALLS")" = "sudo:$t/setup all
setup:all" ] || fail "(b2) answer n runs the set-up without --gapps (got: $(cat "$CALLS"))"

reset
SETUP_RC=0
run_tty ""
[ "$RC" = 0 ] || fail "(b3) an empty answer exits 0 (got $RC)"
[ "$(cat "$CALLS")" = "sudo:$t/setup all
setup:all" ] || fail "(b3) an empty answer runs the set-up without --gapps (got: $(cat "$CALLS"))"

# "Press Enter" waits: a second after the answer, the set-up has run and
# the script is still there, waiting.
reset
SETUP_RC=0
run_tty_holding
grep -q 'STILL_RUNNING=yes' "$t/out" || fail "(b4) 'Press Enter' does not wait (got: $(tail -n 1 "$t/out"))"
[ "$(cat "$CALLS")" = "sudo:$t/setup all --gapps
setup:all --gapps" ] || fail "(b4) the set-up ran before the wait (got: $(cat "$CALLS"))"
grep -q 'Press Enter to close' "$t/out" || fail "(b4) prints 'Press Enter to close'"
echo "ok - in a terminal: y gives --gapps, n and an empty answer give none, 'Press Enter' waits"

# --- (c) the set-up fails: exit code shown, non-zero exit ------------------------
reset
SETUP_RC=3
run_tty y
[ "$RC" = 3 ] || fail "(c) the set-up's exit code is the script's (got $RC)"
grep -q 'The set-up failed (exit code 3)\.' "$t/out" || fail "(c) prints the exit code (got: $(cat "$t/out"))"
! grep -q 'Android is set up\.' "$t/out" || fail "(c) does not claim success"
grep -q 'Nothing else was changed; run it again, or see section 9 of the install guide\.' "$t/out" \
    || fail "(c) points at section 9 of the install guide (got: $(cat "$t/out"))"
grep -q 'Press Enter to close' "$t/out" || fail "(c) still waits for Enter"
echo "ok - set-up failing: exit code shown, non-zero exit, points at the guide, still waits for Enter"

# --- (d) no terminal: starts itself again in one ---------------------------------
reset
run_no_tty "$t/bin"
[ "$RC" = 0 ] || fail "(d1) without a terminal and with xdg-terminal-exec exits 0 (got $RC)"
[ "$(cat "$CALLS")" = "xdg-terminal-exec:$FR" ] || fail "(d1) xdg-terminal-exec gets the script's own path (got: $(cat "$CALLS"))"
[ ! -s "$t/out" ] && [ ! -s "$t/err" ] || fail "(d1) nothing on stdout or stderr (out: $(cat "$t/out") err: $(cat "$t/err"))"
[ ! -e "$t/wd/waydroid.cfg" ] || fail "(d1) writes nothing"

reset
TERMINAL_HOOK=no-such-xdg-terminal-exec
run_no_tty "$t/bin"
[ "$RC" = 0 ] || fail "(d2) without xdg-terminal-exec, foot -e is used (got $RC)"
[ "$(cat "$CALLS")" = "foot:-e $FR" ] || fail "(d2) foot gets -e and the script's own path (got: $(cat "$CALLS"))"
[ ! -s "$t/err" ] || fail "(d2) foot's case writes nothing to stderr"

# Started by a relative path: the new terminal opens in its own directory,
# so the path it is given must be absolute and runnable from elsewhere.
reset
mkdir -p "$t/elsewhere/bin"
cp "$FR" "$t/elsewhere/bin/t715-android-firstrun"
( cd "$t/elsewhere" && env PATH="$t/bin:/usr/bin:/bin" HOME="$t" \
    T715_ANDROID_CFG="$t/wd/waydroid.cfg" \
    T715_ANDROID_FIRSTRUN_SETUP="$t/setup" \
    T715_TEST_CALLS="$CALLS" \
    ./bin/t715-android-firstrun < /dev/null > "$t/out" 2> "$t/err" ) || fail "(d3) started by a relative path exited nonzero"
got=$(cat "$CALLS")
case $got in
    "xdg-terminal-exec:/"*) ;;
    *) fail "(d3) the launcher does not get an absolute path (got: $got)" ;;
esac
( cd / && [ -x "${got#xdg-terminal-exec:}" ] ) || fail "(d3) the path given to the launcher does not run from another directory (got: $got)"
[ "${got#xdg-terminal-exec:}" != "$FR" ] || fail "(d3) the path is the copy started here, not the suite's own script"

echo "ok - no terminal: starts itself again through xdg-terminal-exec, or foot -e; a relative start gives an absolute path"

# --- (e) no terminal, no launcher: notify-send, exit 1 ----------------------------
reset
# notify-send is the only stand-in on the PATH, in its own directory.
mkdir -p "$t/bin-notify"
cp "$t/bin/notify-send" "$t/bin-notify/"
run_no_tty "$t/bin-notify"
[ "$RC" = 1 ] || fail "(e) without a launcher exits 1 (got $RC)"
[ "$(cat "$CALLS")" = "notify-send:Android is not set up. Run in a terminal: sudo t715-android-setup all" ] \
    || fail "(e) notify-send gets the command (got: $(cat "$CALLS"))"
grep -q 'no terminal to run the set-up in' "$t/err" || fail "(e) stderr says why"
grep -q 'Run in a terminal: sudo t715-android-setup all' "$t/err" || fail "(e) stderr names the command"
[ ! -s "$t/out" ] || fail "(e) writes nothing to stdout"
[ ! -e "$t/wd/waydroid.cfg" ] || fail "(e) writes nothing"
echo "ok - no terminal, no launcher: notify-send names the command, exit 1"

# --- (f) the sudo and notify-send hooks, by environment variable -------------------
# (Above they are replaced through PATH; here each is a program of another
# name, on a PATH that has no sudo and no notify-send: only the hook can
# find it.)  reset removes their directory, so each case makes them again.
mk_hook_bins() {
    mkdir -p "$t/bin-hook"
    printf '#!/bin/sh\nprintf "elsewhere-sudo:%%s\\n" "$*" >> "$T715_TEST_CALLS"\nexec "$@"\n' > "$t/bin-hook/elsewhere-sudo"
    printf '#!/bin/sh\nprintf "elsewhere-notify:%%s\\n" "$*" >> "$T715_TEST_CALLS"\n' > "$t/bin-hook/elsewhere-notify"
    chmod +x "$t/bin-hook/"*
    [ -e "$t/bin-hook/sudo" ] || [ -e "$t/bin-hook/notify-send" ] && return 1
    return 0
}

reset
mk_hook_bins || fail "(f) the hook directory must hold neither a sudo nor a notify-send"
SUDO_HOOK="$t/bin-hook/elsewhere-sudo"
SETUP_RC=0
run_tty y "$t/bin-hook"
[ "$RC" = 0 ] || fail "(f1) the run through the sudo hook did not end well (got $RC: $(cat "$t/out"))"
[ "$(cat "$CALLS")" = "elsewhere-sudo:$t/setup all --gapps
setup:all --gapps" ] || fail "(f1) T715_ANDROID_FIRSTRUN_SUDO names the program that runs the set-up (got: $(cat "$CALLS"))"
grep -q 'Android is set up\.' "$t/out" || fail "(f1) the set-up ran through the hooked sudo"

reset
mk_hook_bins || fail "(f) the hook directory must hold neither a sudo nor a notify-send"
NOTIFY_HOOK="$t/bin-hook/elsewhere-notify"
run_no_tty "$t/bin-empty"
[ "$RC" = 1 ] || fail "(f2) without a launcher exits 1 (got $RC)"
[ "$(cat "$CALLS")" = "elsewhere-notify:Android is not set up. Run in a terminal: sudo t715-android-setup all" ] \
    || fail "(f2) T715_ANDROID_FIRSTRUN_NOTIFY names the program that is told (got: $(cat "$CALLS"))"
echo "ok - hooks: T715_ANDROID_FIRSTRUN_SUDO runs the set-up, T715_ANDROID_FIRSTRUN_NOTIFY gets the message"

echo "PASS"
