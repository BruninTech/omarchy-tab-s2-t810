#!/usr/bin/env python3
# test_t715_autobrightness.py — off-device tests for the 64-bit image's
# t715-autobrightness (arm64/rootfs/overlay/usr/local/bin/t715-autobrightness,
# its unit, the tile's switch unit t715-autobrightness@.service and polkit
# rule, /etc/t715/autobrightness.conf; arm64/docs/AUTOBRIGHTNESS.md).
#
# The daemon is imported from the overlay and driven against a fake sysfs
# tree in a temporary directory (T715_AB_SYS): the sensor is an
# iio:deviceN named cm36652 with in_illuminance_raw/scale, the backlight a
# directory under sys/class/backlight with brightness/max_brightness and
# optionally bl_power.  The daemon's writes are recorded by subclassing
# Controller, and its clock is the now passed to poll(), so a scenario
# drives time without waiting.  The whole-script paths (no sensor, status)
# run as a subprocess with T715_AB_SYS/T715_AB_CONFIG pointed at the fake
# tree.
#
# Usage: python3 -m unittest (from this directory), or arm64/tests/autobrightness/run.sh

import importlib.machinery
import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ARM64 = os.path.dirname(os.path.dirname(HERE))
SCRIPT = os.path.join(ARM64, "rootfs/overlay/usr/local/bin/t715-autobrightness")
UNIT = os.path.join(ARM64, "rootfs/overlay/etc/systemd/system/t715-autobrightness.service")
CONF = os.path.join(ARM64, "rootfs/overlay/etc/t715/autobrightness.conf")

# the script has no .py extension: load it with an explicit SourceFileLoader
_loader = importlib.machinery.SourceFileLoader("t715_autobrightness", SCRIPT)
spec = importlib.util.spec_from_loader("t715_autobrightness", _loader)
ab = importlib.util.module_from_spec(spec)
_loader.exec_module(ab)

# The default curve's target at 200 lux (a curve point), from the daemon itself, so that a retune of
# DEFAULT_CURVE does not need the tests rewritten.
T200 = ab.target_units(dict(ab.DEFAULTS, curve=ab.parse_curve(ab.DEFAULT_CURVE, lambda m: None, "test")), 200.0, 255)


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


class FakeSys:
    """A fake sysfs root: one cm36652 sensor and one backlight device."""

    def __init__(self, root, sensor=True, sensor_name="cm36652",
                 raw=100, scale=0.01, bl_name="s6e3ha2_tabs2",
                 brightness=128, max_brightness=255, bl_power=None):
        self.root = root
        self.sys = os.path.join(root, "sys")
        if sensor:
            dev = os.path.join(self.sys, "bus/iio/devices/iio:device0")
            write(os.path.join(dev, "name"), sensor_name + "\n")
            write(os.path.join(dev, "in_illuminance_raw"), "%d\n" % raw)
            write(os.path.join(dev, "in_illuminance_scale"), "%s\n" % scale)
            self.sensor = dev
        else:
            self.sensor = None
        self.bl = os.path.join(self.sys, "class/backlight", bl_name)
        write(os.path.join(self.bl, "brightness"), "%d\n" % brightness)
        write(os.path.join(self.bl, "max_brightness"), "%d\n" % max_brightness)
        if bl_power is not None:
            write(os.path.join(self.bl, "bl_power"), "%d\n" % bl_power)

    def set_lux(self, lux):
        write(os.path.join(self.sensor, "in_illuminance_raw"), "%d\n" % int(lux * 100))
        write(os.path.join(self.sensor, "in_illuminance_scale"), "0.01\n")

    def set_brightness(self, value):
        write(os.path.join(self.bl, "brightness"), "%d\n" % value)

    def set_bl_power(self, value):
        write(os.path.join(self.bl, "bl_power"), "%d\n" % value)

    def brightness(self):
        with open(os.path.join(self.bl, "brightness")) as f:
            return int(f.read().strip())

    def path(self, *parts):
        return os.path.join(self.sys, *parts)


class RecordingController(ab.Controller):
    """A Controller whose writes are recorded, not only filed."""

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.writes = []

    def write_brightness(self, value):
        self.writes.append(value)
        super().write_brightness(value)


