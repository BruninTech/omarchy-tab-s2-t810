# T810 arm64 image: what is on this system

An Arch Linux ARM **aarch64** system for the Samsung Galaxy Tab S2 9.7 Wi-Fi
(SM-T810 / gts210wifi, Exynos 5433): Omarchy 4.5 with the Omarchy Mobile touch shell,
built by `omarchy-tab-s2-t810`'s `arm64/rootfs/build.sh` (ported from
`elkir0/omarchy-tab-s2` SM-T715). Physical first-boot runtime testing on `SM-T810`
is still pending; build and off-device suites are documented in `arm64/docs/ROOTFS.md`
in https://github.com/BruninTech/omarchy-tab-s2-t810.

* Which image this is, and when it was built: `/usr/share/t810-arm64/IMAGE`.
* What is inside: `/usr/share/t810-arm64/MANIFEST.image`.
* The smoke check, to run again here: `/usr/lib/t810-arm64/smoke-check`.

## The user and the placeholders (change them)

* The user is `alarm` (uid 1000, in wheel: sudo without a password until a
  PIN is set), as on the owner's armv7h tablet; SDDM logs it into Omarchy
  (`/etc/sddm.conf.d/autologin.conf`, `omarchy.desktop`). Its password is the
  build's PLACEHOLDER, `changeme` (not ALARM's `alarm`; build.sh `--password`
  gives another). Change it (`passwd`, or System > PIN: `omamobile-set-pin`).
* root is locked; ssh accepts keys only. Without a key nobody can log in
  over ssh: rebuild with `build.sh --ssh-pubkey FILE`.
* The Wi-Fi NVRAM and the Bluetooth patch RAM (`bcm4358A3_V0096.0163.hcd`) are not in the image. They come
  from the tablet's own SYSTEM partition at the first boot
  (`t810-vendor-firmware.service`), or were staged by the owner.
  `/usr/share/t810-arm64/VENDOR-FILES-MISSING` says which are missing.

## The watchdog and the boot mark (the loader's design)

The loader arms the SoC watchdog before it starts the kernel and the kernel
never feeds it (`s3c2410_wdt.tmr_atboot=1 watchdog.handle_boot_enabled=0`).

* `t810-watchdog-keeper.service` feeds the watchdog every 5 s from early in
  the boot (before `basic.target`). It is the only thing that does. If it
  dies it is restarted within a second. It never starts a watchdog the kernel
  left stopped.
* `t810-kboot-mark.service` writes `KBOOT: up` into the kernel log (mirrored
  into S-Boot's RAM ring by the console) once `sshd.service` and
  `usb-rndis.service` are active (it requires both, and the keeper): the
  owner can reach the system. At the next boot the loader reads it: no mark
  means the attempt failed, and it hands back to S-Boot for that one boot. No
  mark without a watchdog device in the kernel, nor if the keeper cannot run:
  a marked boot that is then reset for lack of feeding would be retried for
  ever.

## Bring-up knobs (kernel command line)

* `t810.kbootmark=0`: the mark never runs. Every next boot goes back to
  S-Boot, which starts BOOT (the installer's rescue on a tablet installed
  from a release), whatever this one did.
* `t810.return=MIN`: `t810-return.timer` (enabled at each boot by
  `/etc/systemd/system-generators/t810-return-generator`, only with the
  knob) reboots the tablet MIN minutes (1 to 1440; anything else: 10) after
  the boot, unless `/run/t810-stay` exists then: `touch /run/t810-stay` keeps
  this boot. With `t810.kbootmark=0` that reboot lands in BOOT.
  Without the knob nothing happens.

To look at a broken boot without being reset: boot the kernel **without**
`s3c2410_wdt.tmr_atboot=1` (the driver then stops the watchdog at its probe),
or, from an emergency shell in time: `systemctl start t810-watchdog-keeper`.
To stop the watchdog on a running system, for a test:
`systemctl kill -s USR1 t810-watchdog-keeper`.

## Getting in over USB

`usb-rndis.service` brings up one USB network gadget with two functions, RNDIS
and CDC-ECM (`auto` in `/etc/usb-rndis/function`, the default), so that
Windows, macOS and Linux each find one they have a driver for, with nothing
to set. The two functions are two interfaces on the tablet, `ecm0` and
`rndis0`, and both are ports of a bridge named `usb0`: the tablet is
`172.16.42.1` on the bridge, whichever function the host brings up, and the
host gets `172.16.42.2`-`10` by DHCP. The address is there from boot, with or
without a computer on the cable.

| Host | What it brings up | The port on the tablet |
|---|---|---|
| Windows 10, 11 | RNDIS (the gadget carries Microsoft's OS descriptors); not yet tried on a Windows PC | `rndis0` |
| macOS | CDC-ECM | `ecm0` |
| Linux | both; `cdc_ether` and `rndis_host` | `ecm0`, `rndis0` |

`ip link` shows `usb0` (the bridge, with `172.16.42.1`), and below it `ecm0`
and `rndis0`, the one the host uses with a carrier. The bridge's address is
`a6:bf:b3:3c:ae:98` at every boot. dnsmasq, the firewall's rules and
NetworkManager's unmanaged list all name `usb0`, so the firewall lets ssh
(22) and DHCP (67) in from a Mac and from a Windows PC alike.

It needs the kernel's USB gadget support (configfs, the Exynos USB 3.0 DRD
controller, the RNDIS and ECM functions) and its bridge (`CONFIG_BRIDGE`).
Without either the unit fails and says which in `journalctl -u usb-rndis`;
the tablet is then reachable over Wi-Fi only.

To go back to one function: `ecm` or `rndis` in `/etc/usb-rndis/function`,
then `systemctl restart usb-rndis.service`. The script removes the bridge,
takes the gadget in place down and builds the one the file asks for, whose
single interface is `usb0` again (the host sees the tablet disconnect and
connect again); at boot nothing is taken down.

## Not here

What differs on `SM-T810`:

* `SM-T810` is Wi-Fi-only (`gts210wifi`): the entire cellular modem stack (`sec_modem_v1`,
  `t715-modem`, `omatel-agent`, `omaphone`, `omamessages`, cellular UI tiles) is removed.
* A57 cores above 1.2 GHz remain gated until physical `SM-T810` thermal/ASV validation.
* `t810-power-profile` and its guard are left out in favor of kernel thermal/freq scaling.
* GPS (`gps.dts` / `t715-gps`) and fingerprint remain unported pending physical verification.

See the build's documentation, `arm64/docs/ROOTFS.md`.
