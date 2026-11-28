#!/usr/bin/env bash
# tests/run.sh — off-device verification suite for tools/t715-arm64-health

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
HEALTH="${REPO_ROOT}/tools/t715-arm64-health"
GOOD="${SCRIPT_DIR}/fixtures/good"
BAD="${SCRIPT_DIR}/fixtures/bad"

# git keeps no empty directory: these five entries of each fixture are directories with nothing
# inside, and the tool reads their presence. They are put back before the first run.
for fixture in "$GOOD" "$BAD"; do
    mkdir -p "$fixture/sys/block/mmcblk1" "$fixture/sys/class/bluetooth/hci0" "$fixture/sys/fs/pstore"
    mkdir -p "$fixture/sys/bus/pci/drivers/brcmfmac/0000:01:00.0"
    mkdir -p "$fixture/sys/bus/platform/drivers/panfrost/14ac0000.gpu"
done

FAILURES=0

fail() {
    printf 'TEST FAIL: %s\n' "$*" >&2
    FAILURES=$((FAILURES + 1))
}

pass() {
    printf 'TEST PASS: %s\n' "$*"
}

run_health() {
    local root="$1"
    shift
    T715_ROOT="$root" T715_BIN="${root}/bin" bash "$HEALTH" "$@"
}

# 1. Good fixture (text mode)
good_out="$(run_health "$GOOD")"
good_rc=$?
if [ "$good_rc" -ne 0 ]; then
    fail "good fixture exited $good_rc (expected 0)"
    printf '%s\n' "$good_out" >&2
else
    pass "good fixture exited 0"
fi

if printf '%s\n' "$good_out" | grep -q '^FAIL '; then
    fail "good fixture produced FAIL line(s)"
    printf '%s\n' "$good_out" | grep '^FAIL ' >&2
else
    pass "good fixture produced no FAIL lines"
fi

if printf '%s\n' "$good_out" | grep -q '^SUMMARY pass=24 warn=0 fail=0$'; then
    pass "good fixture summary is pass=24 warn=0 fail=0"
else
    fail "good fixture unexpected summary: $(printf '%s\n' "$good_out" | tail -n 1)"
fi

if printf '%s\n' "$good_out" | grep -qiE 'serialno|GOODSECRET123|Kernel command line'; then
    fail "good fixture leaked serialno or Kernel command line"
else
    pass "good fixture did not leak serialno or Kernel command line"
fi

# The good fixture's atlas0 has a passive trip without a map (as stage 1 leaves atlas' 81 C one):
# allowed while another passive trip of the zone throttles, and named.
if printf '%s\n' "$good_out" | grep -q '^PASS thermal: .*atlas0-thermal passive trip(s) 2 without a map'; then
    pass "good fixture: an unbound passive trip next to a bound one is a PASS, and named"
else
    fail "good fixture: the unbound passive trip of atlas0 is not a named PASS"
    printf '%s\n' "$good_out" | grep ' thermal: ' >&2 || true
fi

# The good fixture's dmesg carries the guard's reference lines: asv is a PASS that shortens the
# decoded line, and cpufreq/thermal stay on their normal path.
if printf '%s\n' "$good_out" | grep -q '^PASS asv: reference values (table version 8, groups fused: a57 1/1/1, a53 1/1/1, g3d 1/1/1; locks 0/0/0; ema 3/3; fused body bias 0, a57 limit 0)$'; then
    pass "good fixture: asv PASS with the decoded line shortened"
else
    fail "good fixture: asv is not the expected reference PASS"
    printf '%s\n' "$good_out" | grep ' asv: ' >&2 || true
fi

# 2. Bad fixture (text mode)
bad_out="$(run_health "$BAD")"
bad_rc=$?
if [ "$bad_rc" -ne 1 ]; then
    fail "bad fixture exited $bad_rc (expected 1)"
else
    pass "bad fixture exited 1"
fi

for chk in cpus cpufreq thermal systemd kernel-log; do
    if printf '%s\n' "$bad_out" | grep -q "^FAIL ${chk}: "; then
        pass "bad fixture reported FAIL for ${chk}"
    else
        fail "bad fixture did not report FAIL for ${chk}"
        printf '%s\n' "$bad_out" | grep " ${chk}: " >&2 || true
    fi
done

# The bad fixture's dmesg has no guard line: the new check adds one WARN (asv), the other
# checks are unchanged because ASV_STATE stays empty.
if printf '%s\n' "$bad_out" | grep -q '^WARN asv: no ASV guard line in'; then
    pass "bad fixture reported WARN for asv (no guard line)"
