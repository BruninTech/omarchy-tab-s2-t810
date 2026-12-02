# The 64-bit port: arm64 Omarchy on the Galaxy Tab S2 9.7 Wi-Fi (`SM-T810`)

The tablet's SoC, the Exynos 5433, is a 64-bit one that Samsung's signed bootloader starts in
32 bits. Ported from elkir0's `SM-T715` 64-bit stack to **`SM-T810` (`gts210wifi` / `T810XXS2DTK2`)**
with no cellular modem; the legacy 32-bit notes are in [LEGACY-ARM32.md](LEGACY-ARM32.md).

It comes as two bricks, in two repositories. This page says where each part is, for two kinds of
readers.

| Brick | Where | What it holds |
|---|---|---|
| **The boot** | [BruninTech/bnuuyloader-t810](https://github.com/BruninTech/bnuuyloader-t810), ported from [elkir0/bnuuyloader](https://github.com/elkir0/bnuuyloader) and [bnuuyloader](https://github.com/meowybnuuy/bnuuyloader) | what makes `T810XXS2DTK2` start a 64-bit kernel: a loader placed in `PARAM` through CVE-2026-21155 (`t810/loader/`); the `SM-T810` arm64 kernel patches (`t810/kernel/`); bootloader findings (`t810/docs/FINDINGS.md`) |
| **The system** | this repository (`BruninTech/omarchy-tab-s2-t810`): [arm64/](../arm64/README.md), the installer in [boot/](../boot/README.md), `kernel/` | Omarchy 4.5 for 64 bits on `gts210wifi` (Wi-Fi-only, no cellular modem): image build, packages, hardware DTS, installer (`T8K1` / `T810XXS2DTK2` `PARAM`), and off-device test suites |

## 1. For whoever wants arm64 and nothing else

[the install guide](INSTALL-ARM64.md).

| Step | What you do |
|---|---|
| 1 | Build or obtain the image (`arm64/rootfs/build.sh`) and installer (`arm64/release/make-release.sh`); check checksums |
| 2 | Copy the image and its `.sha256` into a folder `linux` on a microSD card (or internal storage) |
| 3 | Flash the installer to `BOOT` and `RECOVERY` in download mode, with Odin or Heimdall. On boot the installer verifies `T810XXS2DTK2` `PARAM`, builds `kboot-t810-splash` on-device, writes `CACHE` slots (`T8K1`), and installs the root image |

Why there has to be an installer, and why the loader cannot be shipped as a file: it lives in
`PARAM`, and a `PARAM` image is Samsung's firmware holding the data of one tablet. The forged boot
logo must be built from each tablet's **own** `PARAM`. So the installer reads the tablet's `PARAM`,
builds the loader there, checks it against the one sha256 it was made for (`boot/golden/`), and writes it.
What it does, step by step: [INSTALL-ARM64.md](INSTALL-ARM64.md), section 7.

## 2. For power users: the long route

The whole route, in order, with a way back at every step, is in the boot fork:
[Passing a Galaxy Tab S2 to arm64 Omarchy: the two routes](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/GO-ARM64.md).
In short:

| # | Step |
|---|---|
| 1 | Install the 32-bit Omarchy 1.0.5: it is what the dumps of the tablet are read from, and what BOOT boots whenever the loader does not start the 64-bit kernel |
| 2 | Read the two dumps of your own tablet: its bootloader and its stock PARAM. Keep the PARAM copy safe |
| 3 | Build the loader's tools; calibrate the forged block against the bootloader's own JPEG decoder; build the loader; rehearse |
| 4 | Build the 64-bit kernel (the fork) and the Omarchy image ([arm64/](../arm64/README.md)) |
| 5 | CACHE: back it up, shrink it, write a kernel to a slot |
| 6 | USERDATA: the 64-bit root and its modules |
| 7 | The loader into PARAM: the tablet boots arm64 |
| 8 | The rescue into BOOT, then RECOVERY |
| 9 | Only then, if room is wanted: the 32-bit root may go |

The same warnings as the 32-bit install, and one more: the 64-bit port writes **PARAM**,
**CACHE**, **BOOT** and **RECOVERY**, where the 32-bit install writes BOOT and RECOVERY only.
The Knox warranty bit is blown for good; back up EFS first. `SM-T810` uses bootloader
`T810XXS2DTK2` (hardware revision 6).

The research behind it: [what was found about S-Boot and arm64 Linux](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/FINDINGS.md),
[the boot screen](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/SPLASH.md) and
[the rescue](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/RESCUE.md), in `bnuuyloader-t810`.

## 3. What this repository holds for the 64-bit port

- **The 64-bit Omarchy image**, [arm64/](../arm64/README.md): its build (`arm64/rootfs/build.sh`),
  the packages patched for Wi-Fi-only `SM-T810`, the health check (`23` checks, no modem check)
  and CPU ISA audit, their off-device test suites, and [everything about the image](../arm64/docs/ROOTFS.md).
- **The loader's rescue (`t810.paramrescue`).** Built with `boot/build-initramfs.sh --paramrescue`
  ([boot/README.md](../boot/README.md)).
- **Tools**: `device/tssh`, `device/write-part.sh`.
- **The kernel sources**: the 64-bit kernel is `kernel/patches/t810-*` plus the 18 arm64 patches in
  [bnuuyloader-t810 `t810/kernel/`](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/kernel/README.md).

## 4. What the 64-bit system does, and verification status

Upstream `2.4.0` ran on `SM-T715`; on **`SM-T810` (`gts210wifi`)**, the loader (`27/27` Unicorn
`kboot_cases.py`), `boot/golden/check-param.py`, `boot/tests` (`83` tests), `sm5703_charger_policy_test`,
`cs5032` Unicorn lux verification, and the `arm64/tests/` off-device suites are verified. Physical
first boot on `SM-T810` hardware (panel init, touch, cameras, MFC, CS5032 ALS, WM1814 audio, sleep,
USB OTG, Waydroid, ASV fuses) awaits testing on the physical tablet. Cellular LTE modem support is
permanently omitted (`SM-T810` has no modem hardware or firmware).

Pending first physical hardware boot on `SM-T810`: A57 cores above 1.2 GHz, non-reference ASV
silicon tables, GPS, Windows RNDIS verification, headset microphone, and 5870 mAh wall charging
curves. Roadmaps: [arm64/docs/ROADMAP.md](../arm64/docs/ROADMAP.md) and
[`t810/docs/ROADMAP.md`](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/ROADMAP.md).
