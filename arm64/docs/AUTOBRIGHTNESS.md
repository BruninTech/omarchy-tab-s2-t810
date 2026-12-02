# Automatic screen brightness from the light sensor (arm64 image)

`t810-autobrightness` sets the panel's backlight from the Galaxy Tab S2 9.7 (`SM-T810`)'s
ambient light sensor, a Dyna Image `CS5032`. It is in the 64-bit image at
`/usr/local/bin/t810-autobrightness`, run by the system service
`t810-autobrightness.service`, with its settings in
`/etc/t810/autobrightness.conf`. Off-device tests:
`arm64/tests/autobrightness/run.sh`.

**It needs the `CS5032`'s IIO driver in the kernel (`t810/kernel/patches/0017`).** The service is
installed **disabled** and the image does not enable it. On a kernel without
the driver the daemon finds no sensor, logs one line and exits 0 — the
service does not fail. With the sensor present, turn it on from the touch
shell's quick settings: the **Auto brightness** tile, shown only when the
light sensor exists; a tap enables and starts the unit, another tap stops
and disables it. By hand:

```
systemctl enable --now t810-autobrightness.service     # or: t810-autobrightness on
```

## What it does

- Finds the sensor by its IIO `name`: the `iio:deviceN` under
  `/sys/bus/iio/devices/` named `cs5032`, and reads
  `in_illuminance_raw` × `in_illuminance_scale` as the lux.
- Finds the backlight the way the image's other tools do:
  `omarchy-hw-display`'s answer under `/sys/class/backlight/` (as `t810-keys`
  and the `omarchy-brightness-display` patch), or the only entry there.
- Once a second (`interval`) it reads the lux, smooths it with an
  exponential average that rises faster than it falls (`smooth_up` >
  `smooth_down`), maps it to a percent through the `curve` interpolated on
  log10(lux), clamped to `[min_percent, max_percent]` of `max_brightness`,
  and writes `brightness` only when the change is above
  `threshold_percent` — in `steps` writes `step_delay` seconds apart, so a
  change is not abrupt.
- While the screen is off — `brightness` 0, or `bl_power` non-zero when the
  driver has the file — it writes nothing and forgets the smoothed lux; on
  wake it takes over from whatever brightness the wake left.
- When the brightness is changed by something else (the user's slider), it
  keeps the user's value for `backoff_minutes`, then resumes controlling
  from it.

## Commands

```
t810-autobrightness run       the daemon (what the unit runs)
t810-autobrightness status    sensor, lux, target, backlight
t810-autobrightness on|off    enable/disable --now the service (root, or the
                              active local user through polkit: the quick
                              settings tile, via t810-autobrightness@on|off.service)
```

## Config keys (`/etc/t810/autobrightness.conf`, key=value, `#` comments)

| Key | Default | Meaning |
| --- | --- | --- |
| `min_percent` | 10 | darkest the panel goes, % of `max_brightness` |
| `max_percent` | 100 | brightest the panel goes, % of `max_brightness` |
| `curve` | `1:3,10:13,50:26,200:44,1000:68,5000:88,20000:100` | `lux:percent` points, interpolated on log10(lux) |
| `interval` | 1.0 | seconds between two sensor reads |
| `smooth_up` | 0.6 | exponential-average weight when the lux rises |
| `smooth_down` | 0.2 | same when it falls (dimmer is followed slower) |
| `threshold_percent` | 2 | write only above this change, % of `max_brightness` |
| `steps` | 4 | a change is written in this many steps |
| `step_delay` | 0.15 | seconds between two steps of a change |
| `backoff_minutes` | 10 | keep the user's value this long after an outside change |

A value that does not parse falls back to the default with one log line in
the journal. The defaults: a dim room (≤10 lux) holds 10% of the panel,
indoors (200 lux) 40%, an overcast day (1000 lux) 65%, sun (≥20000 lux)
100%; a lamp lit is followed within a second or two, a room getting darker
over several.

For the tests, every path is overridable by the environment:
`T810_AB_SYS` (sysfs root, default `/sys`), `T810_AB_CONFIG` (default
`/etc/t810/autobrightness.conf`), `T810_AB_BACKLIGHT` (backlight device
directory), `T810_AB_SYSTEMCTL` (the `systemctl` `on`/`off` call).
