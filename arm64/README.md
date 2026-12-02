# The 64-bit Omarchy for the Galaxy Tab S2: the system

This directory is the **system brick** of the 64-bit port for the Samsung Galaxy Tab S2 9.7 Wi-Fi (`SM-T810` / `gts210wifi`): the sources of the Omarchy 4.5 image
for arm64 (ported from elkir0's `SM-T715` reference port; build/offline-tested on `omarchy-tab-s2-t810`, awaiting first physical boot on `SM-T810`). Omarchy 4.5 on Arch
Linux ARM aarch64, with Omarchy Mobile's touch layer, the tablet's own parts (keys, cover,
rotation, microSD, power, Android apps through Waydroid — dormant until `sudo t810-android-setup all`)
and the AI integrations Omarchy and Omarchy Mobile offer. `SM-T810` is Wi-Fi-only: no cellular modem stack or telephony apps are shipped.

The other brick, **the boot**, is in the fork
[BruninTech/bnuuyloader-t810](https://github.com/BruninTech/bnuuyloader-t810) (ported from [elkir0/bnuuyloader](https://github.com/elkir0/bnuuyloader)): the loader that starts a 64-bit kernel
from PARAM, the kernel's patches and configuration, the rescue, and what was found about the
tablet's bootloader (`T810XXS2DTK2`). The two bricks are told together in [docs/ARM64.md](../docs/ARM64.md).

## Which route is yours

| You want | Read |
|---|---|
| a 64-bit tablet, without reading more: download, flash, it installs | [the install guide](../docs/INSTALL-ARM64.md), with the release 2.0.0 |
| to do it yourself today, or to understand it | the whole route, in order, in the fork: [GO-ARM64.md](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/GO-ARM64.md); this directory is its step 4 (the image) and 6 (the root) |
| to build the image, change it, or check what is in it | this page, then [docs/ROOTFS.md](docs/ROOTFS.md) |

## What is here

| Path | What |
|---|---|
| `rootfs/` | the image's build: `build.sh` (the one command), the Dockerfile and its steps, the overlays, the package lists, the pins of every package downloaded, the smoke checks |
| `rootfs/pkg/` | the packages built for the Wi-Fi-only tablet: `omamobile-omarchy`, `omamobile-shell`, `omamobile-settings`, `omamobile-remote`, `omamobile-voice` (Omarchy Mobile, with the tablet's patches; no modem/call/SMS packages), `t810-camera`, `libcamera`, `omacam` (the cameras), `voxtype-bin` (dictation, rebuilt for the tablet's ARMv8.0 CPU), `quickshell` |
| `rootfs/initramfs/` | the initramfs built into the 64-bit kernel: it finds the root in USERDATA |
| `rootfs/overlay/usr/local/sbin/t810-sleep`, `t810-wifi-guard` | the sleep service and Wi-Fi/BT guard: suspend to RAM after the screen goes dark on battery, the Wi-Fi/Bluetooth chip powered down around it (no cellular modem on `SM-T810`; [docs/image/ROOTFS.md](../docs/image/ROOTFS.md), "Sleep"); awaiting first physical boot on `SM-T810` |
| `tools/t810-arm64-health` | the health check of a running tablet: what passes, warns and fails (23 Wi-Fi-only checks, no modem check) |
| `tools/t810-isa-audit` | finds the programs that may not run on the tablet's CPU (below) |
| `tools/claude-code` | installs Anthropic's signed arm64 build of Claude Code, checked against Anthropic's release key |
| `tests/` | the off-device suites (`health`, `autobrightness`, `sleep`, `android`, `usb-link`, `video`, `isa-audit`, `camera-pkgs`, `quickshell-pkg`) |
| `release/make-release.sh` | the release: the image with the kernel's modules and slot, checked; the installer (`../boot/`, `t810.golden`); the Odin package, the sums, a manifest |
| `docs/ROADMAP.md` | Golden: what 2.0.0 holds, and what is left |
| `docs/ROOTFS.md` | everything about the image: what it contains and why, the boot mark and the watchdog keeper, what the kernel must provide, the boot arguments, writing the image to the tablet, the risks |

## Building the image

You need a computer that runs **arm64 containers natively** (a Mac with Apple silicon, or an
aarch64 Linux machine) with Docker, about 20 GB free, and the network: the build downloads Arch
Linux ARM's tarball and the pinned packages of Arch Linux ARM, Omarchy and Omarchy Mobile, and
checks every file against its pin and its signature.

```bash
cd arm64/rootfs
bash build.sh --target omarchy --ssh-pubkey ~/.ssh/id_ed25519.pub
```

It writes `out/rootfs-aarch64-omarchy45.img` (a raw ext4 image), its `.sha256` and its
`.MANIFEST` (versions, packages, the build's records, the smoke check). Your own settings are
options of the build, never files of the repository ([docs/PRIVACY.md](../docs/PRIVACY.md)):
`--ssh-pubkey`, `--user`, `--password` (a crypt hash; without it the user's password is the
documented placeholder `changeme`, which the first-run onboarding asks to replace), `--locale`,
`--timezone`. `bash build.sh -h` lists them all.

The kernel is not built here: it is this repository's kernel with the fork's patches
([t810/kernel/](https://github.com/BruninTech/bnuuyloader-t810/tree/main/t810/kernel)). The image carries
no firmware of Samsung's: the Wi-Fi NVRAM (`nvram_net.txt`) and the Bluetooth patch (`bcm4358A3_V0096.0163.hcd`) are taken from the tablet's own
SYSTEM partition, by the installer or at the first boot.

## Making a release

```bash
bash arm64/rootfs/build.sh --target omarchy            # no --ssh-pubkey: a release has no key
bash arm64/release/make-release.sh --version 2.0.0 \
     --image arm64/rootfs/out/rootfs-aarch64-omarchy45.img --kernel-dir KERNEL_OUT --out out/release
```

`KERNEL_OUT` holds the arm64 kernel's `Image`, `modules.tar.xz` and `gts210wifi-daily.dtb` (the
fork's `t810/build-arm64.sh`, with the daily boot arguments). The script copies the image, adds the
modules and the kernel's slot (`usr/lib/t810-golden/`), lists the file capabilities that the
installer's copy cannot carry (`t810-golden-caps.service` sets them again at the first boot),
checks what a public image must not hold (SSH host keys, a machine-id, keys, saved networks), builds the installer on the
1.0.5 release's 32-bit kernel and packs it for Odin, then writes `SHA256SUMS` and `MANIFEST.txt`.
A test build adds `--installer-knobs "t810.telnet=1 t810.usbfn=ecm"` (a root shell over the USB
cable, and its MANIFEST says so); `--image-from DIR` then makes the release around the very image
that test installed. What the installer does: [boot/README.md](../boot/README.md), "The installer
of the 64-bit system".

## The tablet's CPU, and the AI apps

The tablet's Cortex-A53 and A57 are **ARMv8.0**. Omarchy's aarch64 packages are built for newer
CPUs (ARMv8.1 and later), and a few of them die on the tablet with an illegal instruction: Voxtype,
Omarchy's dictation, did. The image therefore rebuilds Voxtype from source for ARMv8.0
(`rootfs/pkg/voxtype-bin`) and holds it back from updates (IgnorePkg).

`tools/t810-isa-audit` looks for the instructions an ARMv8.0 CPU lacks. Its static scan, on the
computer, is a triage: programs that pick their code at run time (glibc, OpenSSL, Go, Chromium and
Electron apps) are flagged although they run. `--run`, on the tablet, starts each program once and
decides. Claude Desktop, ChatGPT Desktop, mise, Ollama, OpenCode and Grok start on the tablet;
Claude Desktop and ChatGPT Desktop are not in the image (their licences forbid it) and are
installed on the tablet from Omarchy's own channel, by the first-run onboarding or by Omarchy's
Install > AI menu.

## Tests

```bash
bash arm64/tests/health/run.sh
bash arm64/tests/isa-audit/run.sh
bash arm64/tests/android/run.sh
bash arm64/tests/sleep/run.sh
bash arm64/tests/camera-pkgs/run.sh
```

The packages run their own tests (`check()`) whenever `build.sh` builds them, and the image is
smoke-checked in its own container before it is written (`rootfs/smoke-check-omarchy`).

## On the tablet

`tools/t810-arm64-health` reads the state of a running tablet:

```bash
scp arm64/tools/t810-arm64-health root@172.16.42.1:/tmp/
ssh root@172.16.42.1 bash /tmp/t810-arm64-health
```

The same rules as the rest of this repository hold: no clock and no voltage outside the board's
own tables ([docs/hardware/CPUFREQ.md](../docs/hardware/CPUFREQ.md)), and nothing that identifies
a tablet or its owner is ever committed.
