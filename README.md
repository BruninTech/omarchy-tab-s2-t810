# Omarchy on the Samsung Galaxy Tab S2, in 64 bits

A 2015 tablet whose bootloader only starts 32-bit kernels now runs a modern **64-bit Linux
desktop**: [Omarchy](https://omarchy.org) 4.5 with the
[Omarchy Mobile](https://github.com/derekross/omarchy-mobile) touch layer, on all **eight cores**
of its Exynos 5433, on mainline Linux 6.12, with **AI built in**: Claude Code one question away
in the search bar, Claude Desktop and ChatGPT Desktop, dictation in your own language that never
leaves the tablet, and local models with Ollama.

**2.4.0** (2026-11-29). Download, flash once, and the tablet installs itself:
[the guide](docs/INSTALL-ARM64.md). It is the daily system of the reference tablet, a Galaxy
Tab S2 8.0 LTE (SM-T715), since 2026-11-25.

An unofficial port: not affiliated with Omarchy, Omarchy Mobile or Samsung.

![On the tablet, in 64 bits: home screen, app drawer, aarch64 and eight cores in fastfetch and btop, Ask Claude Code from the search bar, dictation and its languages, the first-run setup with the AI apps and the coding agent, Omarchy's AI menu, Ollama answering offline, quick settings](assets/arm64/demo.gif)

## Why it is worth a look

- **64 bits on a tablet locked to 32.** Samsung's bootloader starts the Exynos 5433 in AArch32,
  always. A loader of our own, in the PARAM partition, switches it to AArch64 at every boot and
  starts a 64-bit kernel, behind a boot screen drawn by the bootloader itself. It hands back to
  the bootloader whenever something is wrong, and a rescue in BOOT and RECOVERY puts it back if
  it is ever lost. ([The boot brick](https://github.com/elkir0/bnuuyloader), a fork of
  [bnuuyloader](https://github.com/meowybnuuy/bnuuyloader).)
- **All eight cores**, four Cortex-A53 and four Cortex-A57, with frequency scaling and thermal
  limits from the board's own tables. A soak of three hours with all eight busy passed. Since
  2.2.0 each core powers down when idle, the scheduler places work by its energy cost, and the
  A57s go offline while the screen is dark: about 110 mW less.
- **Omarchy 4.5 and Omarchy Mobile at their latest**, built for this tablet: Hyprland, the
  Omarchy shell, a touch shell with an app drawer, gestures, quick settings and an on-screen
  keyboard, Omarchy's themes and menus. And the arm64 world: current packages from Arch Linux ARM
  and from Omarchy's own aarch64 channel.
- **AI, everywhere it fits.**
  - *Ask Claude Code* straight from the search bar: type a question instead of an app's name.
  - Claude Code, Claude Desktop, ChatGPT Desktop with Codex, OpenCode, Grok and the rest of
    Omarchy's AI menu, installed on the tablet from their official sources.
  - Dictation and a voice bar in your language, transcribed on the tablet by Whisper: nothing you
    say leaves it. Rebuilt for this tablet's CPU, which Omarchy's own build does not run on.
  - Local models with Ollama: a 0.6B model answers at about 10 tokens per second, offline.
  - A first-run setup that asks your name and a PIN, offers the AI apps and lets you pick your
    coding agent.
- **A small computer through its USB port**: with a micro-USB OTG adapter (2.3.0) the tablet
  becomes a USB host and powers the device. A USB key or disk mounts by itself; the drivers for
  keyboards, mice, Ethernet adapters, sound cards, serial adapters and webcams are in. And since
  2.4.0 the USB cable's network link to a computer is for Windows too, next to macOS and Linux.
- **Cameras, video, light and sound** (2.4.0): Photo, Selfie and the Camera app on both cameras;
  H.264 decoded by the hardware; the screen following the room's light; the headphones taking
  over from the speaker when they are plugged in.
- **A reinstall that keeps your files and settings** (2.4.0), and a check of the chip's voltage
  fuses: on a chip other than the reference tablet's, the CPUs stay at 1.2 GHz on that chip's own
  voltages instead of running on another chip's.
- **A kernel anyone can rebuild** (2.4.0): Linux 6.12.114, from this repository's 96 patches
  and the fork's 19. A rebuild from fresh clones of both on GitHub gave 2.4.0's kernel byte for
  byte ([how](https://github.com/elkir0/bnuuyloader/blob/main/t715/kernel/README.md#rebuilding-the-kernel-of-a-release)).
- **The tablet's own hardware**: the LTE modem, Wi-Fi, Bluetooth, sound, the light sensor, the
  headphone jack, the motion sensors and rotation, the microSD card, the battery, the hardware
  and touch keys, the cover, the vibrator.

| Home | Apps | Quick settings |
|---|---|---|
| ![Home screen](assets/arm64/home.png) | ![App drawer](assets/arm64/apps.png) | ![Quick settings with the Modem and SD card tiles](assets/arm64/quick-settings.png) |

| aarch64, eight cores | All eight at work | Local AI |
|---|---|---|
| ![uname, nproc and fastfetch](assets/arm64/fastfetch.png) | ![btop with the eight cores busy](assets/arm64/btop.png) | ![Ollama answering offline at about 10 tokens per second](assets/arm64/ollama.png) |

| Ask Claude Code | Dictation, in your language | First run: the AI apps |
|---|---|---|
| ![Ask Claude Code from the search bar](assets/arm64/ask-claude-code.png) | ![The voice settings and their languages](assets/arm64/voice.png) | ![The first-run setup offering Claude Desktop and ChatGPT Desktop](assets/arm64/onboarding-ai.png) |

## What works

On the reference tablet, in 64 bits, since 2026-11-25. The health check of the 2.4.0 release on
it: 23 PASS, 1 WARN (an old pstore record), 0 FAIL.

| Area | State |
|---|---|
| Install | one flash from a stock tablet: the installer copies the system, writes the kernel, saves PARAM and EFS, and builds the loader from the tablet's own PARAM; seven minutes on the reference tablet ([the guide](docs/INSTALL-ARM64.md)); since 2.4.0 the reinstall from 2.0.0 or a later release keeps your files and settings |
| Boot | the loader in PARAM starts the 64-bit kernel at every power-on, behind a boot screen drawn by the bootloader; user space in about 13 s; a failed attempt hands the next boots to the rescue, then tries again |
| Kernel | Linux 6.12.114, release `6.12.114-00115-g4c339c7f28b8`: this repository's 96 patches and the fork's 19, 115 in all; rebuilt byte for byte from fresh clones of both and Linux 6.12.114 from kernel.org; no USB root shell in it (the kernels of 2.1.0 to 2.3.0 had one, off without `t715.usbshell=1`, which no release set) |
| CPU | eight cores in AArch64: A53 from 400 MHz to 1.2 GHz, A57 from 800 MHz to 1.2 GHz, schedutil, thermal trips from the board's tables; each core's deep idle state, energy-aware scheduling, and the A57s offline while the screen is dark (since 2.2.0: about 110 mW less); the CPU and GPU voltages are the reference tablet's chip's, and since 2.4.0 the kernel reads the chip's voltage fuses at boot: on another chip the CPUs stay at 1.2 GHz and the GPU at 160 MHz, on that chip's own voltages (slower, never under-volted) |
| Desktop | Hyprland 0.57 and the Omarchy shell on the 2048x1536 panel, GPU through Panfrost (Mali-T760); the touch shell: drawer, home, recents, quick settings, back gesture, on-screen keyboard; rotation |
| Android apps | Waydroid (LineageOS 20, Android 13) beside the Linux apps, 64-bit and 32-bit apps, from an Android tile in quick settings; opt-in: `sudo t715-android-setup all` downloads the Android image (about 1.1 GB) |
| AI | Claude Code, Claude Desktop, ChatGPT Desktop, mise, Ollama, OpenCode and Grok start on the tablet; dictation and the voice bar in your language; Ask Claude Code from the search bar; the first-run setup |
| Keys | Power, Home, the cover, and the Back and Recent touch keys |
| Wi-Fi, Bluetooth | Wi-Fi (WPA2) and Bluetooth up at every boot |
| Modem | the LTE modem's processor online at every boot, with its interface: the Modem tile, the mobile network settings, the call card; a SIM is not tested yet in 64 bits |
| Sound | the WM1814 codec through PipeWire; the microphone feeds dictation; since 2.4.0 the headphone jack: plugged in, the sound moves to the headphones, pulled out, back to the speaker, in calls too. A headset's microphone has its route and is not tried yet |
| Cameras | both, since 2.4.0: Photo, Selfie and the Camera app, on libcamera 0.7.2 with the Tab S2's receiver, its two sensors and their tuning, through libcamera's software ISP on the CPU. The sensors' mode tables are made once, on the tablet, from its own ISP firmware (on its SYSTEM partition). The rear camera streams only while the screen is on (it shares a link with the display); the front camera gives 30 frames a second |
| Video | hardware decoding since 2.4.0: the Exynos's decoder (MFC) decodes H.264, VP8, MPEG-2 and MPEG-4 for mpv, and H.264 for GStreamer; its firmware comes from Arch Linux ARM, checksum-pinned. A 10-second 1080p30 H.264 clip: 150 fps for 0.54 s of CPU, against 135 fps for 8.00 s in software. `t715-video-check` shows the decoder and, with `--bench FILE`, compares it with the CPU |
| Sensors, storage | accelerometer, gyroscope and magnetometer; the light sensor and automatic brightness since 2.4.0: `t715-autobrightness` is installed off, turned on and off by the "Auto brightness" tile of the quick settings (add it with "Add tiles"), and waits ten minutes after you move the slider; the microSD card |
| USB | the USB cable's network link to a computer: CDC-ECM for macOS and Linux and, since 2.4.0, RNDIS for Windows, on one interface that is `172.16.42.1` from boot (tried with a Mac, not on Windows yet); since 2.3.0, USB host through a micro-USB OTG adapter, the device powered at 5 V (1200 mA at most): a USB flash disk mounts by itself. Keyboards, mice, hubs, Ethernet adapters and USB audio have their drivers but are not tried yet. USB 2.0 |
| Battery | the fuel gauge, charging over USB; a critical battery powers the tablet off, and the installer charges an empty one before it starts the system |
| Sleep | suspend to RAM a minute after the screen goes dark on battery, the modem's processor and the Wi-Fi/Bluetooth chip powered down around it; wakes on Power, Home, the cover, a cable or the RTC alarm |
| Security | ufw on; a PIN or password from the first-run setup, and the screen lock; since 2.4.0 ext4 keeps file capabilities: btop, rcp, gst-ptp-helper and newuidmap get theirs, and newuidmap is no longer setuid |
| Way back | the loader hands back to the bootloader when it has nothing sound to start; the installer, which stays in BOOT and RECOVERY as the rescue, says so and lets the loader try again, and puts the loader back into PARAM from the saved stock copy if it was lost |

**Not yet in 64 bits**, where the 32-bit release had them: the A57 cores above 1.2 GHz (the
32-bit release went to 1.5 GHz), the modem with a SIM tested end to end (registration, data,
SMS, calls), and the GPS, whose kernel side is not on arm64 yet
([ROOTFS](arm64/docs/ROOTFS.md)). The roadmap below has what comes next.

**Not tried yet** in 2.4.0: a fresh install (2.4.0 went onto the reference tablet by the
reinstall), the USB link from Windows, a headset's microphone, the chip check on another chip
(only its safe mode, forced, was), and the lux scale's calibration.

One tablet was tested: SM-T715, bootloader `T715XXU2CRH1`, hardware revision 9. Other Tab S2
models are not covered.

> **Do not rely on this tablet for an emergency call.** No emergency call was ever tried under
> Linux. Use a phone.

## Roadmap, in short

**Next, in 64 bits**
- The A57 cores above 1.2 GHz, and calls, SMS and mobile data with a SIM tested end to end: the
  32-bit release had them.
- Other chips' own voltage tables: since 2.4.0 a chip other than the reference tablet's runs at
  1.2 GHz with no frequency scaling, on its own voltages.
- USB devices beyond keys and disks: keyboards, mice, hubs, Ethernet adapters, USB audio;
  charging while a device is plugged in; sleep with a device plugged in.
- The power drawn asleep, measured in 64 bits; the wall charger's currents.
- An install from a tablet still on Android, by someone other than the reference tablet's owner.

**Later**
- Bus and memory clocks, for less power while awake.
- Telephony features: MMS, USSD, call hold, SIM PIN, network choice.

**Studies first:** the grip sensors, MHL video out, calls without 2G and 3G (VoLTE).

**Not planned:** hibernation, WPA3 (the Wi-Fi firmware has none), VP9, AV1 and HEVC in
hardware, the camera's hardware ISP, emergency calls, the fingerprint reader (its bus is locked
to the secure world in hardware: [FINGERPRINT](docs/hardware/FINGERPRINT.md) section 7).

The details: [the 64-bit roadmap](arm64/docs/ROADMAP.md), [the boot's](https://github.com/elkir0/bnuuyloader/blob/main/t715/docs/ROADMAP.md)
and [every function of the tablet](docs/ROADMAP.md).

## Install

| Route | For | How |
|---|---|---|
| **Download, flash, it installs** | anyone with the tablet | **2.4.0**: copy `omarchy-arm64.img` to a microSD card, flash the installer once with Odin or Heimdall, and the tablet installs itself, then starts Omarchy's first-run setup. [The guide](docs/INSTALL-ARM64.md) |
| **The long route** | power users | every step by hand from a computer, each with its way back: [GO-ARM64.md](https://github.com/elkir0/bnuuyloader/blob/main/t715/docs/GO-ARM64.md) |

Already on 2.0.0 or a later release? [Reinstall](docs/INSTALL-ARM64.md#8-from-200-the-reinstall).
Since 2.4.0 it carries your files and settings over: your home folders, the Wi-Fi networks, the
Bluetooth pairings, the SSH host keys and root's keys, the host name, time zone and language,
your PIN and root's password, and the first-run setup's mark. The word `fresh` in
`linux/reinstall` starts from scratch instead. The old system stays aside as
`omarchy-arm64.previous`: a reinstall refuses while one is still there, and says how to delete
it. 2.4.0 went onto the reference tablet this way, in 8 min 38 s from the reboot to SSH, every
item carried over.

The loader cannot ship as a file: PARAM is Samsung's firmware and holds one tablet's own data. So
the installer builds it on the tablet, from that tablet's own PARAM, and checks the result against
the one sha256 it was built for before writing it ([docs/INSTALL-ARM64.md](docs/INSTALL-ARM64.md),
section 7; [docs/ARM64.md](docs/ARM64.md)).

> **Read this first.** Installing blows the Knox warranty bit for good, replaces Android, and
> writes PARAM, CACHE, BOOT and RECOVERY. It needs the firmware `T715XXU2CRH1`: the installer
> checks it and writes nothing on another. It never writes BOOTLOADER, EFS, m9kefs1-3 or RADIO;
> it saves PARAM and EFS (your IMEI) to the image's folder before it writes PARAM. This comes
> with no warranty: you can lose your data and your tablet.

## Two bricks, two repositories

| Brick | Where | What |
|---|---|---|
| **The boot** | [elkir0/bnuuyloader](https://github.com/elkir0/bnuuyloader) | the loader in PARAM, its boot screen, the 64-bit kernel's patches and configuration, the rescue, and what was found about the tablet's bootloader |
| **The system** | this repository: [arm64/](arm64/README.md) | the Omarchy 4.5 image for arm64: its build, the packages patched for the tablet, the AI integration, the tools and tests, and its releases |

## Build it yourself

The image builds in arm64 containers, on a Mac with Apple silicon or an aarch64 Linux machine:

```bash
cd arm64/rootfs
bash build.sh --target omarchy --ssh-pubkey ~/.ssh/id_ed25519.pub
```

[arm64/README.md](arm64/README.md) has what is in it and how to change it;
[arm64/docs/ROOTFS.md](arm64/docs/ROOTFS.md) everything about the image.

The kernel is built in the fork, with its
[t715/build-arm64.sh](https://github.com/elkir0/bnuuyloader/blob/main/t715/build-arm64.sh):
Linux 6.12.114 with this repository's 96 patches and the fork's 19. A release's kernel rebuilds
byte for byte from fresh clones of both and Linux 6.12.114 from kernel.org
([how](https://github.com/elkir0/bnuuyloader/blob/main/t715/kernel/README.md#rebuilding-the-kernel-of-a-release)).

## What we found

Everything learned about this hardware is public, register addresses included.

| Topic | Read |
|---|---|
| The 64-bit boot: the loader in PARAM through the boot logo's vulnerability, the eight cores without PSCI, the bootloader's own code | [the fork's findings](https://github.com/elkir0/bnuuyloader/blob/main/t715/docs/FINDINGS.md), [ARM64](docs/ARM64.md) |
| The 64-bit image, and why some of Omarchy's aarch64 packages do not run on this CPU (ARMv8.0) | [arm64/](arm64/README.md), [ROOTFS](arm64/docs/ROOTFS.md) |
| The apps of Omarchy's AI menu on an ARMv8.0 CPU: the audit, and their runs on the tablet | [ISA-AUDIT-AI-APPS](arm64/docs/ISA-AUDIT-AI-APPS.md) |
| Hardware map: SoC blocks, GPIOs, I2C and SPI addresses, partitions | [HARDWARE_MAP](docs/hardware/HARDWARE_MAP.md), [BOARD_DT](docs/hardware/BOARD_DT.md), [DT_M2](docs/hardware/DT_M2.md) |
| Modem: Shannon SS333 over MIPI LLI, its boot and IPC protocol | [MODEM](docs/hardware/MODEM.md), [research/modem/](research/modem/) |
| Display, GPU, memory | [DISPLAY_M3](docs/hardware/DISPLAY_M3.md), [GPU](docs/hardware/GPU.md), [IOMMU](docs/hardware/IOMMU.md) |
| Cameras: libcamera's software ISP, fingerprint reader | [CAMERA](docs/hardware/CAMERA.md), [libcamera](arm64/rootfs/pkg/libcamera/README.md), [FINGERPRINT](docs/hardware/FINGERPRINT.md) |
| Hardware video decoding: the MFC block, and what it gains | [VIDEO-DECODE](docs/image/VIDEO-DECODE.md) |
| The light sensor (CM36652) and automatic brightness | [AUTOBRIGHTNESS](arm64/docs/AUTOBRIGHTNESS.md) |
| Audio, Wi-Fi and Bluetooth, input, sensors | [AUDIO_M6](docs/hardware/AUDIO_M6.md), [WIFI_BT_M5](docs/hardware/WIFI_BT_M5.md), [INPUT_M4](docs/hardware/INPUT_M4.md), [SENSORS_M7](docs/hardware/SENSORS_M7.md) |
| GPS: the BCM4752, its boot protocol | [GPS](docs/hardware/GPS.md) |
| Power: battery, CPU, thermal, watchdog, SMP | [BATTERY](docs/hardware/BATTERY.md), [CPUFREQ](docs/hardware/CPUFREQ.md), [THERMAL](docs/hardware/THERMAL.md), [WATCHDOG](docs/hardware/WATCHDOG.md), [SMP_BRINGUP](docs/hardware/SMP_BRINGUP.md) |
| The chip's voltage fuses (ASV): what Samsung's code reads from them, and the study the kernel's guard follows | [ASV-STUDY](https://github.com/elkir0/bnuuyloader/blob/main/t715/docs/ASV-STUDY.md) |
| CPU idle without PSCI (each core's C2), and the energy model behind energy-aware scheduling | [CPUIDLE](https://github.com/elkir0/bnuuyloader/blob/main/t715/docs/CPUIDLE.md), [ENERGY-MODEL](https://github.com/elkir0/bnuuyloader/blob/main/t715/docs/ENERGY-MODEL.md) |
| USB host through an OTG adapter: the SM5703's cable detection, its VBUS switch and its 5 V boost | [USB-OTG](https://github.com/elkir0/bnuuyloader/blob/main/t715/docs/USB-OTG.md) |

## Layout

| Path | What |
|---|---|
| `arm64/` | **the 64-bit system**: the image's build, its packages, tools and tests |
| `boot/` | the initramfs and the BOOT and RECOVERY images: the 64-bit port's rescue, and the 32-bit release's boot |
| `kernel/` | the kernel as patch series (the 64-bit kernel adds the fork's patches) |
| `modem/` | the modem stack: loader, daemon, units, call audio, packaged for both |
| `device/` | scripts that drive the tablet over the USB cable |
| `docs/` | the 64-bit port's page, the hardware findings, the legacy release's guides |
| `image/` | the 32-bit release's root image (legacy) |
| `research/` | the modem's reverse engineering, the camera bring-up, the UCM generator |

## Legacy: the 32-bit release

The project began as a 32-bit (ARMv7) port, released from 1.0.0 to 1.0.5: LTE, calls and SMS,
both cameras, GPS, suspend, Android apps through Waydroid. It is no longer developed, and stays
downloadable and documented: [docs/LEGACY-ARM32.md](docs/LEGACY-ARM32.md), with
[its install guide](docs/INSTALL.md) and [the changelog](CHANGELOG.md).

## Credits and license

Built on [Omarchy](https://omarchy.org),
[Omarchy Mobile](https://github.com/derekross/omarchy-mobile) by Derek Ross,
[libcamera](https://libcamera.org/), Arch Linux ARM and the Linux kernel. The Camera app is
[omacam](https://github.com/derekross/omacam), by Derek Ross too. The 64-bit boot is a port of
[bnuuyloader](https://github.com/meowybnuuy/bnuuyloader) by bnuuy: the entry through the boot
logo and the monitor call that makes 64 bits possible are theirs
([who made what](https://github.com/elkir0/bnuuyloader/blob/main/CREDITS.md)). Written by
[elkir0](https://github.com/elkir0) with Claude Code.

GPL-2.0-or-later, with some parts under other licenses: see [NOTICE.md](NOTICE.md). No Samsung
firmware or blob is in this repository.