class TempDirTest(unittest.TestCase):

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="t715-ab-test_")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.logs = []
        self.logf = self.logs.append

    def config(self, **overrides):
        cfg = ab.load_config(os.path.join(self.tmp, "nonexistent.conf"), self.logf)
        cfg.update(overrides)
        return cfg

    def controller(self, fs, **cfg_overrides):
        return RecordingController(self.config(**cfg_overrides), fs.sensor, fs.bl,
                                   logf=self.logf, sleep=lambda s: None)

    def run_script(self, args, fs, extra_env=None):
        conf = os.path.join(self.tmp, "test.conf")
        write(conf, "# empty: the defaults\n")
        env = dict(os.environ)
        env["T715_AB_SYS"] = fs.sys
        env["T715_AB_CONFIG"] = conf
        env.pop("T715_AB_BACKLIGHT", None)
        if extra_env:
            env.update(extra_env)
        return subprocess.run([sys.executable, SCRIPT] + args, env=env,
                              capture_output=True, text=True, timeout=30)


class TestDiscovery(TempDirTest):

    def test_sensor_found_by_name_among_others(self):
        fs = FakeSys(self.tmp, sensor=False)
        other = os.path.join(fs.sys, "bus/iio/devices/iio:device1")
        write(os.path.join(other, "name"), "lsm6ds3\n")
        dev2 = os.path.join(fs.sys, "bus/iio/devices/iio:device2")
        write(os.path.join(dev2, "name"), "cm36652\n")
        write(os.path.join(dev2, "in_illuminance_raw"), "100\n")
        write(os.path.join(dev2, "in_illuminance_scale"), "0.01\n")
        self.assertEqual(ab.find_sensor(fs.sys), dev2)

    def test_no_sensor(self):
        fs = FakeSys(self.tmp, sensor=False)
        self.assertIsNone(ab.find_sensor(fs.sys))

    def test_backlight_is_the_only_entry(self):
        fs = FakeSys(self.tmp)
        self.assertEqual(ab.find_backlight(fs.sys, self.logf), fs.bl)

    def test_backlight_env_override(self):
        fs = FakeSys(self.tmp)
        os.environ["T715_AB_BACKLIGHT"] = fs.bl
        try:
            self.assertEqual(ab.find_backlight(fs.sys, self.logf), fs.bl)
        finally:
            del os.environ["T715_AB_BACKLIGHT"]


class TestCurve(TempDirTest):

    def test_below_and_above_the_curve_ends(self):
        cfg = self.config()
        self.assertEqual(ab.target_units(cfg, 0.0, 255), 26)      # clamped to min 10%
        self.assertEqual(ab.target_units(cfg, 50000.0, 255), 255)  # clamped to max 100%

    def test_curve_points(self):
        cfg = self.config()
        # Each point of the default curve gives its own percent of 255 (clamped to min/max)
        self.assertEqual(ab.target_units(cfg, 200.0, 255), T200)
        for point in ab.DEFAULT_CURVE.split(","):
            lux, pct = (float(x) for x in point.split(":"))
            pct = min(max(pct, cfg["min_percent"]), cfg["max_percent"])
            self.assertEqual(ab.target_units(cfg, lux, 255), max(1, int(round(pct / 100.0 * 255))), point)

    def test_monotonic_in_lux(self):
        cfg = self.config()
        values = [ab.target_units(cfg, lux, 255)
                  for lux in (0, 1, 5, 10, 50, 200, 1000, 5000, 20000, 100000)]
        self.assertEqual(values, sorted(values))


