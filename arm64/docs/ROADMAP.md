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

## Done in 2.4.0 (2026-11-29)

All of it was seen on the upstream `SM-T715` reference tablet on 2026-11-28, and ported to
`SM-T810` (`gts210wifi`) against `T810XXS2DTK2` / `t810.pit` / LineageOS 18.1 / `stage1_tp.img`
(physical first-boot runtime testing on `SM-T810` is pending). Note the `SM-T810`-specific changes in the port:

- **Hardware video decoding (the MFC)**: the kernel builds `s5p-mfc` as a module, and the board
  feeds the MFC from ACLK_MFC_400 (`exynos5433-gts210wifi-mfc.dtsi`).
  The image installs `s5p-mfc-v8.fw` from Arch Linux ARM's `linux-firmware-other`, pinned by
  sha256, an mpv settings file (`hwdec=v4l2m2m-copy`, H.264/VP8/MPEG), `gst-plugins-good`, and
  ships `t810-video-check` ([the study](../../docs/image/VIDEO-DECODE.md), "In the 64-bit
  image").
- **Automatic brightness**: `SM-T810` uses the Dyna Image CS5032 (`dyna,cs5032` at `0x1c` on
  `hsi2c_10` `0x14de0000`, `exynos5433-gts210wifi-als.dtsi` + `bnuuyloader-t810` `t810/kernel/` patch `0017`,
  lux math Unicorn-verified) instead of `SM-T715`'s Capella CM36652. The image installs
  `t810-autobrightness` disabled by default (`arm64/docs/AUTOBRIGHTNESS.md`), plus the "Auto brightness"
  quick-settings tile (shell patch `0017`).
- **Headphones and headsets**: the `gts210_wm1814` machine driver hands jack detection to
  `arizona-jack` (`HP Jack`, `Headset Mic Jack`, and MICBIAS1->IN2B headset mic routing), with
  all cellular modem AIF2 baseband links and controls removed on `SM-T810`.
- **Cameras in 64 bits**: `t810-camera`, `libcamera` 0.7.2, and `omacam` (with rear `s5k4h5` /
  front `s5k6b2` mode-table generation on the tablet; shared CSIS0/DSIM0 D-PHY behavior).
- **File capabilities**: `CONFIG_EXT4_FS_SECURITY=y`, `t810-golden-caps.service`.
- **The ARMv8.0 check (`arm64/tools/t810-isa-audit`)**: carried from upstream's `t715-isa-audit`
  verification against ARMv8.0-A rules ([ISA-AUDIT-AI-APPS.md](ISA-AUDIT-AI-APPS.md)).
- **The reinstall keeps your files and settings**: `[the guide](../../docs/INSTALL-ARM64.md)`,
  section 8 (`linux/reinstall`), verified offline in the installer test suite.
- **A USB link Windows and Linux hosts can use**: gadget RNDIS (`rndis0`) + CDC-ECM (`ecm0`)
  bridged on `usb0` (`172.16.42.1`).
- **The chip check**: ASV fuse guard (`bnuuyloader-t810` `t810/kernel/` patch `0019`) checking all five
  ASV fuse words at boot and failing closed to 1.2 GHz / 160 MHz safe mode on mismatched silicon
  (`bnuuyloader-t810/t810/docs/ASV-STUDY.md`).
- **Quickshell rebuilt against Qt 6.12.1** (`pkg/quickshell`).
- **Kernel reproducibility**: `bnuuyloader-t810/t810/build-arm64.sh` (`T810_KERNEL_RELEASE`).
- **No USB root shell in the kernel**: the built-in initramfs is `omarchy-tab-s2-t810`'s own,
  without any bring-up telnet shell (`t810.usbshell=1` removed).

## Left after port

| # | Work | Side | Why |
|---|---|---|---|
| 1 | **First physical boot on `SM-T810` (`gts210wifi`)** | both | All checks so far ran offline / in Unicorn / in test harnesses (`sboot.bin` from `T810XXS2DTK2`, `cs5032`, `sm5703`, installer, rootfs suites); physical hardware boot is still pending |
| 2 | **Wall charging currents & 5870 mAh battery calibration** | system | Derived from `T810XXS2DTK2` / `SM5703` DTS (48-pt thermistor, 4350 mV); pending on-device measurement |
| 3 | **Non-reference ASV silicon tables** (`v0`..`v3`) | kernel | Safe mode falls back to 1.2 GHz until full ASV tables are validated on physical units |

## Later

Physical standby drain on `SM-T810` (Wi-Fi-only: no cellular modem hardware on `SM-T810`), A57 cores above 1.2 GHz, and on-device display/audio/touch/camera/sleep soak on `SM-T810`.