else
    fail "bad fixture did not report WARN for asv"
    printf '%s\n' "$bad_out" | grep ' asv: ' >&2 || true
fi

if printf '%s\n' "$bad_out" | grep -Eq '^(WARN|FAIL) wifi: '; then
    pass "bad fixture reported WARN/FAIL for wifi"
else
    fail "bad fixture did not report WARN/FAIL for wifi"
fi

if printf '%s\n' "$bad_out" | grep -q '^WARN kboot-mark: .*t715\.kbootmark=0'; then
    pass "bad fixture reported t715.kbootmark=0 reason on kboot-mark"
else
    fail "bad fixture did not report t715.kbootmark=0 on kboot-mark"
fi

if printf '%s\n' "$bad_out" | grep -qE 'serialno|XYZ'; then
    fail "bad fixture leaked serialno or XYZ in text output"
else
    pass "bad fixture never printed serialno or XYZ in text output"
fi

# 3. --json output (good and bad fixtures)
good_json="$(run_health "$GOOD" --json)"
good_json_rc=$?
if [ "$good_json_rc" -ne 0 ]; then
    fail "good fixture --json exited $good_json_rc (expected 0)"
else
    pass "good fixture --json exited 0"
fi

bad_json="$(run_health "$BAD" --json)"
bad_json_rc=$?
if [ "$bad_json_rc" -ne 1 ]; then
    fail "bad fixture --json exited $bad_json_rc (expected 1)"
else
    pass "bad fixture --json exited 1"
fi

if printf '%s\n' "$bad_json" | grep -qE 'serialno|XYZ'; then
    fail "bad fixture leaked serialno or XYZ in --json output"
else
    pass "bad fixture never printed serialno or XYZ in --json output"
fi

if command -v python3 >/dev/null 2>&1; then
    if printf '%s\n' "$good_json" | python3 -m json.tool >/dev/null 2>&1; then
        pass "good fixture --json is valid JSON"
    else
        fail "good fixture --json is invalid JSON"
    fi
    if printf '%s\n' "$bad_json" | python3 -m json.tool >/dev/null 2>&1; then
        pass "bad fixture --json is valid JSON"
    else
        fail "bad fixture --json is invalid JSON"
    fi
else
    printf 'SKIP: python3 not found; skipping JSON syntax validation\n'
fi

# 4. --only cpus,battery
only_out="$(run_health "$GOOD" --only cpus,battery)"
only_rc=$?
only_lines="$(printf '%s\n' "$only_out" | wc -l | awk '{print $1}')"
only_check_names="$(printf '%s\n' "$only_out" | awk '/^(PASS|WARN|FAIL) / { sub(/:$/, "", $2); print $2 }' | tr '\n' ',' | sed 's/,$//')"

if [ "$only_rc" -ne 0 ]; then
    fail "--only cpus,battery exited $only_rc (expected 0)"
elif [ "$only_lines" -ne 3 ]; then
    fail "--only cpus,battery printed ${only_lines} lines (expected 3)"
    printf '%s\n' "$only_out" >&2
elif [ "$only_check_names" != "cpus,battery" ]; then
    fail "--only cpus,battery ran '${only_check_names}' (expected 'cpus,battery')"
elif ! printf '%s\n' "$only_out" | grep -q '^SUMMARY pass=2 warn=0 fail=0$'; then
    fail "--only cpus,battery unexpected summary: $(printf '%s\n' "$only_out" | tail -n 1)"
else
    pass "--only cpus,battery printed exactly cpus, battery, and SUMMARY"
fi

# 5. ASV safe mode: the safe fixture is built from good at run time (no second copy in git):
# no cpufreq/policy*, no cdev* symlinks in the thermal zones (the guard took the cooling
# devices away), and a dmesg stub with the safe mode lines.
# The ring buffer has dropped the guard's lines (an hour or two of uptime): the journal has them.
ROT="$(mktemp -d "${TMPDIR:-/tmp}/t715-health-rot.XXXXXX")"
cp -R "$GOOD/." "$ROT/"
printf '#!/usr/bin/env bash\necho "[ 9000.000000] usb 1-1: new device"\n' > "$ROT/bin/dmesg"
printf '#!/usr/bin/env bash\ncat <<JEOF\nexynos5433-asv: table version 8, groups fused: a57 1/1/1, a53 1/1/1, g3d 1/1/1; locks 0/0/0; ema 3/3; fused body bias 0, a57 limit 0\nexynos5433-asv: reference values\nKBOOT: up\nJEOF\n' > "$ROT/bin/journalctl"
chmod +x "$ROT/bin/dmesg" "$ROT/bin/journalctl"
rot_out="$(run_health "$ROT" --only asv)"
rm -rf "$ROT"
if printf '%s\n' "$rot_out" | grep -q '^PASS asv: reference values (table version 8,'; then
    pass "guard lines only in the journal (ring buffer rotated): asv PASS"
