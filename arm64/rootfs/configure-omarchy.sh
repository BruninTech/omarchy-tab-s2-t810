#!/bin/bash
# configure-omarchy.sh — step 12 of the Dockerfile, the Omarchy image: what
# the base image's configure-base.sh did for a system that boots, done again
# for the desktop: the touch layer's overlay, the patches to omarchy-settings,
# mpv's include of the MFC settings (/etc/mpv/t810-video.conf), SDDM autologin, Omarchy's system setup leaves, units, the firewall, Omarchy's
# user setup and the per-user tablet settings.
#
# Adapted from omarchy-tab-s2/image/rootfs/configure-system.sh
# (read-only): its second half, after "display". Left out of it, and why:
#   t810-power-profile, t810-power-guard   they scale CPU and GPU frequencies:
#     the kernel's business under the owner's rules (CPUFREQ.md), and the
#     arm64 kernel has none of it yet; power-profiles-daemon is not installed
#     either.  60-t810-big-cores.rules is in overlay-omarchy since 2026-11-27:
#     the arm64 kernel has the A57 hot-unplug (smp_exynos5433.hotplug=1);
#   60-t810-wifi-aspm.rules, modprobe.d/t810-brcmfmac.conf   written for the
#     arm32 kernel's brcmfmac and regulators;
#   t810-modem, omatel-agent, omaphone, omamessages   omitted (Wi-Fi-only SM-T810).
set -euo pipefail

export SYSTEMD_OFFLINE=1
B=/usr/share/t810-arm64/build
S=/usr/share/t810-omarchy
. /t810/user.env
U="$T810_USER"
SESSION=omarchy.desktop

log() { printf 'configure-omarchy: %s\n' "$*"; }
die() { printf 'configure-omarchy: ERROR: %s\n' "$*" >&2; exit 1; }
record() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$B/omarchy.tsv"; }

mkdir -p "$B"
: > "$B/omarchy.tsv"
[ "$(id -u "$U")" = 1000 ] || die "$U is not uid 1000 (configure-base.sh did not run)"
pacman -Q omarchy >/dev/null 2>&1 || die "omarchy is not installed"

# --- overlay-omarchy --------------------------------------------------------
log "overlay-omarchy"
(cd /t810/overlay-omarchy && find . -type f -print) | sort | while IFS= read -r f; do
    f="${f#./}"
    install -D -m "$(stat -c %a "/t810/overlay-omarchy/$f")" "/t810/overlay-omarchy/$f" "/$f"
done
record "overlay-omarchy" ok "$(find /t810/overlay-omarchy -type f | wc -l) files"