class TestConfig(TempDirTest):

    def test_defaults_when_no_file(self):
        cfg = ab.load_config(os.path.join(self.tmp, "nope.conf"), self.logf)
        self.assertEqual(cfg["min_percent"], ab.DEFAULTS["min_percent"])
        self.assertEqual(cfg["interval"], ab.DEFAULTS["interval"])
        self.assertEqual(cfg["steps"], ab.DEFAULTS["steps"])
        self.assertEqual(cfg["backoff_minutes"], ab.DEFAULTS["backoff_minutes"])
        self.assertTrue(any("not there" in m for m in self.logs))

    def test_bad_values_fall_back_with_a_log_line(self):
        path = os.path.join(self.tmp, "bad.conf")
        with open(path, "w") as f:
            f.write("interval=abc\n"
                    "min_percent=-3\n"
                    "max_percent=999\n"
                    "curve=nonsense\n"
                    "steps=0\n"
                    "smooth_up=2\n"
                    "backoff_minutes=-1\n"
                    "unknown_key=5\n")
        cfg = ab.load_config(path, self.logf)
        self.assertEqual(cfg["interval"], ab.DEFAULTS["interval"])
        self.assertEqual(cfg["min_percent"], ab.DEFAULTS["min_percent"])
        self.assertEqual(cfg["max_percent"], ab.DEFAULTS["max_percent"])
        self.assertEqual(cfg["steps"], ab.DEFAULTS["steps"])
        self.assertEqual(cfg["smooth_up"], ab.DEFAULTS["smooth_up"])
        self.assertEqual(cfg["backoff_minutes"], ab.DEFAULTS["backoff_minutes"])
        self.assertEqual(cfg["curve"], ab.parse_curve(ab.DEFAULT_CURVE, lambda m: None, path))
        for key in ("interval", "min_percent", "max_percent", "curve",
                    "steps", "smooth_up", "backoff_minutes"):
            self.assertTrue(any(key in m and "not valid" in m for m in self.logs),
                            "no log line for %s: %r" % (key, self.logs))
        self.assertTrue(any("unknown key" in m for m in self.logs))

    def test_good_values_are_taken(self):
        path = os.path.join(self.tmp, "good.conf")
        with open(path, "w") as f:
            f.write("# a comment\nmin_percent=20\nmax_percent=80\n"
                    "curve=1:5,100:50,10000:100\ninterval=2.5\nsteps=3\n")
        cfg = ab.load_config(path, self.logf)
        self.assertEqual(cfg["min_percent"], 20.0)
        self.assertEqual(cfg["max_percent"], 80.0)
        self.assertEqual(cfg["interval"], 2.5)
        self.assertEqual(cfg["steps"], 3)
        self.assertEqual(len(cfg["curve"]), 3)
        self.assertEqual(ab.target_units(cfg, 100.0, 255), 128)  # 50% of 255
        self.assertEqual(ab.target_units(cfg, 0.0, 255), 51)      # clamped to 20%
        self.assertEqual(ab.target_units(cfg, 99999.0, 255), 204)  # clamped to 80%

    def test_shipped_conf_parses_to_the_defaults(self):
        cfg = ab.load_config(CONF, self.logf)
        self.assertEqual(cfg["min_percent"], ab.DEFAULTS["min_percent"])
        self.assertEqual(cfg["max_percent"], ab.DEFAULTS["max_percent"])
        self.assertEqual(cfg["interval"], ab.DEFAULTS["interval"])
        self.assertEqual(cfg["curve"], ab.parse_curve(ab.DEFAULT_CURVE, lambda m: None, CONF))
        self.assertEqual(self.logs, [])


class TestRun(TempDirTest):

    def test_no_sensor_exits_0_with_one_log_line(self):
        fs = FakeSys(self.tmp, sensor=False)
        proc = self.run_script(["run"], fs)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        lines = [l for l in proc.stdout.strip().splitlines() if l.strip()]
        self.assertEqual(len(lines), 1, proc.stdout)
        self.assertIn("cm36652", lines[0])

    def test_status(self):
        fs = FakeSys(self.tmp, raw=20000, scale=0.01)  # 200 lux
        proc = self.run_script(["status"], fs)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        out = proc.stdout
        self.assertIn("sensor: ", out)
        self.assertIn("cm36652", out)
        self.assertIn("lux: 200.0", out)
        self.assertIn("target: %d/255" % T200, out)   # 200 lux is a curve point
        self.assertIn("backlight: ", out)
        self.assertIn("brightness 128/255", out)

    def test_status_without_sensor(self):
        fs = FakeSys(self.tmp, sensor=False)
        proc = self.run_script(["status"], fs)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("sensor: none", proc.stdout)
        self.assertIn("target: none", proc.stdout)
        self.assertIn("backlight: ", proc.stdout)

    def test_on_off_root_enables_now_or_session_user_starts_the_polkit_unit(self):
        fs = FakeSys(self.tmp)
        stub = os.path.join(self.tmp, "systemctl")
        calls = os.path.join(self.tmp, "calls")
        with open(stub, "w") as f:
            f.write("#!/bin/sh\necho \"$@\" >> %s\n" % calls)
        os.chmod(stub, 0o755)
        if os.geteuid() != 0:
            # As the session user (the quick-settings tile): through polkit,
            # start the one-shot unit that runs the verb as root.
            proc = self.run_script(["on"], fs, {"T715_AB_SYSTEMCTL": stub})
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertEqual(open(calls).read().strip(),
                             "start t715-autobrightness@on.service")
            proc = self.run_script(["off"], fs, {"T715_AB_SYSTEMCTL": stub})
            self.assertEqual(open(calls).read().strip().splitlines()[-1],
                             "start t715-autobrightness@off.service")
        else:
            proc = self.run_script(["on"], fs, {"T715_AB_SYSTEMCTL": stub})
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertEqual(open(calls).read().strip(),
                             "enable --now t715-autobrightness.service")
            proc = self.run_script(["off"], fs, {"T715_AB_SYSTEMCTL": stub})
            self.assertEqual(open(calls).read().strip().splitlines()[-1],
                             "disable --now t715-autobrightness.service")