else
    fail "guard lines only in the journal: asv is not PASS"
    printf '%s\n' "$rot_out" >&2
fi

SAFE="$(mktemp -d "${TMPDIR:-/tmp}/t715-health-safe.XXXXXX")"
trap 'rm -rf "$SAFE"' EXIT
cp -R "$GOOD/." "$SAFE/"
rm -rf "$SAFE/sys/devices/system/cpu/cpufreq/policy0" "$SAFE/sys/devices/system/cpu/cpufreq/policy4"
rm -f "$SAFE"/sys/class/thermal/thermal_zone*/cdev[0-9]* "$SAFE"/sys/class/thermal/cooling_device*/type
cat > "$SAFE/bin/dmesg" <<'SEOF'
#!/usr/bin/env bash
cat <<DEOF
[    0.000000] Booting Linux on physical CPU 0x0000000000
[    0.000000] Kernel command line: console=ttySAC1 panic=5 oops=panic androidboot.serialno=GOODSECRET123
[    0.512345] exynos5433-asv: safe mode (another chip)
[    0.512346] exynos5433-asv: took the voltage table from 8 CPU node(s) and 1 GPU node(s)
[    0.512347] exynos5433-asv: nothing scales: the clusters stay at the bootloader's clock and voltage
[    0.512348] exynos5433-g3d-abb 105c0000.system-controller:gpu-abb: safe mode: BB_CON4 stays as the bootloader left it
[    0.512349] exynos5433-atlas-asv 11810000.atlas-asv: safe mode: the A57 keeps the bootloader's body bias and EMA
[    5.123456] KBOOT: up
DEOF
SEOF
chmod +x "$SAFE/bin/dmesg"

safe_out="$(run_health "$SAFE")"
safe_rc=$?
if [ "$safe_rc" -ne 0 ]; then
    fail "safe fixture exited $safe_rc (expected 0)"
    printf '%s\n' "$safe_out" >&2
else
    pass "safe fixture exited 0"
fi

if printf '%s\n' "$safe_out" | grep -q '^FAIL '; then
    fail "safe fixture produced FAIL line(s)"
    printf '%s\n' "$safe_out" | grep '^FAIL ' >&2
else
    pass "safe fixture produced no FAIL lines"
fi

if printf '%s\n' "$safe_out" | grep -q '^SUMMARY pass=21 warn=3 fail=0$'; then
    pass "safe fixture summary is pass=21 warn=3 fail=0"
else
    fail "safe fixture unexpected summary: $(printf '%s\n' "$safe_out" | tail -n 1)"
fi

if printf '%s\n' "$safe_out" | grep -q '^WARN asv: safe mode (another chip): no CPU or GPU frequency scaling on purpose; this chip is not the board.s reference chip, or exynos5433_asv.safe=1$'; then
    pass "safe fixture: asv WARN naming safe mode and the reason"
else
    fail "safe fixture: asv is not the expected safe mode WARN"
    printf '%s\n' "$safe_out" | grep ' asv: ' >&2 || true
fi

if printf '%s\n' "$safe_out" | grep -q '^WARN cpufreq: safe mode: no cpufreq policy'; then
    pass "safe fixture: cpufreq WARN naming safe mode"
else
    fail "safe fixture: cpufreq is not the expected safe mode WARN"
    printf '%s\n' "$safe_out" | grep ' cpufreq: ' >&2 || true
fi

if printf '%s\n' "$safe_out" | grep -q '^WARN thermal: .*safe mode: no passive trip bound to cpufreq-cpu\*'; then
    pass "safe fixture: thermal WARN naming safe mode"
else
    fail "safe fixture: thermal is not the expected safe mode WARN"
    printf '%s\n' "$safe_out" | grep ' thermal: ' >&2 || true
fi

# 5a. Safe mode with a policy present: cpufreq FAIL.
mkdir -p "$SAFE/sys/devices/system/cpu/cpufreq/policy0"
printf '0 1 2 3\n' > "$SAFE/sys/devices/system/cpu/cpufreq/policy0/related_cpus"
policy_out="$(run_health "$SAFE" --only asv,cpufreq,thermal)"
if printf '%s\n' "$policy_out" | grep -q '^FAIL cpufreq: safe mode, but cpufreq has policy0: the guard did not take the table away'; then
    pass "safe mode with a policy present: cpufreq FAIL"