# --- omarchy-settings patches -----------------------------------------------
# Omarchy Mobile's applier (omamobile-omarchy) patches only the omarchy
# package's files. omarchy-settings's are patched here, once: the package is
# held by IgnorePkg (finalize.sh), so no upgrade overwrites them. Each patch
# says why in its header; one that does not apply exactly stops the build.
log "omarchy-settings patches"
v="$(pacman -Q omarchy-settings 2>/dev/null)"
[ "$v" = "omarchy-settings 4.5.0-3" ] || die "omarchy-settings is '${v:-not installed}', not 4.5.0-3: check patches-omarchy-settings/ against it"
n=0
for p in /t810/patches-omarchy-settings/*.patch; do
    patch --forward --fuzz=0 --no-backup-if-mismatch -p1 -d /usr/share/omarchy -i "$p" >/dev/null \
        || die "$(basename "$p") does not apply to $v"
    n=$((n + 1))
done
python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' \
    /usr/share/omarchy/default/input-methods/typing_setup.py || die "the patched typing_setup.py does not parse"
record "omarchy-settings patches" ok "$n applied to $v"

# --- mpv: hardware decoding on the MFC ----------------------------------------
# mpv reads one system-wide file, /etc/mpv/mpv.conf: omarchy-settings's
# (hwdec=auto-safe, which leaves V4L2 decoders out). The image's settings
# are overlay/'s /etc/mpv/t810-video.conf (hwdec=v4l2m2m-copy, the codecs,
# yt-dlp's format, FFmpeg's buffers), read through an include= line at the
# end of Omarchy's file: after its hwdec=, before the user's
# ~/.config/mpv/mpv.conf. omarchy-settings is held by IgnorePkg
# (finalize.sh), so no upgrade drops the line. docs/image/VIDEO-DECODE.md.
log "mpv: include /etc/mpv/t810-video.conf"
mc=/etc/mpv/mpv.conf
[ -f /etc/mpv/t810-video.conf ] || die "no /etc/mpv/t810-video.conf (overlay/, configure-base.sh)"
[ -f "$mc" ] || die "no $mc ($v ships it)"
if ! grep -qx 'include=/etc/mpv/t810-video.conf' "$mc"; then
    printf '%s\n' '' '# SM-T810: decode on the MFC (omarchy-tab-s2, docs/image/VIDEO-DECODE.md)' \
        'include=/etc/mpv/t810-video.conf' >> "$mc"
fi
[ "$(tail -n 1 "$mc")" = 'include=/etc/mpv/t810-video.conf' ] || die "$mc does not end with the include= line"
record "mpv" ok "$mc ends with include=/etc/mpv/t810-video.conf ($(grep -E '^hwdec=' /etc/mpv/t810-video.conf))"

# The image's language, time zone and first keyboard layout (the on-screen
# keyboard's), for omarchy-user-setup.sh.
install -d -m 0755 "$S"
printf 'T810_LANG=%s\nT810_TZ=%s\nT810_XKB=us\n' "$T810_LANG" "$T810_TZ" > "$S/locale.env"
chmod 0644 "$S/locale.env"

# --- display ----------------------------------------------------------------
# Aquamarine must drive exynos-drm (the panel), not panfrost (render only). By
# path, not by number: on the 32-bit kernel exynos-drm is card0, on arm64 the
# probe order makes panfrost card0 and exynos-drm card1 (card0 there: Hyprland
# "CBackend::create() failed!", tablet 2026-11-25). Also in
# sddm.service.d/10-t810-aq-drm.conf (overlay-omarchy) and in
# ~/.config/uwsm/env (omarchy-user-setup.sh).
touch /etc/environment
sed -i '/^AQ_DRM_DEVICES=/d' /etc/environment
echo 'AQ_DRM_DEVICES=/dev/dri/by-path/platform-exynos-drm-card' >> /etc/environment
record "AQ_DRM_DEVICES" ok "/dev/dri/by-path/platform-exynos-drm-card"

# --- Omarchy's system setup -------------------------------------------------
log "Omarchy system setup leaves"
bash /t810/omarchy-system-setup.sh "$B/omarchy-system.tsv"

# Groups Omarchy's setup records for the user.
if [ -s /var/lib/omarchy/provisioning/groups ]; then
    while IFS= read -r g; do
        [ -n "$g" ] && getent group "$g" >/dev/null 2>&1 && usermod -aG "$g" "$U"
    done < /var/lib/omarchy/provisioning/groups
fi
record "user's groups" ok "$(id -nG "$U")"

# --- units ------------------------------------------------------------------
log "units"
systemctl enable usb-rndis.service sshd.service sddm.service \
    t810-shutdown-log.service t810-pstore-shutdown.service t810-vendor-firmware.service
systemctl set-default graphical.target >/dev/null

# Touch layer P1: the Power and Home keys and the cover, and the on-screen
# keyboard, for every user's graphical session (/etc/systemd/user/t810-{keys,
# squeekboard}.service from overlay-omarchy).
[ -x /usr/local/bin/t810-keys ] || die "no /usr/local/bin/t810-keys"
[ -x /usr/local/bin/t810-animations ] || die "no /usr/local/bin/t810-animations"
[ -x /usr/bin/squeekboard ] || die "no /usr/bin/squeekboard"
[ -x /usr/local/bin/t810-sdcard ] || die "no /usr/local/bin/t810-sdcard"
[ -x /usr/local/bin/t810-rotate ] || die "no /usr/local/bin/t810-rotate"
systemctl --global enable t810-keys.service t810-squeekboard.service t810-idle.service \
    t810-update-check.timer t810-animations.path t810-animations.service t810-sdcard.service
record "units" ok "sshd, sddm, usb-rndis; for every session: t810-keys, t810-squeekboard, t810-idle, t810-sdcard, t810-animations, t810-update-check.timer; graphical.target"

# Android (Waydroid) session: does nothing on a system without Waydroid because of its ConditionPathExists= checks.
[ -x /usr/local/bin/t810-android ] || die "no /usr/local/bin/t810-android"
[ -x /usr/local/sbin/t810-android-setup ] || die "no /usr/local/sbin/t810-android-setup"
[ -x /usr/local/bin/waydroid ] || die "no /usr/local/bin/waydroid"
[ -f /usr/local/lib/t810-android/launchd.py ] || die "no /usr/local/lib/t810-android/launchd.py"
systemctl --global enable t810-android.service
systemctl --global enable t810-android-launchd.service
# Keep waydroid-container.service disabled until the user runs `sudo t810-android-setup all`.
systemctl disable waydroid-container.service || true

# Omarchy 4.5's migration hold list, for an in-place Omarchy upgrade later
# (t810-omarchy-migrations-hold, overlay-omarchy): a fresh image marks every
# shipped migration done for the user (omarchy-user-setup.sh).
install -D -m 0644 /t810/omarchy-migrations.hold "$S/omarchy-migrations.hold"
[ -x /usr/local/bin/t810-omarchy-migrations-hold ] || die "no /usr/local/bin/t810-omarchy-migrations-hold"
record "migration hold list" ok "$S/omarchy-migrations.hold: $(grep -c '^[0-9]*\.sh' "$S/omarchy-migrations.hold") migrations, for t810-omarchy-migrations-hold"

# omamobile-setup-user ran at build time (omarchy-user-setup.sh). It would run
# again at every login before the compositor: masked to keep the session's
# start short; on a persistent root a new package's steps are run by hand, as
# the user, with omamobile-setup-user.
systemctl --global mask omamobile-setup-user.service

# Omarchy's default theme asks for the Yaru-grey icons, which ALARM's
# yaru-icon-theme does not ship: GTK then falls back to hicolor.
[ -e /usr/share/icons/Yaru-grey ] || ln -s Yaru /usr/share/icons/Yaru-grey

# Bluetooth: Omarchy's hardware/bluetooth.sh leaf enables bluetoothd; make
# sure of it. The controller's address comes from t810-bt-addr@hciN.service,
# pulled in by its udev rule (overlay-omarchy).
if pacman -Q bluez >/dev/null 2>&1; then
    systemctl enable bluetooth.service
    [ -x /usr/local/sbin/t810-bt-addr ] || die "no /usr/local/sbin/t810-bt-addr"
    command -v btmgmt >/dev/null || die "no btmgmt (bluez-utils), which t810-bt-addr needs"
    [ -f /usr/lib/systemd/user/bt-agent.service ] \
        || die "no /usr/lib/systemd/user/bt-agent.service: check its drop-in still applies"
    record "Bluetooth" ok "bluetoothd enabled; t810-bt-addr@hciN by its udev rule; Omarchy's auto-accept pairing agent skipped"
else
    record "Bluetooth" "not installed" "no bluez"
fi

# Wi-Fi-only SM-T810: no cellular modem stack or ModemManager facade.
if [ -e /usr/lib/systemd/system/ModemManager.service ]; then
    systemctl mask ModemManager.service dbus-org.freedesktop.ModemManager1.service 2>/dev/null || true
fi
# The cameras (t810-camera, libcamera, omacam, since the arm64 kernel has the
# t810-camera driver): the package's scriptlet enables t810-camera-tables.service
# already; enabled here as well. That unit makes the sensors' mode tables once,
# on the tablet, from its own ISP firmware on the SYSTEM partition — they are
# Samsung's data and are in no package and no image — and binds the sensors, so
# /dev/video0 and /dev/video1 appear.
if pacman -Q t810-camera >/dev/null 2>&1; then
    systemctl enable t810-camera-tables.service
    record "cameras" ok "t810-camera $(pacman -Q t810-camera | cut -d' ' -f2), libcamera $(pacman -Q libcamera | cut -d' ' -f2), omacam $(pacman -Q omacam | cut -d' ' -f2); t810-camera-tables.service enabled (tables made on the tablet)"
else
    record "cameras" "not installed" "no t810-camera"
fi
# The Wi-Fi guard and the sleep (docs/image/ROOTFS.md, "Battery saver" and
# "Sleep", with its paragraph "In 64 bits"; the files are overlay/'s, as on
# the 32-bit image). t810-wifi-guard watches for the BCM4358's failed Wi-Fi
# starts and power-cycles the whole Wi-Fi/Bluetooth chip; its `off` is what
# the sleep powers the chip down with. t810-sleep suspends the tablet to RAM
# once its screen has been dark for a minute on battery; its prepare unit
# powers the Wi-Fi/Bluetooth chip down and arms the kernel's sleep before each
# suspend, and brings it back after it. The base image masks
# suspend.target and sleep.target (configure-base.sh): this image unmasks
# them, as the 32-bit image keeps them, and t810-sleep masks them itself,
# until the next boot, on a kernel without the system sleep. The
# hibernation targets stay masked.
[ -x /usr/local/sbin/t810-wifi-guard ] || die "no /usr/local/sbin/t810-wifi-guard"
systemctl enable t810-wifi-guard.service
[ -x /usr/local/sbin/t810-sleep ] || die "no /usr/local/sbin/t810-sleep"
systemctl enable t810-sleep.service t810-sleep-prepare.service
systemctl unmask suspend.target sleep.target
record "sleep" ok "t810-wifi-guard and t810-sleep enabled, t810-sleep-prepare wanted by sleep.target; suspend.target and sleep.target unmasked, hibernation masked"

# suspend.target and sleep.target unmasked; hibernation masked.

# ufw on, nothing in but SSH and DHCP on the USB cable: the rules are
# overlay-omarchy's /etc/ufw/user*.rules. Omarchy's config/firewall.sh is
# skipped by omarchy-system-setup.sh: it would close usb0, the way in.
[ -s /etc/ufw/user.rules ] && [ -s /etc/ufw/user6.rules ] || die "no ufw rules in overlay-omarchy"
sed -i 's/^ENABLED=.*/ENABLED=yes/' /etc/ufw/ufw.conf
systemctl enable ufw.service
record "firewall" ok "ufw: SSH (22) and DHCP (67) on usb0 only"