class TestDaemon(TempDirTest):

    def test_dark_room_goes_to_the_minimum(self):
        fs = FakeSys(self.tmp, raw=200, scale=0.01)  # 2 lux
        ctl = self.controller(fs)
        ctl.poll(1000.0)
        ctl.poll(1001.0)
        ctl.poll(1002.0)
        self.assertEqual(fs.brightness(), 26)  # 10% of 255
        self.assertGreaterEqual(min(ctl.writes), 1)
        self.assertTrue(all(w <= 128 for w in ctl.writes))

    def test_bright_room_goes_to_the_maximum(self):
        fs = FakeSys(self.tmp, raw=5000000, scale=0.01)  # 50000 lux
        ctl = self.controller(fs)
        ctl.poll(1000.0)
        self.assertEqual(fs.brightness(), 255)  # 100% of 255

    def test_a_step_change_is_written_in_steps(self):
        fs = FakeSys(self.tmp, raw=20000, scale=0.01)  # 200 lux -> T200
        ctl = self.controller(fs)
        ctl.poll(1000.0)
        ctl.poll(1001.0)
        self.assertEqual(fs.brightness(), T200)
        ctl.writes.clear()
        fs.set_lux(50000.0)
        ctl.poll(1002.0)  # smoothed lux 0.6*50000 + 0.4*200 -> above 20000 -> 255
        self.assertEqual(ctl.writes[-1], 255)
        self.assertEqual(len(ctl.writes), ctl.cfg["steps"])
        self.assertEqual(ctl.writes, sorted(ctl.writes))
        deltas = [b - a for a, b in zip([T200] + ctl.writes, ctl.writes)]
        self.assertTrue(all(d <= (255 - T200) // ctl.cfg["steps"] + 1 for d in deltas))
        self.assertTrue(any("in %d step" % ctl.cfg["steps"] in m for m in self.logs))

    def test_small_change_below_threshold_is_not_written(self):
        fs = FakeSys(self.tmp, raw=20000, scale=0.01, brightness=T200)
        ctl = self.controller(fs)
        ctl.poll(1000.0)  # target T200 == current: nothing
        self.assertEqual(ctl.writes, [])
        fs.set_lux(220.0)  # target 103: below the 2% threshold (5 units)
        ctl.poll(1001.0)
        ctl.poll(1002.0)
        ctl.poll(1003.0)
        self.assertEqual(ctl.writes, [])

    def test_no_write_while_brightness_is_0(self):
        fs = FakeSys(self.tmp, raw=5000000, scale=0.01, brightness=0)
        ctl = self.controller(fs)
        ctl.poll(1000.0)
        ctl.poll(1001.0)
        self.assertEqual(ctl.writes, [])
        self.assertEqual(fs.brightness(), 0)

    def test_no_write_while_bl_power_is_off(self):
        fs = FakeSys(self.tmp, raw=5000000, scale=0.01, brightness=100, bl_power=4)
        ctl = self.controller(fs)
        ctl.poll(1000.0)
        ctl.poll(1001.0)
        self.assertEqual(ctl.writes, [])
        self.assertEqual(fs.brightness(), 100)

    def test_wake_from_bl_power_takes_over_without_backoff(self):
        fs = FakeSys(self.tmp, raw=200, scale=0.01, brightness=0, bl_power=4)
        ctl = self.controller(fs)
        ctl.poll(1000.0)
        self.assertEqual(ctl.writes, [])
        fs.set_bl_power(0)
        fs.set_brightness(100)  # what the wake left
        ctl.poll(1001.0)
        self.assertFalse(any("backing off" in m for m in self.logs))
        self.assertEqual(fs.brightness(), 26)  # 2 lux -> the minimum

    def test_user_override_then_resume(self):
        fs = FakeSys(self.tmp, raw=20000, scale=0.01, brightness=T200)  # 200 lux
        ctl = self.controller(fs, backoff_minutes=10.0)
        ctl.poll(1000.0)
        self.assertEqual(ctl.writes, [])  # already at the target
        fs.set_brightness(200)            # the user's slider
        ctl.poll(1001.0)
        self.assertTrue(any("backing off 10 min" in m for m in self.logs))
        self.assertEqual(fs.brightness(), 200)  # the user's value is kept
        ctl.writes.clear()
        ctl.poll(1001.0 + 9 * 60)          # still inside the back-off
        self.assertEqual(ctl.writes, [])
        self.assertEqual(fs.brightness(), 200)
        ctl.poll(1001.0 + 11 * 60)         # back-off over: resume from 200
        self.assertTrue(any("resuming" in m for m in self.logs))
        self.assertEqual(ctl.writes[-1], T200)  # toward the 200-lux target
        self.assertEqual(fs.brightness(), T200)

    def test_smoothing_rises_faster_than_it_falls(self):
        fs = FakeSys(self.tmp, raw=20000, scale=0.01, brightness=T200)
        ctl = self.controller(fs, smooth_up=0.6, smooth_down=0.2)
        ctl.poll(1000.0)                  # avg = 200
        fs.set_lux(2000.0)
        ctl.poll(1001.0)                  # avg = 0.6*2000 + 0.4*200 = 1280
        self.assertAlmostEqual(ctl.avg, 1280.0)
        fs.set_lux(200.0)
        ctl.poll(1002.0)                  # avg = 0.2*200 + 0.8*1280 = 1064
        self.assertAlmostEqual(ctl.avg, 1064.0)


class TestFiles(TempDirTest):

    def test_script_is_executable_and_compiles(self):
        self.assertTrue(os.access(SCRIPT, os.X_OK))
        subprocess.run([sys.executable, "-m", "py_compile", SCRIPT], check=True)

    def test_unit_exists_and_stays_disabled_by_default(self):
        with open(UNIT) as f:
            unit = f.read()
        self.assertIn("ExecStart=/usr/local/bin/t715-autobrightness run", unit)
        self.assertIn("DISABLED", unit)
        # the image's build scripts must not enable it
        rootfs = os.path.join(ARM64, "rootfs")
        for name in os.listdir(rootfs):
            if name.endswith(".sh"):
                with open(os.path.join(rootfs, name)) as f:
                    body = f.read()
                self.assertNotIn("t715-autobrightness.service", body,
                                 "%s mentions the unit" % name)

    def test_conf_is_in_the_overlay(self):
        self.assertTrue(os.path.isfile(CONF))

    def test_the_tiles_switch_unit_and_polkit_rule_are_in_the_overlay(self):
        # The quick-settings tile's privilege path: the one-shot template unit
        # that runs the verb as root, and the rule that lets the active local
        # user start exactly t715-autobrightness@(on|off).service.
        switch = os.path.join(
            ARM64, "rootfs/overlay/etc/systemd/system/t715-autobrightness@.service")
        with open(switch) as f:
            unit = f.read()
        self.assertIn("ExecStart=/usr/local/bin/t715-autobrightness %i", unit)
        rules = os.path.join(
            ARM64, "rootfs/overlay/etc/polkit-1/rules.d/51-t715-autobrightness.rules")
        with open(rules) as f:
            body = f.read()
        self.assertIn("org.freedesktop.systemd1.manage-units", body)
        self.assertIn(r"/^t715-autobrightness@(on|off)\.service$/", body)


if __name__ == "__main__":
    unittest.main()