else
    fail "safe mode with a policy present did not FAIL cpufreq"
    printf '%s\n' "$policy_out" | grep ' cpufreq: ' >&2 || true
fi
rm -rf "$SAFE/sys/devices/system/cpu/cpufreq/policy0"

# 5b. Safe mode with a zone without a critical trip: thermal FAIL.
mv "$SAFE/sys/class/thermal/thermal_zone1/trip_point_1_type" \
   "$SAFE/sys/class/thermal/thermal_zone1/trip_point_1_type.bak"
printf 'passive\n' > "$SAFE/sys/class/thermal/thermal_zone1/trip_point_1_type"
thermal_out="$(run_health "$SAFE" --only asv,cpufreq,thermal)"
if printf '%s\n' "$thermal_out" | grep -q '^FAIL thermal: .*atlas1-thermal safe mode, but no critical trip'; then
    pass "safe mode with a zone without a critical trip: thermal FAIL"
else
    fail "safe mode without a critical trip did not FAIL thermal"
    printf '%s\n' "$thermal_out" | grep ' thermal: ' >&2 || true
fi
rm -f "$SAFE/sys/class/thermal/thermal_zone1/trip_point_1_type"
mv "$SAFE/sys/class/thermal/thermal_zone1/trip_point_1_type.bak" \
   "$SAFE/sys/class/thermal/thermal_zone1/trip_point_1_type"

# 5c. SAFE MODE INCOMPLETE: asv FAIL.
mv "$SAFE/bin/dmesg" "$SAFE/bin/dmesg.bak"
sed 's/safe mode (another chip)/SAFE MODE INCOMPLETE: 1 node(s) keep a voltage table; safe mode (another chip)/' \
    "$SAFE/bin/dmesg.bak" > "$SAFE/bin/dmesg"
chmod +x "$SAFE/bin/dmesg"
incomplete_out="$(run_health "$SAFE" --only asv,cpufreq,thermal)"
if printf '%s\n' "$incomplete_out" | grep -q '^FAIL asv: SAFE MODE INCOMPLETE'; then
    pass "SAFE MODE INCOMPLETE: asv FAIL"
else
    fail "SAFE MODE INCOMPLETE did not FAIL asv"
    printf '%s\n' "$incomplete_out" | grep ' asv: ' >&2 || true
fi

# 5d. No guard line: asv WARN (already covered by the bad fixture, but assert it here too
# through --only, on a root whose cpufreq/thermal are healthy otherwise).
rm -f "$SAFE/bin/dmesg"
cp "$SAFE/bin/dmesg.bak" "$SAFE/bin/dmesg.ok"
printf '#!/usr/bin/env bash\ncat <<DEOF\n[    5.123456] KBOOT: up\nDEOF\n' > "$SAFE/bin/dmesg"
chmod +x "$SAFE/bin/dmesg"
noguard_out="$(run_health "$SAFE" --only asv,cpufreq,thermal)"
if printf '%s\n' "$noguard_out" | grep -q '^WARN asv: no ASV guard line in'; then
    pass "no guard line: asv WARN"
else
    fail "no guard line did not WARN asv"
    printf '%s\n' "$noguard_out" | grep ' asv: ' >&2 || true
fi
# and cpufreq/thermal fall back to their normal path: the missing policies FAIL again.
if printf '%s\n' "$noguard_out" | grep -q '^FAIL cpufreq: .*policy0 missing'; then
    pass "no guard line: cpufreq back to FAIL on missing policies"
else
    fail "no guard line: cpufreq did not keep its normal FAIL on missing policies"
    printf '%s\n' "$noguard_out" | grep ' cpufreq: ' >&2 || true
fi
rm -f "$SAFE/bin/dmesg" "$SAFE/bin/dmesg.bak" "$SAFE/bin/dmesg.ok"

# 6. Missing external tool handled with WARN (no crash)
missing_out="$(T715_ROOT="$GOOD" T715_BIN="${GOOD}/bin" T715_CMD_DMESG="nonexistent-dmesg-bin" bash "$HEALTH" --only kernel-log)"
missing_rc=$?
if [ "$missing_rc" -ne 0 ]; then
    fail "missing dmesg exited $missing_rc (expected 0 with WARN)"
elif ! printf '%s\n' "$missing_out" | grep -q '^WARN kernel-log: .*missing'; then
    fail "missing dmesg did not emit WARN missing: ${missing_out}"
else
    pass "missing tool emits WARN instead of crashing"
fi

if [ "$FAILURES" -gt 0 ]; then
    printf 'TESTS FAILED (%d failure(s))\n' "$FAILURES" >&2
    exit 1
fi

printf 'ALL TESTS PASSED\n'
exit 0
