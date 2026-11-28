# Golden: the turnkey 64-bit release, and what comes after it

"Golden" is the release where someone with a Galaxy Tab S2 8.0 LTE (SM-T715) downloads it, flashes
it once, and the tablet boots Omarchy 4.5 in 64 bits with every AI integration Omarchy and Omarchy
Mobile offer. **2.0.0 is that release** ([the install guide](../../docs/INSTALL-ARM64.md)). This
page says what it holds and what is left, in order. The boot side has its own roadmap in the fork:
[t715/docs/ROADMAP.md](https://github.com/elkir0/bnuuyloader/blob/main/t715/docs/ROADMAP.md).

## Done (2026-11-23 to 2026-11-26)

- **A 64-bit boot of our own**: the loader in PARAM, a 64-bit kernel from a slot of CACHE, its
  hashes checked, the eight cores started without PSCI.
- **The full kernel and a root image**: Linux 6.12.114 for arm64 from the 32-bit release's
  configuration, cpufreq and thermal on the board's tables, the boot mark and the watchdog keeper.
- **Omarchy 4.5 on arm64 as the daily system** of the reference tablet, and a soak of three hours
  with eight busy cores.
- **Up to date with Omarchy Mobile's head**, the LTE modem's processor online, its interface in
  the shell.
- **The AI layer**: dictation rebuilt for ARMv8.0 and the voice bar in the user's language, Claude
  Code, Claude Desktop, ChatGPT Desktop, mise, Ollama; a CPU audit for the packages Omarchy builds
  for newer CPUs (`arm64/tools/t715-isa-audit`).
- **The first-run setup**: name, a real PIN or password in place of the image's placeholder, the AI
  apps, voice input's language, the default coding agent.
- **The boot screen and the rescue** (the boot side): the bootloader draws the boot screen; a
  minimal rescue in BOOT and RECOVERY puts a known loader back when PARAM holds none.
- **The installer and the release (2.0.0)**: `boot.img` and `recovery.img`, flashed once,
  install the system from the image on a microSD card or the internal storage, forge the loader
  in PARAM from the tablet's own stock image, and stay as the system's rescue
  (`boot/initramfs/init`, `t715.golden`; `arm64/release/make-release.sh`).

## Done in 2.1.0 (2026-11-26)

- **Suspend to RAM on arm64**: the fork's patch 0010 in the boot loader
  (elkir0/bnuuyloader) gives the kernel CPU hot-unplug and suspend without PSCI — the secondary
  cores go down through the secure monitor's shutdown call, the SoC sleeps through its sleep
  call, and the wake comes back in 32-bit mode, where an AArch32 stub switches the boot CPU to
  64 bits again. The policy is the 32-bit release 1.0.5's, ported unchanged (`t715-sleep`): a
  minute after the screen goes dark on battery, the modem's processor and the Wi-Fi/Bluetooth
  chip powered down around the sleep; wake on Power, Home, the cover, a cable or the RTC alarm.
  Five real sleeps, five clean wakes on the reference tablet on 2026-11-26. The standby drain is
  not measured yet.
- **Android apps (Waydroid)**: Waydroid 1.6.3 with the `waydroid_arm64` images (LineageOS 20, the
  VANILLA system and the MAINLINE vendor), downloaded on the tablet by
  `sudo t715-android-setup all`; both 64-bit (arm64-v8a) and 32-bit (armeabi-v7a) apps install
  (the kernel has COMPAT); an Android tile in quick settings.
- **The reinstall from 2.0.0** in the installer: a `reinstall` file in the internal storage's
  `linux` folder makes it rename the installed system `omarchy-arm64.previous` and install the
  new image ([the guide](../../docs/INSTALL-ARM64.md), "From 2.0.0: the reinstall").

## Done in 2.2.0 (2026-11-28)

- **Power**: about 110 mW less with the screen dark as under a light load, measured on the
  reference tablet. The fork's patch 0011 gives each core the vendor kernel's C2 power-down as an
  idle state, without PSCI. Patch 0012 gives the scheduler an energy model measured on the
  tablet, for energy-aware scheduling. And `t715-keys` takes the A57 cluster offline while the
  screen is dark, as on 32 bits. The numbers are in the fork's `t715/docs/CPUIDLE.md` and
  `ENERGY-MODEL.md`.
- **A critical battery powers off** (UPower), so the next start on a charger goes through the
  installer's charger mode; **Android waits for 20 %** before it starts with the session.

## Done in 2.3.0 (2026-11-28)

- **USB host through an OTG adapter**: the fork's patches 0013-0015 (its `t715/docs/USB-OTG.md`).
  The SM5703 MUIC's ID detection gives dwc3 its role, the MUIC's VBUS switch is closed for an OTG
  cable, and the SM5703 charger's boost gives 5 V, 1200 mA at most. The kernel adds xHCI and the
  class drivers for disks, keyboards and mice, Ethernet adapters and phone tethering, sound cards,
  serial adapters and webcams. A USB flash disk was seen powered and mounted; the other kinds of
  device are not tried yet.

## Done after 2.3.0, not released yet (2026-11-28)

All of it was seen on the reference tablet (SM-T715) on 2026-11-28, with a test kernel built from
the 2.3.0 kernel plus the changes below (`6.12.114-00111-gf7ecf369ac08-dirty`) and with packages
built for the 64-bit image. None of it is in a release yet.

- **Hardware video decoding (the MFC)**: the kernel builds `s5p-mfc` as a module, and the board
  feeds the MFC from ACLK_MFC_400 (a new arm64-only `exynos5433-gts28ltexx-mfc.dtsi`, as on TM2).
  The image installs `s5p-mfc-v8.fw` from Arch Linux ARM's `linux-firmware-other`, pinned by
  sha256, an mpv settings file (`hwdec=v4l2m2m-copy`, H.264/VP8/MPEG), `gst-plugins-good`, and
  ships `t715-video-check` ([the study](../../docs/image/VIDEO-DECODE.md), "In the 64-bit
  image"). On the tablet: the decoder is `/dev/video2`, the encoder `/dev/video3`; a 10-second
  1080p30 H.264 clip decoded at 150 fps for 0.54 s of CPU with `h264_v4l2m2m`, against 135 fps
  for 8.00 s of CPU in software, about fifteen times less CPU.
- **Automatic brightness**: a new mainline-style IIO driver for the Capella CM36652 (`cm36652`,
  the light half only, the proximity half kept in shutdown), on its own bit-banged I2C bus
  (`exynos5433-gts28ltexx-als.dtsi`). It reports red, green, blue and white counts and an
  illuminance (the green channel; the lux scale is an approximation, not calibrated). Its
  integration time field is two bits (40 to 320 ms), measured on the tablet. The image gains
  `t715-autobrightness`, a daemon that follows the light, installed disabled
  (`arm64/docs/AUTOBRIGHTNESS.md`), and an "Auto brightness" quick-settings tile (the shell's
  patch 0017) that turns it on and off through a polkit rule limited to that unit. On the tablet
  the owner turned it on from the tile: the screen followed the light, up to 202/255 at about
  3,150 lux and down to 94/255 at 155 lux, in small steps.
- **Headphones and headsets**: the machine driver hands the jack to the codec's detection
  (`arizona-jack`): two new controls, `HP Jack` and `Headset Mic Jack`, an input device
  "wm1814 Headset", and the headset microphone's route (MICBIAS1 to IN2B). The image's UCM
  profile uses the two controls (`JackControl`), so PipeWire switches to the headphones and the
  headset microphone when they are plugged. On the tablet the card registers and both controls
  read "off" with nothing plugged. With the owner's headphones plugged, `HP Jack` turns on,
  PipeWire moves to the headphones profile and the speaker goes off (both UCM verbs make the two
  outputs exclusive); unplugged, the sound is back on the speaker. Not tried yet: a headset's
  microphone. Headset buttons report BTN_0 to BTN_3, not media keys: mainline only maps media keys
  on SPI and ACPI boards.
- **Cameras in 64 bits**: the kernel already had the camera driver; the image now builds and
  installs `t715-camera` (which makes the sensors' mode tables on the tablet, from its own ISP
  firmware), `libcamera` 0.7.2 with the 59 patches, and `omacam`. On the tablet libcamera lists
  both cameras and the front camera gives 30 frames a second through the software ISP. The rear
  camera streams only while the panel is lit, as on 32 bits
  ([CAMERA.md](../../docs/hardware/CAMERA.md), section 11). The Camera app itself was not opened
  yet (it needs the owner at the screen).
- **File capabilities**: the test kernel has `CONFIG_EXT4_FS_SECURITY=y`.
- **The ARMv8.0 check, run on the tablet**: `arm64/tools/t715-isa-audit` over `/usr/bin`,
  `/usr/lib`, `/usr/local/bin` and the user's `~/.local`: 5,764 AArch64 files, 5,508 OK, 256 with
  instructions of later extensions in their code (libraries that choose their code by the CPU at
  run time, such as glibc, OpenSSL, FFmpeg, dav1d and libaom, and Go programs whose runtime does
  the same). The 16 executables among them were each run once (`--version`, else `--help`): none
  got SIGILL or SIGSEGV. The apps the AI menu installs on demand were then downloaded and run
  on the tablet (2026-11-28 and 29), Amp and Perplexity also on screen: none got SIGILL
  ([ISA-AUDIT-AI-APPS.md](ISA-AUDIT-AI-APPS.md)).
- **The reinstall keeps your files and settings**: the installer's reinstall now copies the
  user's home, Wi-Fi networks, Bluetooth pairings, SSH host keys, time zone, locale, the user's
  and root's passwords and the first-run setup's mark from the system it sets aside into the new
  one, unless `linux/reinstall` contains the word `fresh`
  ([the guide](../../docs/INSTALL-ARM64.md), section 8). The installer's test suite passes (549
  checks in its container). Not run on a tablet yet.

## Left after 2.0.0

| # | Work | Side | Why |
|---|---|---|---|
| 1 | **The chip check** before the CPU frequency tables (ASV group): the installer reads and logs the fuse word and says when it is not the reference chip's; the tables do not follow it yet | kernel, installer | another chip's voltages could differ (the 32-bit releases since 1.0.1 used the same tables) |
| 2 | **An install from a tablet still on Android**, by someone other than the reference tablet's owner | both | the reference tablet was put back in a stock state for the test, but it had no Android left |
| 3 | **Wall charging currents**; the cameras' user space is in the 64-bit image now (the Camera app itself is still to try with the owner) | system | daily use |
| 4 | The **ARMv8.0 check** ran on the tablet on 2026-11-28: 5,764 AArch64 files, 5,508 OK, 256 with instructions of later extensions, and the 16 executables among them each ran once without SIGILL or SIGSEGV; the AI menu's apps and the runtimes their installers fetch ran on the tablet without SIGILL (2026-11-29). Left: run it again when a menu app changes version | system | an app that dies on the user's tablet |
| 5 | **File capabilities**: the release kernel is built without `CONFIG_EXT4_FS_SECURITY` (as the 32-bit one), so ext4 keeps no file capability; `t715-golden-caps.service` gives newuidmap and newgidmap the setuid bit instead, and btop, gst-ptp-helper, gvfsd-nfs, rcp, rlogin, rsh go without. The option is on (`CONFIG_EXT4_FS_SECURITY=y`) in the 2026-11-28 test kernel, not released yet | kernel | `security.*` attributes on the root |
| 6 | The kernel's Image rebuilt byte for byte from the public sources (the source tree is: omarchy-tab-s2 1.0.5's series plus the fork's eighteen patches give the daily kernel's tree) | both | a release anyone can rebuild |

## Later

The standby drain while asleep (not measured in 64 bits yet), the A57 cores above 1.2 GHz, and
the modem with a SIM tested end to end (registration, data, SMS, calls). File capabilities
(`EXT4_FS_SECURITY`) and the kernel Image's byte-for-byte rebuild stay on the list above.
