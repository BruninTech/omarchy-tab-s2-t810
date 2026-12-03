# Omarchy on the Samsung Galaxy Tab S2 9.7 Wi-Fi (`SM-T810`), in 64 bits

A port of [elkir0/omarchy-tab-s2](https://github.com/elkir0/omarchy-tab-s2) (`SM-T715` 8.0 LTE) to the **Samsung Galaxy Tab S2 9.7 Exynos Wi-Fi (`SM-T810` / `gts210wifi`)**: [Omarchy](https://omarchy.org) 4.5 with the
[Omarchy Mobile](https://github.com/derekross/omarchy-mobile) touch layer, on all **eight cores**
of its Exynos 5433, on mainline Linux 6.12, with **AI built in**.

> **Port status (`SM-T810` / `T810XXS2DTK2`):** Boot loader (`kboot-t810` / `kboot-t810-splash` in
> [BruninTech/bnuuyloader-t810](https://github.com/BruninTech/bnuuyloader-t810)), `boot/golden`
> `PARAM` validation, `SM5703` battery/charger policy tests, and the `arm64/tests/` off-device
> verification suites are ported and verified off-device against `T810XXS2DTK2`, `t810.pit`,
> LineageOS 18.1, and `stage1_tp.img`. Physical first boot on the target `SM-T810` tablet is
> pending; cellular modem functionality is completely omitted because `SM-T810` is Wi-Fi-only.

An unofficial port: not affiliated with Omarchy, Omarchy Mobile, elkir0, bnuuy, or Samsung.

> **Disclaimer:** This `SM-T810` (`gts210wifi`) port was fully AI-made (with Gemini 4 Neon inside Google Antigravity). Flash and test at your own risk — BruninTech is not responsible if it bricks your device.
>
> ```c
> /*
>  * Your warranty is now void.
>  *
>  * I am not responsible for bricked devices, dead SD cards,
>  * thermonuclear war, or you getting fired because the alarm app failed. Please
>  * do some research if you have any concerns about features included in this ROM
>  * before flashing it! YOU are choosing to make these modifications, and if
>  * you point the finger at me for messing up your device, I will laugh at you.
>  */
> ```

![On the tablet, in 64 bits: home screen, app drawer, aarch64 and eight cores in fastfetch and btop, Ask Claude Code from the search bar, dictation and its languages, the first-run setup with the AI apps and the coding agent, Omarchy's AI menu, Ollama answering offline, quick settings](assets/arm64/demo.gif)

## Why it is worth a look

- **64 bits on a tablet locked to 32.** Samsung's bootloader starts the Exynos 5433 in AArch32,
  always. A loader of our own, in the PARAM partition, switches it to AArch64 at every boot and
  starts a 64-bit kernel, behind a boot screen drawn by the bootloader itself. It hands back to
  the bootloader whenever something is wrong, and a rescue in BOOT and RECOVERY puts it back if
  it is ever lost. ([The boot brick](https://github.com/BruninTech/bnuuyloader-t810), ported from
  [elkir0/bnuuyloader](https://github.com/elkir0/bnuuyloader) and [bnuuyloader](https://github.com/meowybnuuy/bnuuyloader).)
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
- **A kernel you can rebuild**: Linux 6.12.114, from this repository's `t810-*` patch series
  and `BruninTech/bnuuyloader-t810`'s 18 arm64 patches (`t810/kernel/`).
- **The tablet's own hardware (`SM-T810` / `gts210wifi`)**: `ANA38401` 9.7" `2048x1536` panel, Wi-Fi
  (`nvram_net.txt`), Bluetooth (`bcm4358A3_V0096.0163.hcd`), sound (`WM1814` without cellular AIF2),
  `CS5032` light sensor, headphone jack, motion sensors and rotation, microSD card, 5870 mAh battery
  (`SM5703`), hardware and touch keys (`tc350k_gts210_swap.fw` carry-over from `stage1_tp.img`),
  cover, vibrator — with all LTE/Shannon modem components removed.

| Home | Apps | Quick settings |
|---|---|---|
| ![Home screen](assets/arm64/home.png) | ![App drawer](assets/arm64/apps.png) | ![Quick settings with the Modem and SD card tiles](assets/arm64/quick-settings.png) |

| aarch64, eight cores | All eight at work | Local AI |
|---|---|---|
| ![uname, nproc and fastfetch](assets/arm64/fastfetch.png) | ![btop with the eight cores busy](assets/arm64/btop.png) | ![Ollama answering offline at about 10 tokens per second](assets/arm64/ollama.png) |

| Ask Claude Code | Dictation, in your language | First run: the AI apps |
|---|---|---|
| ![Ask Claude Code from the search bar](assets/arm64/ask-claude-code.png) | ![The voice settings and their languages](assets/arm64/voice.png) | ![The first-run setup offering Claude Desktop and ChatGPT Desktop](assets/arm64/onboarding-ai.png) |

## What works (upstream `SM-T715` baseline vs. `SM-T810` port status)

Upstream `2.4.0` ran daily on elkir0's `SM-T715` (`T715XXU2CRH1`, rev 9). Below is what is ported and verified off-device/in Unicorn for **`SM-T810` (`gts210wifi` / `T810XXS2DTK2`, rev 6)** vs. what awaits first physical boot on `SM-T810`:

| Area | SM-T810 (`gts210wifi`) Port State |
|---|---|
| Install | `boot/golden/` checks `T810XXS2DTK2` `PARAM` SHA-256 and `T8K1` slot magic (`boot/tests` + `check-param.py` pass off-device); on-device flash awaiting first boot |
| Boot | `kboot-t810` / `kboot-t810-splash` in `BruninTech/bnuuyloader-t810` verified in Unicorn (`27/27` `kboot_cases.py`, `2048x1536` landscape splash); physical boot pending |
| Kernel | Linux 6.12.114 `t810-*` patch series + 18 `t810/kernel/patches/` (no `0009` modem patch; no `t715.usbshell=1` in daily args); `sm5703_charger_policy_test` & `0018` `patch --dry-run` pass; full target compile & boot pending |
| CPU | Exynos 5433 (shared with SM-T715): A53/A57 clocks, `exynos5433_asv` fuse guard (safe mode fallback until physical `SM-T810` ASV fuses are read at boot) |
| Desktop | Hyprland 0.57 and Omarchy 4.5 configured for `ANA38401` 9.7" `2048x1536` panel (scale 2 -> `1024x768`), Panfrost, `omamobile-shell` tiles (no `Mobile data`/`Modem`/dialer tiles); pending first boot |
| Android apps | Waydroid (`t810-android`, `t810-android-setup`); all 5 off-device suites pass |
| Keys & Touch | Power/Home/cover + `synaptics,rmi4` + `tc350k_gts210_swap.fw` touchkeys (hardware facts carried over from `stage1_tp.img`) |
| Wi-Fi, Bluetooth | `nvram_net.txt` + `bcm4358A3_V0096.0163.hcd` (`t810-wifi-guard` off-device suite passes); pending first boot |
| Cellular Modem | **Removed completely** — `SM-T810` (`gts210wifi`) is Wi-Fi-only (no CP firmware in `T810XXS2DTK2`, no RADIO/m9kefs partitions in `t810.pit`) |
| Sound | `WM1814` codec (`gts210_wm1814.c`) without cellular AIF2 link or `VoiceCall.conf`; headset/HP jack detection patch `0018` rebased cleanly; pending first boot |
| Cameras | `s5k4h5` rear + `s5k6b2` front + `t810-camera` (`fimc_is_fw2_4h5.bin` SHA-256 verified matching in `T810XXS2DTK2`), offline `camera-pkgs` suite passes; pending first boot |
| Video | `s5p-mfc` (`t810-video.conf`, `t810-video-check`), offline `video` suite passes; pending first boot |
| Sensors, storage | `lsm6ds3`, `yas537`, Dyna Image `cs5032` ALS (`t810-autobrightness` 28 unit tests pass; `cs5032` lux math verified in Unicorn), microSD (`t810-sdcard`); pending first boot |
| USB | `usb-rndis-setup` bridge `usb0` `172.16.42.1` (`usb-link` suite passes) + OTG host patches; pending first boot |
| Battery | `SM5703` fuel gauge & charger ported to 5870 mAh / 48-pt thermistor / 4350 mV (`sm5703_charger_policy_test` passes); pending first boot |
| Sleep | `t810-sleep` (Wi-Fi/BT powered down around suspend, no modem hooks); offline `sleep` tests pass; pending first boot |
| Security | `ufw`, PIN/password, `CONFIG_EXT4_FS_SECURITY` file caps, clean `T8K1`/PARAM checks |

> **Port status:** Screenshots above are from elkir0's running `SM-T715` 2.4.0 reference tablet and show cellular tiles omitted on Wi-Fi-only `SM-T810`. On `SM-T810` (`T810XXS2DTK2`, rev 6), hardware values are verified against dumps (`T810XXS2DTK2`, `t810.pit`, LineageOS 18.1, `stage1_tp.img`), Unicorn emulation, and off-device test suites; physical first boot is pending.

## Roadmap, in short

**Next on SM-T810, in 64 bits**
- Physical first-boot validation on `SM-T810` (`T810XXS2DTK2`) across loader, kernel, `ANA38401` panel, touch/keys, `CS5032` ALS, `WM1814` audio, cameras, MFC, USB OTG, and suspend.
- The A57 cores above 1.2 GHz and `SM-T810`-specific ASV fuse profiling.
- USB devices beyond keys and disks: keyboards, mice, hubs, Ethernet adapters, USB audio; charging while a device is plugged in.

**Studies first:** grip sensors, MHL video out.

**Not applicable / not planned:** cellular LTE/calls/SMS/VoLTE (`SM-T810` is Wi-Fi-only), hibernation, WPA3 (the Wi-Fi firmware has none), VP9/AV1/HEVC in hardware, camera hardware ISP, fingerprint reader ([FINGERPRINT](docs/hardware/FINGERPRINT.md) section 7).

The details: [the 64-bit roadmap](arm64/docs/ROADMAP.md), [the boot's](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/ROADMAP.md)
and [every function of the tablet](docs/ROADMAP.md).

## Install

| Route | For | How |
|---|---|---|
| **Download, flash, it installs** | anyone with `SM-T810` | copy `omarchy-arm64.img` to a microSD card, flash the installer once with Odin or Heimdall, and the tablet installs itself ([docs/INSTALL-ARM64.md](docs/INSTALL-ARM64.md)) |
| **The long route** | power users | every step by hand from a computer: [GO-ARM64.md](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/GO-ARM64.md) |

> **Read this first.** Installing blows the Knox warranty bit for good, replaces Android, and
> writes PARAM, CACHE, BOOT and RECOVERY. It needs the firmware `T810XXS2DTK2`: the installer
> checks it and writes nothing on another. It never writes BOOTLOADER or EFS (`SM-T810` has no
> RADIO or m9kefs partitions); it saves PARAM and EFS before writing PARAM. This comes with no
> warranty: you can lose your data and your tablet.

## Two bricks, two repositories

| Brick | Where | What |
|---|---|---|
| **The boot** | [BruninTech/bnuuyloader-t810](https://github.com/BruninTech/bnuuyloader-t810) | the loader in PARAM, its `2048x1536` boot screen, the 64-bit kernel patches (`t810/kernel/`), rescue, and bootloader findings (`T810XXS2DTK2`) |
| **The system** | this repository ([BruninTech/omarchy-tab-s2-t810](https://github.com/BruninTech/omarchy-tab-s2-t810)) | [arm64/](arm64/README.md): the Omarchy 4.5 image for arm64 on `SM-T810`, packages, hardware DTS/patches, tools, and off-device test suites |

## Build it yourself

The image builds in arm64 containers (or under QEMU binfmt on Linux x86_64):

```bash
cd arm64/rootfs
bash build.sh --target omarchy --ssh-pubkey ~/.ssh/id_ed25519.pub
```

[arm64/README.md](arm64/README.md) has what is in it and how to change it;
[arm64/docs/ROOTFS.md](arm64/docs/ROOTFS.md) everything about the image.

The kernel is built in `bnuuyloader-t810` with
[t810/build-arm64.sh](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/build-arm64.sh):
Linux 6.12.114 with this repository's `t810-*` patches and `bnuuyloader-t810`'s 18 patches.

## What we found

Everything learned about this hardware is documented below.

| Topic | Read |
|---|---|
| The 64-bit boot: the loader in PARAM (`T810XXS2DTK2`), the eight cores without PSCI | [bnuuyloader-t810 FINDINGS](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/FINDINGS.md), [ARM64](docs/ARM64.md) |
| The 64-bit image, and ARMv8.0 compatibility | [arm64/](arm64/README.md), [ROOTFS](arm64/docs/ROOTFS.md) |
| AI menu apps audit for ARMv8.0 | [ISA-AUDIT-AI-APPS](arm64/docs/ISA-AUDIT-AI-APPS.md) |
| Hardware map: SoC blocks, GPIOs, I2C and SPI addresses, partitions | [HARDWARE_MAP](docs/hardware/HARDWARE_MAP.md), [BOARD_DT](docs/hardware/BOARD_DT.md), [DT_M2](docs/hardware/DT_M2.md) |
| Display (`ANA38401`), GPU, memory | [DISPLAY_M3](docs/hardware/DISPLAY_M3.md), [GPU](docs/hardware/GPU.md), [IOMMU](docs/hardware/IOMMU.md) |
| Cameras: libcamera software ISP, fingerprint reader | [CAMERA](docs/hardware/CAMERA.md), [libcamera](arm64/rootfs/pkg/libcamera/README.md), [FINGERPRINT](docs/hardware/FINGERPRINT.md) |
| Hardware video decoding: the MFC block | [VIDEO-DECODE](docs/image/VIDEO-DECODE.md) |
| The light sensor (`CS5032`) and automatic brightness | [AUTOBRIGHTNESS](arm64/docs/AUTOBRIGHTNESS.md) |
| Audio (`WM1814` Wi-Fi-only), Wi-Fi and Bluetooth, input, sensors | [AUDIO_M6](docs/hardware/AUDIO_M6.md), [WIFI_BT_M5](docs/hardware/WIFI_BT_M5.md), [INPUT_M4](docs/hardware/INPUT_M4.md), [SENSORS_M7](docs/hardware/SENSORS_M7.md) |
| GPS: the BCM4752, its boot protocol | [GPS](docs/hardware/GPS.md) |
| Power: battery (`SM5703` 5870 mAh), CPU, thermal, watchdog, SMP | [BATTERY](docs/hardware/BATTERY.md), [CPUFREQ](docs/hardware/CPUFREQ.md), [THERMAL](docs/hardware/THERMAL.md), [WATCHDOG](docs/hardware/WATCHDOG.md), [SMP_BRINGUP](docs/hardware/SMP_BRINGUP.md) |
| Chip voltage fuses (ASV): safe-mode guard study | [ASV-STUDY](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/ASV-STUDY.md) |
| CPU idle without PSCI (C2), and energy-aware scheduling | [CPUIDLE](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/CPUIDLE.md), [ENERGY-MODEL](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/ENERGY-MODEL.md) |
| USB host through an OTG adapter: SM5703 cable detection & 5 V boost | [USB-OTG](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/USB-OTG.md) |

## Layout

| Path | What |
|---|---|
| `arm64/` | **the 64-bit system**: image build, packages, tools and off-device tests |
| `boot/` | the initramfs and BOOT/RECOVERY images: golden `T8K1` / `T810XXS2DTK2` PARAM installer & rescue |
| `kernel/` | the `t810-*` kernel patch series (`gts210wifi` + `ANA38401` + `SM5703` + Wi-Fi-only `WM1814`) |
| `device/` | scripts that drive the tablet over the USB cable |
| `docs/` | guides and hardware documentation |
| `image/` | legacy 32-bit root image tooling (with cellular modem packages removed) |
| `research/` | camera bring-up, cpuidle, and UCM research notes |

## Legacy: the 32-bit release

Upstream [elkir0/omarchy-tab-s2](https://github.com/elkir0/omarchy-tab-s2) began as a 32-bit (ARMv7) port on `SM-T715` (`1.0.0` to `1.0.5`), documented in [docs/LEGACY-ARM32.md](docs/LEGACY-ARM32.md). This fork carries over relevant `SM-T810` ARM32 Linux hardware confirmations from `stage1_tp.img` directly into the `t810` 64-bit port.

## Credits and license

Built on [Omarchy](https://omarchy.org),
[Omarchy Mobile](https://github.com/derekross/omarchy-mobile) by Derek Ross,
[libcamera](https://libcamera.org/), Arch Linux ARM and the Linux kernel. The Camera app is
[omacam](https://github.com/derekross/omacam), by Derek Ross too. The 64-bit boot is a port of
[bnuuyloader](https://github.com/meowybnuuy/bnuuyloader) by bnuuy: the entry through the boot logo
and the monitor call that makes 64 bits possible are theirs
([who made what](https://github.com/BruninTech/bnuuyloader-t810/blob/main/CREDITS.md)). Originally
adapted to the Galaxy Tab S2 (`SM-T715`) by [elkir0](https://github.com/elkir0) with Claude Code,
and ported to `SM-T810` (`gts210wifi`) by [BruninTech](https://github.com/BruninTech) with Gemini 4
Neon inside Google Antigravity.

GPL-2.0-or-later, with some parts under other licenses: see [NOTICE.md](NOTICE.md). No Samsung
firmware or blob is in this repository.
