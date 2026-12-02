# Licensing

The `SM-T810` (`gts210wifi`) port is adapted from [elkir0/omarchy-tab-s2](https://github.com/elkir0/omarchy-tab-s2)
(`SM-T715`). The project's own code and documentation are under the GNU General Public License,
version 2 or later (`LICENSE`), unless a file says otherwise. A file's SPDX header wins over this notice.

| Part | License |
|---|---|
| `kernel/patches/` | GPL-2.0, as the Linux kernel; each patch keeps its authors' notices |
| `arm64/rootfs/pkg/omamobile-*`, `arm64/rootfs/pkg/omamobile-voice`, `image/pkg/omamobile-*` | build recipes and patches for omarchy-mobile (MIT, Copyright (c) 2026 Derek Ross), some with GPL-3.0-or-later parts |
| `arm64/rootfs/overlay-omarchy/usr/local/bin/t810-keys`, `image/rootfs/overlay/usr/local/bin/t715-keys`, and other files forked from omarchy-mobile | MIT, Copyright (c) 2026 Derek Ross, as their headers say |
| `image/pkg/hyprgraphics` | BSD-3-Clause, as upstream |
| `arm64/rootfs/overlay-omarchy/usr/share/t810-omarchy/squeekboard/`, `image/rootfs/overlay/usr/share/t715-omarchy/squeekboard/` | GPL-3.0-or-later, from squeekboard |

## What is not here

No Samsung firmware, blob or decompiled code is in this repository. Any runtime firmware comes from your own tablet (never committed to git):

- the Wi-Fi NVRAM and Bluetooth patch RAM (`nvram_net.txt` and `bcm4358A3_V0096.0163.hcd`), from `/system` (`T810XXS2DTK2`);
- `gpsd` and its libraries, copied from `/system` on the tablet the first time Location goes on;
- camera ISP firmware/tables (`fimc_is_fw2_4h5.bin`) extracted on-device from `/system` (`t810-camera-tables.service`).

Note: `SM-T810` (`gts210wifi`) is a Wi-Fi-only tablet; no cellular modem firmware (`RADIO`), `m9kefs`, or modem EFS NV data exists on this SKU.

The released root image carries no proprietary Samsung Wi-Fi/BT/camera blobs and no SSH key: the installer or first-boot units copy them from the tablet's own SYSTEM partition.

The images hold free software from Arch Linux ARM, Omarchy, omarchy-mobile, Debian (Chromium)
and this repository. Their sources are at those projects. The kernel is `v6.12.114` plus the patches
in `kernel/patches/` (`t810-bringup`, `t810-parity`, `t810-gps`, `t810-charger`,
`t810-camera-af`, `t810-cpufreq`, `t810-power`, `t810-sleep`, `t810-turbo`, `t810-camera-mc`),
built with `gts210wifi` configs (`gts210wifi_daily_defconfig`, plus the arm64 patches in `BruninTech/bnuuyloader-t810`).
The Broadcom Wi-Fi firmware, `brcmfmac4358-pcie.bin`, comes from Arch Linux ARM's
`linux-firmware-broadcom`, with its licence in `/usr/share/licenses/linux-firmware-broadcom/`.

The notes in `research/` and `docs/hardware/` describe what was observed for interoperability from public sources, `T810XXS2DTK2`, `t810.pit`, LineageOS 18.1, and `stage1_tp.img`. They reproduce none of Samsung's code.

Omarchy, Samsung and Galaxy are their owners' names. This project is not affiliated with them, elkir0, or bnuuy.

## AI assistance

In line with upstream (`elkir0/omarchy-tab-s2` and `meowybnuuy/bnuuyloader`), AI coding agent assistance was used to port `omarchy-tab-s2` from `SM-T715` to `SM-T810` (`gts210wifi`), derive `T810XXS2DTK2` DTB/charger/display/audio diffs, strip cellular modem code, adapt Linux host tooling, and update documentation.