# --- UPower: power off at a critical battery, never suspend ------------------
# A charger that gives less than the system draws (a computer's USB port
# gives 450 mA) leaves the battery discharging, so UPower acts while "on
# battery" even with the charger online. At 2 % it suspended the tablet and
# the suspend died in memory errors (2026-11-27). Power off instead: the
# installer in BOOT charges an empty tablet in S-Boot's charger mode, then
# restarts into Omarchy at 10 % (2.1.4).
up=/etc/UPower/UPower.conf
[ -f "$up" ] || die "no $up (upower is not installed)"
sed -i -e 's/^CriticalPowerAction=.*/CriticalPowerAction=PowerOff/' \
       -e 's/^PercentageAction=.*/PercentageAction=3/' "$up"
grep -qx 'CriticalPowerAction=PowerOff' "$up" \
    || die "$up has no CriticalPowerAction=PowerOff after the edit"
grep -qx 'PercentageAction=3' "$up" \
    || die "$up has no PercentageAction=3 after the edit"
record "UPower" ok "critical battery powers off at 3 % (CriticalPowerAction=PowerOff, PercentageAction=3), never suspends"

# Omarchy's first-boot provisioning (user creation on tty1) must never run:
# the user exists already and it would hold tty1 before SDDM.
rm -f /var/lib/omarchy/provisioning/pending
ln -sfn /dev/null /etc/systemd/system/omarchy-provision-owner.service

