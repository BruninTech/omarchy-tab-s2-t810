# Installing Omarchy in 64 bits on the Samsung Galaxy Tab S2 9.7 Wi-Fi (`SM-T810`)

This guide takes a Samsung Galaxy Tab S2 9.7 Wi-Fi (`SM-T810`, `gts210wifi`) from stock Android to Omarchy 4.5 in
64 bits: you copy the built image to a microSD card or internal storage, flash the installer package with
Odin or Heimdall, and the tablet installs itself. No command to type on the tablet during install.

> **Verification status:** `T810XXS2DTK2` loader forging (`PARAM` / `check-param.py`), `27/27` Unicorn loader cases (`kboot_cases.py`), and offline installer/rootfs suites pass on the host. Physical first-boot install verification on `SM-T810` hardware is still pending.

It is an unofficial port from [elkir0/omarchy-tab-s2](https://github.com/elkir0/omarchy-tab-s2) (`SM-T715`), not affiliated with Omarchy, Omarchy Mobile or Samsung. How it works: [section 7](#7-what-the-installer-does) here, then
[ARM64.md](ARM64.md) and the two repositories it points to.

## Read this first

- **This is a bootloader exploit.** The tablet's signed bootloader only starts 32-bit kernels; the
  64-bit system starts through a loader written into the `PARAM` partition
  ([BruninTech/bnuuyloader-t810](https://github.com/BruninTech/bnuuyloader-t810), ported from
  [elkir0/bnuuyloader](https://github.com/elkir0/bnuuyloader) and
  [bnuuyloader](https://github.com/meowybnuuy/bnuuyloader) by bnuuy). It is made for one
  bootloader, `T810XXS2DTK2`, and checked before anything is written.
- **The Knox warranty bit is blown for good**, by flashing anything unofficial. There is no way
  back from that.
- **Android stops booting.** Its data stays on the internal storage, unused. Back up whatever you
  care about first. This comes with no warranty: you can lose your data and your tablet.
- **Wi-Fi-only device.** `SM-T810` (`gts210wifi`) has no cellular modem hardware, no CP firmware, and no telephony/calling functionality.
- **The installer saves safety backups.** Before it writes `PARAM`, it copies `PARAM` and `EFS`
  to the folder `linux` of the internal storage. Copy them to a computer afterwards
  (section 5).
- **Port status:** Built and verified offline against `T810XXS2DTK2` (`rev 6`); physical first boot on `SM-T810` is still pending.

## 1. What you need

| What | Why |
|---|---|
| A Galaxy Tab S2 9.7 **Wi-Fi**, model **SM-T810** | the target model (`gts210wifi`, Exynos 5433, 9.7" `2048x1536`). LTE (`SM-T715`) and other variants have different panels, partition tables, and bootloaders |
| Firmware **`T810XXS2DTK2`** (Android 7.0) | the loader is calibrated for that `S-Boot 4.0` binary's exact addresses (`T810XXS2DTK2`). On another firmware, flash stock `T810XXS2DTK2` with Odin first (BL/AP/CSC — note Samsung ships no CP package for `SM-T810`): the installer refuses any other bootloader and writes nothing |
| The internal storage **not encrypted** | unless you encrypted it yourself (Settings → Lock screen and security → Encrypt device), it is not. The installer cannot read an encrypted storage, says so, and writes nothing |
| About **13 GB free** on the internal storage | the system's copy (about 6 GB) and a margin |
| A **microSD card** of 8 GB or more, **exFAT** | the image is one file of 6 GB: FAT32 cannot hold it. Cards of 64 GB and up come in exFAT; format a smaller one as exFAT on the computer. Or copy the image to the internal storage instead (section 3) |
| The battery at **30 %** or more | the install writes for about ten minutes; under 30 % it waits for the charger |
| A computer with **Odin** (Windows) or **Heimdall** (Linux, macOS) and the USB cable | to flash the installer once, in download mode |

## 2. Download and check

Build with `arm64/rootfs/build.sh` and `arm64/release/make-release.sh` (or obtain release artefacts for `SM-T810`):

| File | What it is |
|---|---|
| `omarchy-arm64.img.xz` | the 64-bit Omarchy system for `SM-T810`, compressed (unpacked: `omarchy-arm64.img`) |
| `omarchy-arm64.img.sha256` | the image's checksum: the installer refuses an image without it |
| `omarchy-tab-s2-t810-AP.tar.md5` | the installer, for Odin's AP slot (it holds `boot.img` and `recovery.img`) |
| `boot.img`, `recovery.img` | the same installer, for Heimdall |
| `SHA256SUMS` | the checksum of every file |

Unpack the image and check everything:

```bash
xz -dk omarchy-arm64.img.xz
shasum -a 256 -c SHA256SUMS
```

On Linux, `sha256sum -c SHA256SUMS` does the same. On Windows: unpack with 7-Zip, and in
PowerShell `Get-FileHash omarchy-arm64.img` prints the SHA-256 to compare with its line.

## 3. Put the image where the installer finds it

Copy **both** `omarchy-arm64.img` and `omarchy-arm64.img.sha256` into a folder named `linux`:

- **on the microSD card** (the simplest): `linux/omarchy-arm64.img` and
  `linux/omarchy-arm64.img.sha256` on the exFAT card, then put the card in the tablet. The
  installer reads the image from the card, and the card is not changed;
- **or on the internal storage**, while Android still runs: `Internal storage/linux/`, from the
  card with Android's file manager, over MTP from the computer, or with
  `adb push` (over Wi-Fi: Android drops big files over USB). Check that the size on the tablet is
  the size on the computer.

Optional: to log in over SSH, add your public key as `linux/authorized_keys` on the internal
storage (for example your `~/.ssh/id_ed25519.pub`). Without it, SSH stays closed.
On Windows the key is `C:\Users\<you>\.ssh\id_ed25519.pub`, made by `ssh-keygen -t ed25519` in
PowerShell (it is part of Windows 10 since build 1809 and of Windows 11; otherwise *Settings →
System → Optional features → OpenSSH Client*). Copy that file under the name `authorized_keys`,
unchanged: the installer copies it as it is, and a key saved in another encoding is not a key.

## 4. Flash the installer

0. While Android still runs: Settings → About tablet → Software information, tap *Build number*
   seven times; then Settings → Developer options → **OEM unlocking** on. Without it the
   bootloader may refuse the installer ("Custom binary blocked"). Some tablets do not show the
   option at all; download mode then may show an RMM or KG state. Flash anyway: if the
   installer's white text comes up, the bootloader accepted it. If it refuses, flash the stock
   firmware back.
1. Turn the tablet off. Hold **Volume down + Home + Power** until the warning screen, then
   **Volume up**: download mode.
2. Connect the USB cable.
3. **Odin**: put `omarchy-tab-s2-t810-AP.tar.md5` in the **AP** slot and press *Start*.
   **Heimdall**: `heimdall flash --BOOT boot.img --RECOVERY recovery.img`.
4. When Odin says PASS, or Heimdall has finished, the tablet restarts by itself into the
   installer. If it stays in download mode, hold **Volume down + Power** until the screen goes
   black, then let go. The bootloader may start RECOVERY rather than BOOT this first time: both
   hold the installer, so it makes no difference.

## 5. The install

The screen shows, in white text on black:

1. `Omarchy for the Galaxy Tab S2 9.7 (SM-T810), 64 bits: installer`;
2. `Checking the image...` (about two minutes);
3. `Installing Omarchy: N%` (about four minutes);
4. `Writing the loader...`, then `Omarchy is installed. Restarting into it...`.

On the reference tablet the whole install took seven minutes, from the restart into the installer
to the 64-bit desktop. The tablet restarts, shows the boot picture, and Omarchy comes up with its
first-run notifications: the one that asks you to set the tablet up opens the setup (your name, a
real PIN or password in place of the image's placeholder, the AI apps to install, the language of
dictation, your coding agent). Wi-Fi works from the first start: connect from quick settings.

Once Omarchy runs, copy the two backups to a computer and keep them:
`linux/PARAM-stock-backup.img` (your tablet's own PARAM, the way back) and `linux/EFS-backup.img`,
with their `.sha256`. In Omarchy they are under `/run/t810/userdata/media/0/linux/`,
readable by root (`sudo cp`). The image file can be deleted after the first start, from the card
or the internal storage; the log of the install stays next to it: `omarchy-arm64-install.log`.

### Over the USB cable, from Windows

With the USB cable connected, the tablet shows up as one USB device that offers two network
functions, RNDIS and CDC-ECM: nothing to choose. Windows is meant to take the RNDIS one, with
the RNDIS driver it ships (`Rndismp.sys`, in Windows 10 and 11): the device carries the
Microsoft descriptor that tells Windows to, so no driver is downloaded. macOS takes CDC-ECM;
Linux either. The tablet is `172.16.42.1`, and it gives the computer an address by DHCP,
`172.16.42.2` to `172.16.42.10`. In PowerShell:

```powershell
ssh root@172.16.42.1
```

with the key you put in `authorized_keys` (section 3). It answers `yes` to the question about
the host's fingerprint the first time.

This has not been tried on a Windows computer yet: report what *Device Manager* shows under
*Network adapters* if the tablet is not there, or has no address, with the output of
`ipconfig` and of `pnputil /enum-devices /class Net /connected` (an administrator PowerShell).
On the tablet both functions end in one interface, a bridge named `usb0` that has
`172.16.42.1`, so the Omarchy image's firewall (which admits SSH on `usb0`) treats a Windows
computer and a Mac alike ([ROOTFS.md](../arm64/docs/ROOTFS.md), "Network"). One thing is
known: the installer itself brings up RNDIS alone (no CDC-ECM), so a computer connected
during the install sees the tablet disconnect and connect again with both functions when
Omarchy starts.

## 6. When something goes wrong

The installer writes nothing until its checks pass, and PARAM last. A message on screen says what
happened; the install log, when the storage could be written, is `linux/omarchy-arm64-install.log`
on the internal storage. Hold **Volume down + Power** to restart.

| What you see | What it means | What to do |
|---|---|---|
| `This tablet's bootloader is ...; Omarchy needs T810XXS2DTK2` | another firmware | flash the stock `T810XXS2DTK2` firmware with Odin (`BL`, `AP`, `CSC`; no `CP` exists for Wi-Fi-only `SM-T810`), then the installer again. Nothing was written |
| `Omarchy's image was not found` | no `linux/omarchy-arm64.img` on the card or the internal storage | copy it (section 3), restart |
| `... .sha256 is missing` or `The image file is damaged (bad checksum)` | the sidecar is missing, or the copy is incomplete | copy both files again, restart |
| `The internal storage could not be read: is it encrypted?` | an encrypted Android storage | flash the stock firmware, decrypt or reset Android, start again |
| `Not enough free space` | under about 13 GB free | free space from Android (flash the stock firmware back first), or start from a reset tablet |
| `PARAM does not hold the stock image ... that this installer knows`, after lines starting with `PARAM:` | PARAM was changed by something else, or a firmware whose PARAM differs from stock `T810XXS2DTK2` `param.bin`. The `PARAM:` lines say which of its pictures differ from the stock ones, are missing or are not in it, and whether bytes after them are not zero | flash the stock `T810XXS2DTK2` firmware with Odin (`BL` included), then the installer again. Nothing was written |
| `PARAM holds the stock pictures, then N bytes S-Boot does not read` | PARAM holds the stock archive, and older bytes after it that a flash of the firmware left | nothing: the install goes on, the loader has zeros there, and `linux/PARAM-stock-backup.img` keeps PARAM as it was |
| `Battery at N %` | under 30 % | plug the charger in: the install starts by itself at 30 % |
| `Note: this chip's voltage fuses differ from the reference tablet's` | your chip's ASV fuse word is not the reference tablet's (`0x33010008`); the install goes on | report it with the install log: the CPU's voltage tables are the reference chip's ([ARM64.md](ARM64.md)) |
| `Omarchy did not finish starting last time. The tablet restarts and tries again.` | the 64-bit system did not come up: the loader hands two starts back to the installer, then tries again | nothing, at first. If it never comes up, report it with the install log |
| `Charging: N %. Omarchy starts at M %.`, then `Unplug the charger to switch off.` | the tablet was started on a charger with a low battery (S-Boot's charger mode): the installer stays here and charges, instead of starting a system that would drain the empty battery | nothing: it restarts into Omarchy by itself at M %, and switches off if you unplug the charger |
| `Battery at N %, charger connected: starting Omarchy.` | the same start on a charger, with the battery already at M % or more | nothing: Omarchy starts |
| `Charged to N %: starting Omarchy.` | the charge reached M % | nothing: Omarchy starts |
| `Charger unplugged: switching off.` | the charger was unplugged during the charge | nothing: the tablet is off. Plug the charger back in and start it |
| `Rescue: PARAM does not hold Omarchy's loader. Writing it back.` | something changed PARAM | nothing: the installer puts its loader back and restarts |
| A black screen and nothing, at every start | the loader hangs before it can hand back | download mode, then flash `linux/PARAM-stock-backup.img` back to PARAM with Heimdall (`heimdall flash --PARAM PARAM-stock-backup.img`), then the stock firmware |

**Going back to Android**: flash the stock `T810XXS2DTK2` firmware with Odin (BL, AP, CSC — there is no CP on `SM-T810`).
That puts back BOOT, RECOVERY, PARAM and the rest. The `omarchy-arm64` folder and the backups stay
on the internal storage until Android's own reset (or the CSC file, not HOME_CSC) wipes it.

## 7. What the installer does

For whoever wants to know before flashing. The installer is built into `boot.img` and
`recovery.img`: a 32-bit installer kernel paired with this repository's initramfs
(`boot/initramfs/init`, `t810.golden`), with the loader's files from `boot/golden/`. S-Boot starts
it as it would start Android, since PARAM still holds Samsung's stock image. Then, in order, and
each step only once:

1. **Checks, before any write**: S-Boot's version (`androidboot.bootloader` on its command line
   must be `T810XXS2DTK2`), PARAM's first 7340032 bytes (7 MiB out of the 8 MiB `mmcblk0p8` archive of pictures S-Boot shows) must
   have the sha256 of stock `T810XXS2DTK2` `param.bin` (`boot/golden/stock.sha256`), or hold that archive followed by non-zero trailing bytes
   (S-Boot reads only the archive, and the loader zeroes unused slack), the battery, the
   image's checksum, and the image itself (an aarch64 system carrying its kernel). The chip's
   voltage fuses are read and logged (A57 > 1.2 GHz stays gated until on-device ASV validation).
2. **The system**: the image's tree is copied into `omarchy-arm64` at the top of the internal
   storage's partition (USERDATA), then the tablet's own Wi-Fi calibration and Bluetooth firmware (`bcm4358A3_V0096.0163.hcd`)
   from its SYSTEM partition (they are Samsung's, never in the image), and your SSH key if you put
   one there.
3. **The kernel**: Android's `/cache` becomes a 64 MiB file system, and the 64-bit kernel goes into
   a `T8K1` slot behind it in the CACHE partition, read back.
4. **The loader**: PARAM and EFS are copied to `linux/`; the loader is made from **your own**
   PARAM (no PARAM image can be distributed: it holds Samsung's firmware and your tablet's data):
   Samsung's `logo.jpg` is replaced by `boot/golden/logo.jpg` (`kboot-t810-splash`, `2048x1536`), and the result must
   have the matching sha256 in `boot/golden/loader.sha256` before it is written.
   Only those first 7340032 bytes are written; S-Boot keeps data of its own after them.
5. **Restart**: at every start from now on, the loader starts the 64-bit kernel, which boots
   `omarchy-arm64`.

From then on the installer in BOOT and RECOVERY is the system's rescue: if the 64-bit system does
not come up, the loader hands the next starts back to it, which says so and restarts; if PARAM
ever loses the loader, it forges it again from the saved copy.

A start that S-Boot makes in its charger mode (`androidboot.mode=charger`, the tablet plugged in
while off) can come here too. Since 2.1.4, with the battery below 10 %, the installer charges first
instead of starting Omarchy, which would drain the battery again. It shows the level, restarts into Omarchy at 10 %, and switches off if the
charger is unplugged.

To check on a computer what the
installer would write from a PARAM you dumped yourself:
`python3 boot/golden/check-param.py PARAM.img`.

The release is built from this repository: the image with `arm64/rootfs/build.sh`, the release with
`arm64/release/make-release.sh` (the kernel from [BruninTech/bnuuyloader-t810](https://github.com/BruninTech/bnuuyloader-t810)'s
`t810/build-arm64.sh`). Power users who want to do it by hand, step by step: the long route,
[GO-ARM64.md](https://github.com/BruninTech/bnuuyloader-t810/blob/main/t810/docs/GO-ARM64.md).

## 8. From an existing install: the reinstall

A tablet on 2.0.0 already has the loader in PARAM and an installed system, so the 2.0.0 installer
there only acts as the rescue. The installer since 2.1.0 adds a reinstall (from 2.0.0, or from a 2.1 release to a later one), asked by a file named
`reinstall` in the `linux` folder of the internal storage:

1. Copy the new release's `omarchy-arm64.img` and `omarchy-arm64.img.sha256` into `linux/` on a microSD
   card or the internal storage (section 3).
2. Create the file `linux/reinstall` in the internal storage. From the running system:
   `sudo touch /run/t810/userdata/media/0/linux/reinstall`. The reinstall then carries your files
   and settings over (below). To start the new system from scratch instead, write the word `fresh`
   in that file: `echo fresh | sudo tee /run/t810/userdata/media/0/linux/reinstall`.
3. Flash the new release's installer with Odin or Heimdall (BOOT and RECOVERY), as for a first install
   (section 4). The tablet then restarts into your 2.0.0 system as before: the loader starts it,
   and the installer waits in BOOT.
4. Hand the next start to the installer, from the running system:
   `echo '<3>KBOOT: try' | sudo tee /dev/kmsg >/dev/null && sudo systemctl reboot`.
   That line tells the loader that this start did not finish, so it gives the next start to the
   installer. Starting in RECOVERY with the keys does not reach the installer: the loader runs
   there too and starts the 64-bit system.

The installer then checks the image, renames the installed system `omarchy-arm64.previous` (kept,
never deleted: anything in it can be copied from `/run/t810/userdata/omarchy-arm64.previous/...`
later), deletes the `reinstall` file and installs the new system. The loader stays in PARAM, and
the rescue's saved stock PARAM (`var/lib/t810/PARAM-stock.img`) is carried over. A second reinstall refuses while
`omarchy-arm64.previous` exists, and says how to delete it.

Once the new system is in place, the installer copies your files and settings over into it from
`omarchy-arm64.previous`, owners and modes kept. Where both have a file, yours replaces the new
image's; what only the new image has stays. What carries over:

- every home folder (`/home/...`), as it is, the Android apps' data in it included;
- the Wi-Fi networks (`/etc/NetworkManager/system-connections`) and the Bluetooth pairings
  (`/var/lib/bluetooth`);
- the SSH host keys (`/etc/ssh/ssh_host_*`: the tablet keeps its SSH identity) and root's keys
  (`/root/.ssh`);
- the tablet's name, time zone, language and console keymap (`/etc/hostname`, `/etc/localtime`,
  `/etc/locale.conf`, `/etc/vconsole.conf`);
- your password or PIN and root's: their lines of `/etc/shadow`, put in place of the new system's
  (never the whole file);
- what marks the first-run setup as done, so it does not start again: your name and email and its
  other state in your home, and `/etc/sudoers.d/10-wheel`, which the setup writes when you choose
  your PIN (sudo asks for it from then on).

What does not carry over: Android's own system (`/var/lib/waydroid`: set Android up again,
section 9), the list of installed packages (the new system has the new release's: install your
extras again), the logs, and the caches outside your home. All of it stays in
`omarchy-arm64.previous`. The screen says when the copy starts and whether everything was carried
over. Each path copied is named in the install log, `linux/omarchy-arm64-install.log`; a path that
could not be copied is named there too, the reinstall goes on without it, and the screen says
that some settings were not carried over.

With the word `fresh` in `linux/reinstall`, nothing of yours carries over: the new system starts
with the first-run setup again, and your files and settings stay in `omarchy-arm64.previous`.

The internal storage needs room for the new system next to the one kept, about 6 GB, plus the size
of what carries over (your home folders, mostly; nothing with `fresh`). The image can stay on the
microSD card. The installer checks the space first and writes nothing when it is short; the
message then says that `fresh` installs without the copy. If the install stops before the new
system is in place, the kept one is put back and the tablet restarts into it; if it stops after
that, the installer goes on with the new system the next time it runs, and still copies your files
and settings over.
Right after the reinstall the installer shows up once more, says
that Omarchy did not finish starting last time, and restarts by itself after 30 seconds: the loader
still counts the start you handed over. The start after that is the new system.

## 9. Android apps

Opt-in: the image ships Waydroid dormant. `sudo t810-android-setup all`
downloads Waydroid 1.6.3's `waydroid_arm64` images on the tablet — LineageOS 20 (Android 13), the
VANILLA system and the MAINLINE vendor — and sets everything up. Android draws on
the GPU through Panfrost (OpenGL ES 3.1), and both 64-bit (arm64-v8a) and 32-bit (armeabi-v7a)
apps install. An Android tile in the quick settings starts and stops the session.
With Google Play: `sudo t810-android-setup all --gapps`, on a tablet where Android was not set up
yet. Once Android has started, `sudo t810-android-setup google-id`
prints the device's ID: register it at https://www.google.com/android/uncertified, then sign in
to the Play Store.

**After a reinstall**, set Android up again: its own system does not carry over (section 8), while
your home folder, the Android apps' data in it included, does. Run `sudo t810-android-setup all`
(or `all --gapps`). Before each start of the Waydroid service the image points Waydroid at
the GPU again, since the GPU's device node can change its number from one boot to the next.

## 10. Sleep and the lock screen

The tablet suspends to RAM a minute after the screen goes dark, on battery only — never on
external power, or while a remote (ssh) login is open, audio plays, or the hotspot runs.
Before sleep the Wi-Fi/Bluetooth chip is powered down (`t810-wifi-guard off`); after wake
it comes back (`t810-wifi-guard recover`). Wake sources: the Power and Home keys, the cover,
plugging a cable, the RTC alarm. While it sleeps there is no Wi-Fi and no Bluetooth (`SM-T810`
has no cellular modem).

Omarchy locks the session before every sleep, and the lock asks for the password or PIN set in the
first-run setup. Until you set one, it is the image's placeholder `changeme`, which has letters:
on the lock screen, switch the number pad to letters. Set a real PIN or password in the setup.