# No Plymouth screen at shutdown: one hand-over of the display less while the
# session ends (the owner's image: black screens after such hand-overs on
# 2026-10-29).
systemctl mask plymouth-reboot.service plymouth-poweroff.service \
    plymouth-halt.service plymouth-kexec.service

# Periodic index and keyring jobs: their results are lost at each reboot of a
# RAM-overlay image (updatedb and mandb ran at build time).
systemctl mask plocate-updatedb.timer man-db.timer archlinux-keyring-wkd-sync.timer

# --- SDDM autologin ---------------------------------------------------------
log "SDDM autologin: $U into $SESSION"
[ -f "/usr/local/share/wayland-sessions/$SESSION" ] \
    || [ -f "/usr/share/wayland-sessions/$SESSION" ] \
    || die "no $SESSION session file"
install -d -m 0750 /etc/sddm.conf.d
cat > /etc/sddm.conf.d/autologin.conf <<EOS
# SM-T810 arm64 image: log the user straight into Omarchy's session
# ($SESSION, from omarchy-settings). Relogin: the tablet has no keyboard for
# SDDM's greeter, so SDDM logs in again if the session ends.
[Autologin]
User=$U
Session=$SESSION
Relogin=true
EOS
chmod 0644 /etc/sddm.conf.d/autologin.conf
install -d -m 0750 -o sddm -g sddm /var/lib/sddm
printf '[Last]\nSession=%s\nUser=%s\n' "$SESSION" "$U" > /var/lib/sddm/state.conf
chown -R sddm:sddm /var/lib/sddm

# --- the user's home, from Omarchy's /etc/skel ------------------------------
# The base image made it from ALARM's /etc/skel. omarchy-settings has since
# put Omarchy's own files there (.config/hypr/*.lua, ...): the home is made
# again from it, as useradd -m would, before Omarchy's user setup fills it.
log "home of $U from Omarchy's /etc/skel"
key=/t810/ssh/authorized_keys
rm -rf "/home/$U"
cp -a /etc/skel "/home/$U"
chmod 0700 "/home/$U"
chown -R "$U:$U" "/home/$U"
if [ -s "$key" ]; then
    install -d -m 0700 -o "$U" -g "$U" "/home/$U/.ssh"
    install -m 0600 -o "$U" -g "$U" "$key" "/home/$U/.ssh/authorized_keys"
fi
record "home" ok "from Omarchy's /etc/skel$( [ -s "$key" ] && echo ', with the SSH key')"

# --- Omarchy's user setup and the tablet's per-user settings ----------------
log "Omarchy user setup as $U"
bash /t810/omarchy-user-setup.sh "$B/omarchy-user.tsv"

log "done"
