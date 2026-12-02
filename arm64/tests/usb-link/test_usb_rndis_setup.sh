#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2086,SC1090,SC1091
#   SC2016: the stand-ins are text; their variables expand when they run
#   SC2086: KERNEL_FUNCTIONS and the scenario pairs are lists, split on purpose
#   SC1090, SC1091: the stand-ins source the kernel model, a file this test
#   writes when it runs
# test_usb_rndis_setup.sh — off-device test of the 64-bit image's USB link
# gadget: arm64/rootfs/overlay/usr/local/sbin/usb-rndis-setup, the function
# file /etc/usb-rndis/function and NetworkManager's unmanaged file
# etc/NetworkManager/conf.d/10-usb-rndis-unmanaged.conf.
#
# The script runs with its logic untouched on a fake configfs.  It names the
# kernel's paths itself (/sys/kernel/config, /sys/class, /etc/usb-rndis), so
# a copy is made with the three prefixes replaced by a temporary directory,
# and the copy is checked to hold no kernel path outside them.  What the
# kernel does is modelled where the script meets it, by stand-ins for the
# commands it runs (first in PATH) and by the plain directories, links and
# files it tests with the shell's own [ ]:
#   - the gadget is bound by the write to its UDC: one network interface
#     appears per function linked into the configuration, in the order of
#     the links, named from the function's ifname (ecm%d gives ecm0, rndis%d
#     rndis0), down and without a carrier; writing an empty UDC unbinds, and
#     the interfaces are gone;
#   - a function's ifname and dev_addr are the link's: the kernel raises the
#     options' refcnt when a usb_function is made for the instance, at the
#     link (f_ecm.c, ecm_alloc), and its store returns -EBUSY from then on
#     (u_ether_configfs.h).  The model freezes them there: a write after is
#     lost.  Once bound, ifname reads the name the kernel gave (u_ether.c,
#     gether_get_ifname);
#   - a function the kernel does not have (ncm, here) cannot be created, and
#     one it has comes with what the kernel puts there (rndis with its OS
#     descriptor interface, an empty compatible ID; ecm with none);
#   - a function instance links into a configuration once, and os_desc names
#     one configuration per gadget: a second link is refused;
#   - replacing a link (ln -sfn) removes it first, and removing a link
#     unbinds the gadget, as configfs's drop_link does;
#   - the attributes answer as the kernel's show functions do: qw_sign as
#     7 UTF-16 units converted (the text, NULs to 7, a newline), the
#     compatible ID as exactly 8 bytes, the carrier only while the interface
#     is up;
#   - no interface has a carrier until a host is plugged and has brought its
#     function up (the scenario's plug: ecm, rndis, both, none), and nothing
#     tells user space when one does: the kernel notifies its netdevice
#     chain and rtnetlink, not udev (net/core/dev.c, netdev_state_change).
#     Nothing runs the script on a carrier, and no script step exists for
#     it;
#   - a bridge (ip link add ... type bridge) has the bridge directory sysfs
#     gives one; a port has a master link to it (../BRIDGE); the bridge's
#     carrier is up when a port of it that is up has its carrier (net/bridge/
#     br_if.c, br_port_carrier_check), and a port is up as soon as its
#     carrier is, STP being off;
#   - ip link del of the bridge frees its ports of it (br_del_if).
# What is not modelled: the kernel's refusals of a bound gadget's UDC write,
# which the redirections hide; a script that relies on one is caught by what
# it reads next.
# The script writes the kernel's attributes with redirections, which no
# stand-in sees, so every stand-in first compares the UDC file with what was
# last seen and binds or unbinds then; the stand-in for sleep, which the
# script calls in its wait for the interfaces and nowhere else, is what
# brings them there.
#
# What is checked: for "auto", the gadget it writes (functions, the
# configuration and its links in their order, the OS descriptors byte for
# byte, the names written before the link and the bind), and the bridge
# usb0 over ecm0 and rndis0 that carries 172.16.42.1 from boot, with or
# without a host; a Mac, a Windows PC, a Linux host (each brings its port
# up, the address never moves); a second run (nothing rebuilt); the bridge
# gone first when the function changes, and back when it changes back; no
# udev rule on a carrier change; NetworkManager's three names; the
# firewall's usb0 rules.  For "ecm" and "rndis": the gadget, the bind and
# the address of the script as it was before "auto" (the tree's HEAD), run
# through the same fixture, and a second run that keeps the gadget bound.
# The function file's default, a kernel without one of the functions.
#
# In the style of tests/sleep/test_t810_wifi_guard.sh.
#
# Usage: arm64/tests/usb-link/test_usb_rndis_setup.sh (or run.sh there)
# Prints "ok - ..." per group, "PASS" at the end; exit 1 on the first
# failure (with the trace and the log).  Needs bash 3.2 or later and
# python3; nothing outside a temporary directory.
set -euo pipefail

# here: arm64/; top: the repository.
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
R="$here/rootfs/overlay"
SRC="$R/usr/local/sbin/usb-rndis-setup"
RULE="$R/etc/udev/rules.d/75-usb-rndis-carrier.rules"
FUNCFILE="$R/etc/usb-rndis/function"
[ -f "$SRC" ] || { echo "SETUP ERROR: no $SRC" >&2; exit 2; }

d=$(mktemp -d "${TMPDIR:-/tmp}/t810-usblink-test.XXXXXX")
t=$(cd -- "$d" && pwd)          # normalised: no double slash, paths compare
cleanup() { rm -rf "$d"; }
trap cleanup EXIT

# The real tools, by absolute path, found once before any stand-in exists:
# the stand-ins shadow some of these names (they are first in PATH when the
# script runs), and a stand-in must not call itself.  Exported: the
# stand-ins, and the kernel model they source, use them too.
for _n in cat ls mkdir rm mv ln rmdir cp sleep grep find sort sed tr awk readlink od seq; do
    _p=$(command -v "$_n") || { echo "SETUP ERROR: no $_n on this machine" >&2; exit 2; }
    export "REAL_$(printf '%s' "$_n" | tr '[:lower:]' '[:upper:]')=$_p"
done
unset _n _p
LS="$REAL_LS"; MKDIR="$REAL_MKDIR"; RM="$REAL_RM"; CAT="$REAL_CAT"

fail() {
    printf 'not ok - %s\n' "$1" >&2
    echo "--- trace" >&2; "$CAT" "$t/trace" 2>/dev/null || true
    echo "--- log" >&2; "$CAT" "$t/log" 2>/dev/null || true
    echo "--- output" >&2; "$CAT" "$t/out" 2>/dev/null || true
    echo "--- gadget tree" >&2
    (cd -- "$t/root/sys/kernel/config/usb_gadget" 2>/dev/null && "$REAL_FIND" . | "$REAL_SORT") >&2 || true
    exit 1
}

# --- the copy of the script: the kernel's paths in the fixture ------------------------
root="$t/root"
$MKDIR -p "$root"
"$REAL_SED" -e "s|/sys/kernel/config|$root/sys/kernel/config|g" \
            -e "s|/sys/class|$root/sys/class|g" \
            -e "s|/etc/usb-rndis|$root/etc/usb-rndis|g" \
            "$SRC" > "$t/setup"
# Every kernel path in the copy is under the fixture's root (comments keep
# theirs: they do nothing).  Checked the strict way: with the root's paths
# removed, none is left.
command python3 -I -c '
import sys
text, root = open(sys.argv[1]).read(), sys.argv[2]
for n, line in enumerate(text.splitlines(), 1):
    if line.lstrip().startswith("#"):
        continue
    rest = line.replace(root + "/sys/", "").replace(root + "/etc/usb-rndis", "")
    if "/sys/" in rest or "/etc/usb-rndis" in rest:
        print(n, line.strip())
        sys.exit(1)
' "$t/setup" "$root" || fail "the copy of the script holds a kernel path outside the three prefixes (above): a new path in usb-rndis-setup"
G="$root/sys/kernel/config/usb_gadget/g1"     # the gadget
NET="$root/sys/class/net"
UDC_DIR="$root/sys/class/udc"
ETC="$root/etc/usb-rndis"
ST="$t/state"                                  # what the script cannot write
UDC="musb-hdrc.0.auto"
host=none                                      # the function the host brought up
export t host G NET UDC_DIR ST root

# --- the kernel model (one file, sourced by every stand-in) ---------------------------
$MKDIR -p "$t/bin" "$t/kernel"
$CAT > "$t/bin/.kernel" <<'KERNEL'
# The fake kernel of test_usb_rndis_setup.sh: sourced by every stand-in.
# The real tools are in REAL_*, and t, root, host, G, NET, UDC_DIR and ST
# are the fixture's, all exported by the test.
: "$t" "$root" "$host" "$G" "$NET" "$UDC_DIR" "$ST"
# made_add DIR: the list of what the script created under the gadget, which
# is what configfs's rmdir looks at (the mkdir stand-in adds to it).
made_add() { printf '%s\n' "$1" >> "$ST/made"; }
# freeze_fn FUNC: at a function's link the kernel takes its options (the
# refcnt of f_ecm.c's ecm_alloc): ifname and dev_addr are the link's from
# then on, a later write is refused.  Kept apart from the tree the script
# writes.
freeze_fn() {
    local fn="${1##*/}" a
    for a in ifname dev_addr; do
        if [ -e "$G/functions/$fn/$a" ]; then
            "$REAL_CAT" "$G/functions/$fn/$a" > "$ST/frozen.$a.$fn"
        else
            "$REAL_RM" -f "$ST/frozen.$a.$fn"
        fi
    done
}
# kernel_value FUNC ATTR: what the attribute says to the script.
#   ifname:  before the link, the file's; after it, the link's (a write was
#            -EBUSY); once bound, the name the kernel gave (u_ether.c,
#            gether_get_ifname: ifname_set ? net->name : netdev_name(net)),
#            which kernel_sync wrote into the tree.
#   dev_addr: before the link, the file's; after it, the link's.
kernel_value() {
    if [ "$2" = ifname ] && [ -s "$ST/ifname.$1" ] && [ -n "$("$REAL_CAT" "$ST/bound" 2>/dev/null)" ]; then
        "$REAL_CAT" "$G/functions/$1/$2"
    elif [ -e "$ST/frozen.$2.$1" ]; then
        "$REAL_CAT" "$ST/frozen.$2.$1"
    else
        "$REAL_CAT" "$G/functions/$1/$2"
    fi
}
# The legacy Android gadget (downstream kernels): enabling it brings rndis0.
legacy_sync() {
    local l="$root/sys/class/android_usb/android0"
    if [ -e "$l/enable" ] && [ "$("$REAL_CAT" "$l/enable" 2>/dev/null)" = "1" ]; then
        "$REAL_MKDIR" -p "$NET/rndis0"
    fi
}
kernel_sync() {
    local want have link fn pat name
    legacy_sync
    want="$("$REAL_CAT" "$G/UDC" 2>/dev/null)" || want=""
    have="$("$REAL_CAT" "$ST/bound" 2>/dev/null)" || have=""
    [ "$want" = "$have" ] && return 0
    printf '%s' "$want" > "$ST/bound"
    "$REAL_FIND" "$NET" -maxdepth 1 \( -name 'usb[0-9]*' -o -name 'rndis[0-9]*' -o -name 'ecm[0-9]*' \) -exec "$REAL_RM" -rf {} + 2>/dev/null
    "$REAL_RM" -f "$ST"/ifname.* "$ST"/up.* "$ST"/addr.* "$ST"/master.* "$ST"/isbridge
    if [ -z "$want" ]; then
        printf 'unbind\n' >> "$t/trace"
        return 0
    fi
    printf 'bind %s\n' "$want" >> "$t/trace"
    # One interface per linked function, in the order of the links, named
    # from the function's ifname.
    for link in "$G"/configs/*/*; do
        [ -L "$link" ] || continue
        fn="${link##*/}"
        pat="$(kernel_value "$fn" ifname 2>/dev/null)" || pat=""
        pat="${pat:-usb%d}"
        pat="${pat%%%d}"
        name="${pat}0"
        "$REAL_MKDIR" -p "$NET/$name"
        printf '%s\n' "$name" > "$ST/ifname.$fn"
        # The interface comes down, and without a carrier: the host has
        # not enumerated the gadget yet (u_ether.c: netif_carrier_off at
        # the netdev's setup).  Its address is the function's dev_addr, as
        # written, or a random one (gether_setup_name: eth_random_addr).
        d="$(kernel_value "$fn" dev_addr 2>/dev/null)" || d=""
        if [ -n "$d" ]; then
            printf '%s\n' "$d" > "$NET/$name/address"
        else
            printf '%s\n' "02:00:00:$(printf '%02x:%02x:%02x' $((RANDOM % 256)) $((RANDOM % 256)) $((RANDOM % 256)))" > "$NET/$name/address"
        fi
    done
    # Once bound, a function's ifname reads the name the kernel gave.
    for fn in "$G"/functions/*; do
        [ -d "$fn" ] || continue
        [ -s "$ST/ifname.${fn##*/}" ] || continue
        printf '%s\n' "$("$REAL_CAT" "$ST/ifname.${fn##*/}")" > "$fn/ifname"
    done
}
# port_carrier IF: does the host bring this gadget interface up?  Only a
# plugged host does (host: none, ecm, rndis or both), and never one that is
# not there: this is what went wrong with a rule on a carrier change.
port_carrier() {
    case "$1" in
        ecm)   [ "$host" = ecm ] || [ "$host" = both ] ;;
        rndis) [ "$host" = rndis ] || [ "$host" = both ] ;;
        *)     return 1 ;;
    esac
}
# if_port_of IF: the gadget function an interface is a port for, by the
# kernel's ifname pattern (ecm0 for the ECM function, rndis0 for RNDIS).
if_port_of() {
    case $1 in
        ecm*)   echo ecm ;;
        rndis*) echo rndis ;;
        *)      return 1 ;;
    esac
}
# bridge_carrier IF: a bridge has a carrier when a port of it that is up
# has one (net/bridge/br_if.c, br_port_carrier_check).
bridge_carrier() {
    local p
    [ -e "$ST/isbridge.$1" ] || return 1
    for p in "$ST"/master.*; do
        [ -e "$p" ] || continue
        [ "$("$REAL_CAT" "$p")" = "$1" ] || continue
        p="${p##*/master.}"
        if [ -e "$ST/up.$p" ] && port_carrier "$(if_port_of "$p")"; then return 0; fi
    done
    return 1
}
# kernel_cat FILE...: what the kernel answers for its own attributes, else
# the file's content; 1 when there is none.
kernel_cat() {
    local rc=0 a i
    for a in "$@"; do
        case $a in
            "$NET"/*/carrier)
                i="${a#"$NET"/}"; i="${i%%/carrier}"
                # Readable only while the interface is up (net-sysfs.c,
                # carrier_show: netif_running).
                if [ ! -e "$ST/up.$i" ]; then
                    echo "cat: $a: Invalid argument" >&2; rc=1; continue
                fi
                if [ -e "$ST/isbridge.$i" ]; then
                    bridge_carrier "$i" && printf '1\n' || printf '0\n'
                elif port_carrier "$(if_port_of "$i")"; then
                    printf '1\n'
                else
                    printf '0\n'
                fi
                ;;
            # A port's master: the bridge it is a port of (br_add_if).  The
            # bridge's own directory (usb0/bridge, net/bridge/br_sysfs_br.c)
            # is a real directory of the fixture: the script tests it.
            "$NET"/*/master)
                i="$(basename "${a%/*}")"
                if [ -e "$ST/master.$i" ]; then
                    printf '%s\n' "$("$REAL_CAT" "$ST/master.$i")"
                else
                    echo "cat: $a: No such file or directory" >&2; rc=1
                fi ;;
            # An interface's hardware address as ip link shows it.
            "$NET"/*/address)
                i="$(basename "${a%/*}")"
                if [ -e "$a" ]; then "$REAL_CAT" "$a"; else
                    echo "cat: $a: No such file or directory" >&2; rc=1; fi ;;
            # os_desc/qw_sign: what was written comes back through
            # utf16s_to_utf8s, 7 UTF-16 units at most (configfs.c,
            # os_desc_qw_sign_show), then a newline.  "MSFT100" fills the 7
            # units; a shorter text leaves the rest zero: UTF-16 NULs, which
            # convert to NUL bytes.
            "$G"/os_desc/qw_sign)
                if [ -e "$a" ]; then
                    v="$("$REAL_CAT" "$a")"
                    printf '%s' "$v"
                    n=$((7 - ${#v}))
                    while [ $n -gt 0 ]; do printf '\0'; n=$((n - 1)); done
                    printf '\n'
                else
                    echo "cat: $a: No such file or directory" >&2; rc=1
                fi ;;
            # compatible_id: exactly the 8 bytes stored (configfs.c,
            # interf_grp_compatible_id_show): the text, NULs to 8, no
            # newline.
            "$G"/functions/*/os_desc/interface.*/compatible_id)
                if [ -e "$a" ]; then
                    v="$("$REAL_CAT" "$a")"            # "RNDIS"
                    printf '%s' "$v"
                    n=$((8 - ${#v}))
                    while [ $n -gt 0 ]; do printf '\0'; n=$((n - 1)); done
                else
                    echo "cat: $a: No such file or directory" >&2; rc=1
                fi ;;
            # A function's ifname and dev_addr as the script reads them: the
            # values taken at the link (a write after it was -EBUSY).
            "$G"/functions/*.0/ifname|"$G"/functions/*.0/dev_addr)
                if [ -e "$a" ]; then kernel_value "$(basename "${a%/*}")" "${a##*/}" 2>/dev/null; else
                    echo "cat: $a: No such file or directory" >&2; rc=1; fi ;;
            *)  if [ -e "$a" ]; then "$REAL_CAT" "$a"; else
                    echo "cat: $a: No such file or directory" >&2; rc=1; fi ;;
        esac
    done
    return $rc
}
KERNEL
# How every stand-in begins: the model, then the bind the script may have
# made since the last command.
PRE='#!/bin/bash
. "$t/bin/.kernel"; kernel_sync'

# mkdir: configfs has the functions the kernel was built with; any other
# name is refused.
$CAT > "$t/bin/mkdir" <<'STUB'
#!/bin/bash
# shellcheck disable=SC2086  # the options, the operands: lists, split on purpose
. "$t/bin/.kernel"; kernel_sync
rc=0 opts=
for a in "$@"; do
    case $a in
        -*) opts="$opts $a" ;;
        # A function directory itself (functions/NAME.INSTANCE, nothing
        # below it): configfs has the functions the kernel was built with.
        # What is below it (os_desc/interface.rndis) the kernel put there.
        "$G"/functions/*.*)
            rest="${a#"$G"/functions/}"
            case $rest in
                */*) ;;
                *)  f="${rest%%.*}"
                    if ! "$REAL_GREP" -qx "$f" "$t/kernel/functions"; then
                        echo "mkdir: cannot create directory '$a': Function not implemented" >&2
                        rc=1; continue
                    fi
                    # What the kernel puts there as it creates the function
                    # (usb_os_desc_prepare_interf_dir): rndis has an OS
                    # descriptor interface, ecm has none (f_ecm.c).
                    if [ "$f" = rndis ] && [ ! -d "$a" ]; then
                        "$REAL_MKDIR" -p "$a/os_desc/interface.rndis"
                        : > "$a/os_desc/interface.rndis/compatible_id"
                    fi
                    # only the function directory itself is the script's:
                    # what the kernel put below it goes with it
                    "$REAL_GREP" -v "^$a/" "$ST/made" > "$ST/made.n" 2>/dev/null; "$REAL_MV" "$ST/made.n" "$ST/made" ;;
            esac
            "$REAL_MKDIR" $opts -p "$a" && made_add "$a" && printf 'mkdir %s\n' "${a#"$G"/}" >> "$t/trace" || rc=1 ;;
        *)  "$REAL_MKDIR" $opts -p "$a" && made_add "$a" && printf 'mkdir %s\n' "${a#"$G"/}" >> "$t/trace" || rc=1 ;;
    esac
done
exit $rc
STUB

# ln: the kernel's rules on links in a gadget.
$CAT > "$t/bin/ln" <<'STUB'
#!/bin/bash
# shellcheck disable=SC2086  # the operands: a list, split on purpose
. "$t/bin/.kernel"; kernel_sync
force=0 targets=
for a in "$@"; do
    case $a in
        -*) case $a in *f*) force=1 ;; esac ;;     # -f, also in -sf, -sfn
        *)  targets="$targets $a" ;;
    esac
done
set -- $targets
[ $# -eq 2 ] || { echo "ln: usage" >&2; exit 1; }
src=$1 dst=$2
case $dst in
    "$G"/configs/*)
        if [ -L "$dst" ] && [ "$force" = 1 ]; then
            # ln -sfn over a link is unlink, then symlink; the unlink is
            # configfs's drop_link, which unbinds the gadget.
            "$REAL_RM" -f "$dst"
            printf '' > "$G/UDC"
            printf 'link removed (replaced)\n' >> "$t/trace"
            kernel_sync
        fi
        if [ -L "$dst" ]; then
            echo "ln: cannot create symbolic link '$dst': File exists" >&2; exit 1
        fi
        freeze_fn "$src"
        # A function instance links into a configuration once.
        for l in "$G"/configs/*/*; do
            [ -L "$l" ] || continue
            if [ "$("$REAL_READLINK" "$l")" = "$src" ]; then
                echo "ln: cannot create symbolic link '$dst': File exists" >&2; exit 1
            fi
        done ;;
    "$G"/os_desc/*)
        # os_desc names one configuration per gadget.
        for l in "$G"/os_desc/*; do
            [ -L "$l" ] || continue
            [ "$l" = "$dst" ] && continue
            echo "ln: cannot create symbolic link '$dst': Device or resource busy" >&2; exit 1
        done ;;
esac
"$REAL_LN" -s "$src" "$dst" || exit 1
printf 'ln %s -> %s\n' "${dst#"$G"/}" "${src#"$G"/}" >> "$t/trace"
STUB

# rm: removing a link is configfs's unlink; on a configuration's link it is
# drop_link, which unbinds the gadget (configfs.c, config_usb_cfg_unlink).
$CAT > "$t/bin/rm" <<'STUB'
#!/bin/bash
. "$t/bin/.kernel"; kernel_sync
rc=0
for a in "$@"; do
    case $a in -*) continue ;; esac
    [ -L "$a" ] || [ -e "$a" ] || { echo "rm: cannot remove '$a': No such file or directory" >&2; rc=1; continue; }
    case $a in
        "$G"/configs/*/*)
            "$REAL_RM" -f "$a"
            printf '' > "$G/UDC"
            printf 'link removed %s\n' "${a#"$G"/}" >> "$t/trace"
            kernel_sync ;;
        *)  "$REAL_RM" -f "$a" && printf 'rm %s\n' "${a#"$G"/}" >> "$t/trace" || rc=1 ;;
    esac
done
exit $rc
STUB

# rmdir: configfs's own rule (fs/configfs/dir.c, configfs_detach_prep): a
# directory goes when none of its children is something the user made and
# still exists; its attribute files are not counted (CONFIGFS_NOT_PINNED)
# and its default sub-groups go with it (recursed into).  A link pointing
# into it blocks the removal of what it points at.  What the user made is
# what the script created with mkdir: the fixture's list.
$CAT > "$t/bin/rmdir" <<'STUB'
#!/bin/bash
. "$t/bin/.kernel"; kernel_sync
# the kernel's default groups: never an obstacle
# The kernel's default groups (configfs.c), the whole list for a gadget:
# the gadget's own, a configuration's strings, a function's os_desc and the
# interface groups under it (usb_os_desc_prepare_interf_dir).
default_group() {
    case $1 in
        "$G"/configs|"$G"/functions|"$G"/strings|"$G"/os_desc|"$G"/webusb) return 0 ;;
        "$G"/configs/*/strings) return 0 ;;
        "$G"/functions/*/os_desc) return 0 ;;
        "$G"/functions/*/os_desc/interface.*) return 0 ;;
    esac
    return 1
}
rc=0
for a in "$@"; do
    case $a in -*) continue ;; esac
    [ -d "$a" ] || { echo "rmdir: failed to remove '$a': No such file or directory" >&2; rc=1; continue; }
    # A user-made directory still there blocks the removal, at any depth
    # through the kernel's default groups (configfs_detach_prep recurses
    # into them): the real entries of the tree, not what was asked of mkdir.
    blocker() {                               # blocker DIR: the first one, or nothing
        local c found
        for c in "$1"/*/; do
            [ -d "$c" ] || continue
            c=${c%/}
            if default_group "$c"; then
                found=$(blocker "$c")
                [ -z "$found" ] || { printf '%s' "$found"; return; }
            else
                printf '%s' "$c"; return
            fi
        done
    }
    busy=$(blocker "$a")
    if [ -z "$busy" ]; then
        for l in "$G"/configs/*/* "$G"/os_desc/*; do
            [ -L "$l" ] || continue
            case "$("$REAL_READLINK" "$l")" in "$a"|"$a"/*) busy="a link into it" ;; esac
        done
    fi
    if [ -n "$busy" ]; then
        echo "rmdir: failed to remove '$a': Directory not empty ($busy)" >&2; rc=1; continue
    fi
    # configfs's rmdir is not POSIX's: the group goes with its attribute
    # files and its default sub-groups.
    "$REAL_RM" -rf "$a" && printf 'rmdir %s\n' "${a#"$G"/}" >> "$t/trace" || rc=1
done
exit $rc
STUB

# cat, ls: the kernel's answers, then the files.
$CAT > "$t/bin/cat" <<'STUB'
#!/bin/bash
. "$t/bin/.kernel"; kernel_sync
args=()
for a in "$@"; do case $a in -*) ;; *) args+=("$a") ;; esac; done
[ ${#args[@]} -gt 0 ] || { "$REAL_CAT"; exit $?; }
kernel_cat "${args[@]}"
STUB
$CAT > "$t/bin/ls" <<'STUB'
#!/bin/bash
. "$t/bin/.kernel"; kernel_sync
for a in "$@"; do
    case $a in
        -*) ;;
        "$UDC_DIR"*) "$REAL_LS" "$UDC_DIR" ;;
        *)           "$REAL_LS" "$a" ;;
    esac
done
STUB

# sleep: no waiting; the kernel bound the gadget at the write to UDC, and
# the interfaces are there when the script looks next.
$CAT > "$t/bin/sleep" <<'STUB'
#!/bin/bash
. "$t/bin/.kernel"; kernel_sync
printf 'sleep %s\n' "$1" >> "$t/trace"
STUB
printf '%s\nexit 0\n' "$PRE" > "$t/bin/modprobe"

# ip: link set dev IF up|down and addr add|del A dev IF are the fixture's
# state, not the tree; addr show lists it as ip -o -4 does.
$CAT > "$t/bin/ip" <<'STUB'
#!/bin/bash
# shellcheck disable=SC2016  # the awk program is a program
# ip: what the script asks of the network.  The interfaces' state (up,
# address, which bridge a port is a port of, which interface is a bridge)
# is the fixture's, not the tree, except what sysfs shows: a bridge's
# bridge/ directory and a port's master link (net/bridge/br_sysfs_br.c,
# net/bridge/br_if.c).
. "$t/bin/.kernel"; kernel_sync
exists() { [ -e "$NET/$1" ]; }
case "$1 $2" in
    # ip link add name BR type bridge stp_state 0 forward_delay 0
    "link add")
        i=$4
        [ "$3" = name ] || { echo "ip: usage: $*" >&2; exit 2; }
        if exists "$i"; then
            echo "RTNETLINK answers: File exists" >&2; exit 2
        fi
        "$REAL_MKDIR" -p "$NET/$i"
        : > "$ST/isbridge.$i" "$ST/bridge_opts.$i"
        printf '%s\n' "${*:5}" > "$ST/bridge_opts.$i"
        "$REAL_MKDIR" -p "$NET/$i/bridge"          # the kernel's directory for a bridge
        printf '%s\n' "02:$(printf '%02x:%02x:%02x:%02x:%02x' $((RANDOM % 256)) $((RANDOM % 256)) $((RANDOM % 256)) $((RANDOM % 256)) $((RANDOM % 256)))" > "$NET/$i/address"
        printf 'ip link add name %s type %s\n' "$i" "${*:6}" >> "$t/trace" ;;
    # ip link del dev IF
    "link del")
        i=$4
        if ! exists "$i"; then
            echo "RTNETLINK answers: Cannot find device" >&2; exit 2
        fi
        if [ -e "$ST/isbridge.$i" ]; then
            # the bridge's ports are freed of it (br_del_if)
            for m in "$ST"/master.*; do
                [ -e "$m" ] && [ "$("$REAL_CAT" "$m")" = "$i" ] && "$REAL_RM" -f "$m"
            done
        fi
        "$REAL_RM" -rf "$NET/$i" "$ST/isbridge.$i" "$ST/bridge_opts.$i" "$ST/up.$i" "$ST/addr.$i" "$ST/master.$i"
        printf 'ip link del dev %s\n' "$i" >> "$t/trace" ;;
    "link set")
        i=$4
        if ! exists "$i"; then
            echo "RTNETLINK answers: Cannot find device \"$i\"" >&2; exit 2
        fi
        case "$5" in
            up)   : > "$ST/up.$i" ;;
            down) "$REAL_RM" -f "$ST/up.$i" ;;
            # ip link set dev PORT master BRIDGE
            master)
                b=$6
                exists "$b" || { echo "RTNETLINK answers: Cannot find device \"$b\"" >&2; exit 2; }
                [ -e "$ST/isbridge.$b" ] || { echo "RTNETLINK answers: Device \"$b\" is not a bridge" >&2; exit 2; }
                if [ -e "$ST/master.$i" ] && [ "$("$REAL_CAT" "$ST/master.$i")" != "$b" ]; then
                    echo "RTNETLINK answers: Device \"$i\" is already a port of a bridge" >&2; exit 2
                fi
                printf '%s\n' "$b" > "$ST/master.$i"
                "$REAL_RM" -f "$NET/$i/master"; "$REAL_LN" -s "../$b" "$NET/$i/master" ;;
            # ip link set dev BR address MAC
            address)
                printf '%s\n' "$6" > "$NET/$i/address" ;;
            *) echo "ip: usage: $*" >&2; exit 2 ;;
        esac
        printf 'ip link set dev %s %s %s %s\n' "$i" "$5" "$6" "$7" >> "$t/trace" ;;
    # ip addr add|del A dev IF
    "addr add"|"addr del")
        a=$3 i=$5 f="$ST/addr.$i"
        if [ "$2" = add ] && "$REAL_GREP" -qx "$a" "$f" 2>/dev/null; then
            echo "RTNETLINK answers: File exists" >&2; exit 2
        fi
        if [ "$2" = del ] && ! "$REAL_GREP" -qx "$a" "$f" 2>/dev/null; then
            echo "RTNETLINK answers: Cannot assign requested address" >&2; exit 2
        fi
        if [ "$2" = add ]; then
            printf '%s\n' "$a" >> "$f"
        else
            "$REAL_GREP" -v "^$a\$" "$f" > "$f.n"; "$REAL_MV" "$f.n" "$f"
        fi
        printf 'ip addr %s %s dev %s\n' "$2" "$a" "$i" >> "$t/trace" ;;
    # ip -4 -o addr show dev IF
    "-4 -o")
        i="${*: -1}"        # the last argument: the interface
        "$REAL_AWK" -v i="$i" '{printf "%s    inet %s scope global %s\\       valid_lft forever preferred_lft forever\n", i, $0, i}' "$ST/addr.$i" 2>/dev/null || true ;;
    *) echo "ip: usage: $*" >&2; exit 2 ;;
esac
exit 0
STUB

# dnsmasq: starts once (pgrep finds it from then on).
$CAT > "$t/bin/pgrep" <<'STUB'
#!/bin/bash
. "$t/bin/.kernel"; kernel_sync
[ -e "$ST/dnsmasq" ]
STUB
$CAT > "$t/bin/dnsmasq" <<'STUB'
#!/bin/bash
. "$t/bin/.kernel"; kernel_sync
: > "$ST/dnsmasq"
printf 'dnsmasq %s\n' "$*" >> "$t/trace"
STUB
# systemd-cat: the journal is a file.
$CAT > "$t/bin/systemd-cat" <<'STUB'
#!/bin/bash
. "$t/bin/.kernel"; kernel_sync
printf '%s\n' "$*" >> "$t/log"
STUB
command chmod +x "$t/bin/"*

# --- running the script -----------------------------------------------------------------
# run FUNCTION [ARG...]: a new gadget, /etc/usb-rndis/function = FUNCTION
# (no file with "missing"), no host on the cable, then the script with ARG.
# RC is its exit code; the trace, the log and the output are kept.  A host
# comes with plug, after the boot: as on the tablet, where the host has not
# enumerated the gadget when the script runs.
run() {
    local fn=$1; shift
    host=none
    $RM -rf "$root" "$ST"
    $MKDIR -p "$G" "$NET" "$UDC_DIR" "$ETC" "$ST" "$t/kernel"
    printf '%s\n' "$UDC" > "$UDC_DIR/$UDC"
    [ "$fn" = missing ] || printf '%s\n' "$fn" > "$ETC/function"
    # which functions the kernel was built with (KERNEL_FUNCTIONS: a list,
    # or "none"), ecm and rndis unless said
    case "${KERNEL_FUNCTIONS:-ecm rndis}" in
        none) : > "$t/kernel/functions" ;;
        *)    printf '%s\n' ${KERNEL_FUNCTIONS:-ecm rndis} > "$t/kernel/functions" ;;
    esac
    : > "$t/trace"; : > "$t/log"; : > "$t/out"
    # The gadget's directory is there, as after a boot: the script's own
    # mkdir -p of it would find it so.
    printf '%s\n' "$G" > "$ST/made"
    # LEGACY=1: the downstream kernels' Android gadget is there too.
    if [ "${LEGACY:-}" = 1 ]; then
        $MKDIR -p "$root/sys/class/android_usb/android0"
        printf '0\n' > "$root/sys/class/android_usb/android0/enable"
    fi
    RC=0
    env PATH="$t/bin:$PATH" /bin/bash "$t/setup" "$@" > "$t/out" 2>&1 || RC=$?
    ( . "$t/bin/.kernel"; kernel_sync )
}
# switch_to FUNCTION: the file changed, the unit is started again.
switch_to() {
    printf '%s\n' "$1" > "$ETC/function"
    again
}
# linked_functions: what the configuration holds, sorted, the script's form.
linked_functions() {
    local link
    for link in "$G"/configs/*/*; do
        [ -L "$link" ] && printf '%s\n' "${link##*/}"
    done | "$REAL_SORT" | "$REAL_TR" '\n' ' '
}
# again: the script once more on the gadget as it stands (the trace and the
# log start empty; the gadget and the state stay).  The script takes no
# argument any more: there is no step to run on a carrier change.
again() {
    : > "$t/trace"; : > "$t/out"
    "$REAL_CP" "$t/log" "$t/log.before"; : > "$t/log"
    RC=0
    env PATH="$t/bin:$PATH" /bin/bash "$t/setup" > "$t/out" 2>&1 || RC=$?
    ( . "$t/bin/.kernel"; kernel_sync )
}
# plug HOST: the cable now goes to a host, another one, or to none (none,
# ecm, rndis, both: what the host brings up).  Only that changes a carrier;
# nothing runs the script.
plug() { host=$1; export host; }
val()      { "$REAL_CAT" "$1" 2>/dev/null; }
links()    { (cd -- "$G/configs/b.1" 2>/dev/null && "$REAL_FIND" . -maxdepth 1 -type l | "$REAL_SED" 's|^\./||' | "$REAL_SORT") || true; }
link_order() { # the links of the configuration, in the order the script made them
    "$REAL_GREP" '^ln configs/b.1/' "$t/trace" | "$REAL_SED" 's|^ln configs/b.1/\([^ ]*\) -> .*|\1|'
}
addr_on()  { [ -s "$ST/addr.$1" ] && "$REAL_GREP" -qx "172.16.42.1/24" "$ST/addr.$1"; }
# The interfaces that hold the address (an emptied address file is none).
addrs()    { for i in "$ST"/addr.*; do [ -s "$i" ] && printf '%s ' "${i##*/addr.}"; done; }
is_up()    { [ -e "$ST/up.$1" ]; }
is_bridge() { [ -e "$ST/isbridge.$1" ]; }
port_of()  { [ -e "$ST/master.$1" ] && [ "$("$REAL_CAT" "$ST/master.$1")" = "$2" ]; }
# hw_addr IF: the interface's hardware address, as sysfs shows it.
hw_addr()  { val "$NET/$1/address"; }
# gadget_files: the gadget's files and links, sorted: what a rebuild changes.
gadget_files() { (cd -- "$G" && "$REAL_FIND" . '(' -type f -o -type l ')' | "$REAL_SORT"); }
# want_functions FUNCTION: the functions the gadget for FUNCTION has, the
# script's form.
want_functions() { case $1 in auto) printf 'ecm.0 rndis.0 ' ;; *) printf '%s.0 ' "$1" ;; esac; }
# bytes FILE: what the script reads from a kernel attribute, through the
# cat stand-in (the kernel's answer, byte for byte).
bytes()    { "$t/bin/cat" "$1"; }
carrier_of() { ( . "$t/bin/.kernel"; if [ -e "$ST/isbridge.$1" ]; then bridge_carrier "$1" && echo 1 || echo 0; else port_carrier "$(if_port_of "$1")" && echo 1 || echo 0; fi ); }
interfaces() { "$LS" "$NET" | "$REAL_TR" '\n' ' '; }
bridge_opts() { val "$ST/bridge_opts.$1"; }

# --- (a) auto at boot, then a host appears: the address is on usb0 from the start ----
# The boot: the gadget is bound, no host has enumerated it yet (no carrier
# anywhere), and the script must leave the link complete all the same.
run auto
[ "$RC" = 0 ] || fail "(a) auto at boot: exits 0 (got $RC)"
[ "$(val "$G/UDC")" = "$UDC" ] || fail "(a) auto: the gadget is bound to the UDC (got '$(val "$G/UDC")')"
[ "$(val "$G/idVendor") $(val "$G/idProduct") $(val "$G/bcdDevice") $(val "$G/bcdUSB")" = "0x05ac 0x0a14 0x0100 0x0200" ] \
    || fail "(a) auto: the IDs are the ones the hosts already know"
[ "$(val "$G/strings/0x409/serialnumber") $(val "$G/strings/0x409/manufacturer") $(val "$G/strings/0x409/product")" = "0123456789ABCDEF Samsung SM-T810 RNDIS" ] \
    || fail "(a) auto: the strings are the ones the hosts already know"
[ "$($LS "$G/functions" | "$REAL_SORT" | "$REAL_TR" '\n' ' ')" = "ecm.0 rndis.0 " ] \
    || fail "(a) auto: the functions are ecm.0 and rndis.0 (got: $($LS "$G/functions" | "$REAL_TR" '\n' ' '))"
[ "$(links)" = "ecm.0
rndis.0" ] || fail "(a) auto: both functions are linked into b.1 (got: $(links | "$REAL_TR" '\n' ' '))"
# RNDIS first: Windows binds its RNDIS driver to the first interface collection.
[ "$(link_order)" = "rndis.0
ecm.0" ] || fail "(a) auto: rndis.0 is linked before ecm.0 (got: $(link_order | "$REAL_TR" '\n' ' '))"
[ "$($LS "$G/configs" | "$REAL_TR" '\n' ' ')" = "b.1 " ] || fail "(a) auto: one configuration, b.1"
[ "$(val "$G/configs/b.1/strings/0x409/configuration")" = "RNDIS" ] || fail "(a) auto: the configuration string is unchanged"
# The interface names and the ECM address are written as the functions are
# created, before anything is linked (so before the bind): in the trace,
# every write is ahead of the first link.  The writes are redirections the
# stand-ins do not see, so it is the model's bind that says: a name written
# after the link would have been refused (-EBUSY), and the interface would
# not have it.
[ "$(val "$G/functions/rndis.0/ifname")" = "rndis0" ] || fail "(a) auto: the RNDIS function is rndis0 (got '$(val "$G/functions/rndis.0/ifname")')"
[ "$(val "$G/functions/ecm.0/ifname")" = "ecm0" ] || fail "(a) auto: the ECM function is ecm0 (got '$(val "$G/functions/ecm.0/ifname")')"
# The Microsoft OS descriptors: what makes Windows load its RNDIS driver.
[ "$(val "$G/os_desc/use")" = "1" ] || fail "(a) auto: os_desc/use is 1 (got '$(val "$G/os_desc/use")')"
printf 'MSFT100\n' | cmp -s - <(bytes "$G/os_desc/qw_sign") \
    || fail "(a) auto: os_desc/qw_sign answers MSFT100 (got: $(bytes "$G/os_desc/qw_sign" | "$REAL_OD" -An -tx1))"
[ "$(val "$G/os_desc/b_vendor_code")" = "0xbc" ] || fail "(a) auto: os_desc/b_vendor_code is 0xbc (got '$(val "$G/os_desc/b_vendor_code")')"
printf 'RNDIS\0\0\0' | cmp -s - <(bytes "$G/functions/rndis.0/os_desc/interface.rndis/compatible_id") \
    || fail "(a) auto: the RNDIS collection's compatible ID answers RNDIS and three NULs, 8 bytes"
[ -L "$G/os_desc/b.1" ] || fail "(a) auto: os_desc/b.1 is a link"
[ "$("$REAL_READLINK" "$G/os_desc/b.1")" = "$G/configs/b.1" ] || fail "(a) auto: os_desc/b.1 points at configs/b.1"
# The bridge: usb0, over the two ports, with the ECM function's address.
is_bridge usb0 || fail "(a) auto: usb0 is a bridge"
[ -e "$NET/usb0/bridge" ] || fail "(a) auto: usb0 has the bridge directory sysfs gives a bridge"
if ! port_of ecm0 usb0 || ! port_of rndis0 usb0; then fail "(a) auto: ecm0 and rndis0 are ports of usb0 (ecm0: $(val "$ST/master.ecm0"); rndis0: $(val "$ST/master.rndis0"))"; fi
[ -L "$NET/ecm0/master" ] && [ "$("$REAL_READLINK" "$NET/ecm0/master")" = "../usb0" ] || fail "(a) auto: ecm0's master is the link sysfs gives"
if ! is_up ecm0 || ! is_up rndis0 || ! is_up usb0; then fail "(a) auto: both ports and the bridge are up"; fi
[ "$(bridge_opts usb0)" = "type bridge stp_state 0 forward_delay 0" ] || fail "(a) auto: the bridge is made with stp_state 0 forward_delay 0 (got '$(bridge_opts usb0)')"
[ "$(val "$G/functions/ecm.0/dev_addr")" = "a6:bf:b3:3c:ae:98" ] || fail "(a) auto: the ECM function's dev_addr is the fixed one (got '$(val "$G/functions/ecm.0/dev_addr")')"
[ "$(hw_addr ecm0)" = "a6:bf:b3:3c:ae:98" ] || fail "(a) auto: ecm0 has the ECM function's address (got '$(hw_addr ecm0)')"
[ "$(hw_addr usb0)" = "a6:bf:b3:3c:ae:98" ] || fail "(a) auto: the bridge's MAC is the ECM dev_addr (got '$(hw_addr usb0)')"
# The address is on the bridge, on it alone, and it is there at boot: no
# carrier anywhere yet.
addr_on usb0 || fail "(a) auto at boot: usb0 has 172.16.42.1/24 (addresses on: $(addrs))"
[ "$(addrs)" = "usb0 " ] || fail "(a) auto at boot: the address is on usb0 only (got: $(addrs))"
if addr_on ecm0 || addr_on rndis0; then fail "(a) auto at boot: no port has the address (addresses on: $(addrs))"; fi
[ "$(carrier_of usb0)" = 0 ] && [ "$(carrier_of ecm0)" = 0 ] && [ "$(carrier_of rndis0)" = 0 ] \
    || fail "(a) auto at boot: no carrier yet (usb0 $(carrier_of usb0), ecm0 $(carrier_of ecm0), rndis0 $(carrier_of rndis0))"
[ -e "$ST/dnsmasq" ] || fail "(a) auto: dnsmasq is started at boot, with no host"
"$REAL_GREP" -q '^dnsmasq --conf-file=.*dnsmasq.conf$' "$t/trace" || fail "(a) auto: dnsmasq with the usual configuration file"
"$REAL_GREP" -q 'USB link up: bridge usb0' "$t/log" || fail "(a) auto at boot: the log says the bridge is up: $(tail -n 2 "$t/log")"
# A host appears later.  Nothing runs: the kernel enables the port whose
# carrier came up, the bridge's carrier follows, and the address was there.
plug ecm
[ "$(carrier_of ecm0)" = 1 ] && [ "$(carrier_of rndis0)" = 0 ] && [ "$(carrier_of usb0)" = 1 ] \
    || fail "(a) a Mac plugged: ecm0 up, rndis0 down, the bridge up (got $(carrier_of ecm0) $(carrier_of rndis0) $(carrier_of usb0))"
addr_on usb0 || fail "(a) a Mac plugged: usb0 still has the address, and nothing ran"
[ "$($LS "$NET" | "$REAL_TR" '\n' ' ')" = "ecm0 rndis0 usb0 " ] || fail "(a) the interfaces are ecm0, rndis0 and the bridge usb0 (got: $(interfaces))"
# ...and the trace of the boot shows the script did nothing of a carrier.
! "$REAL_GREP" -q 'carrier\|udev' "$t/trace" "$t/log" || fail "(a) the boot's script speaks of no carrier: $("$REAL_GREP" 'carrier\|udev' "$t/trace" "$t/log")"
echo "ok - auto at boot, then a Mac: the address on the bridge usb0 from the start, the ECM port up by itself"

# --- (b) auto twice: nothing rebuilt, the bridge kept -----------------------------------
run auto
plug rndis
"$REAL_CP" "$t/trace" "$t/trace.first"
before=$(gadget_files)
again
[ "$RC" = 0 ] || fail "(b) a second run exits 0 (got $RC)"
"$REAL_GREP" -q '^unbind\|^link removed\|^ip link del\|^ip link add\|^rmdir' "$t/trace" \
    && fail "(b) a second run takes something down or builds something: $("$REAL_GREP" '^unbind\|^link removed\|^ip link del\|^ip link add\|^rmdir' "$t/trace" | "$REAL_TR" '\n' ';')"
[ "$(gadget_files)" = "$before" ] || fail "(b) the gadget is not rebuilt"
[ "$(val "$G/UDC")" = "$UDC" ] || fail "(b) the gadget is still bound"
if ! is_bridge usb0 || ! port_of ecm0 usb0 || ! port_of rndis0 usb0; then fail "(b) the bridge and its ports are kept"; fi
[ "$(hw_addr usb0)" = "a6:bf:b3:3c:ae:98" ] || fail "(b) the bridge's MAC is kept"
addr_on usb0 || fail "(b) usb0 keeps its address"
if addr_on ecm0 || addr_on rndis0; then fail "(b) no port has the address (addresses on: $(addrs))"; fi
[ "$(carrier_of rndis0)" = 1 ] && [ "$(carrier_of usb0)" = 1 ] || fail "(b) the Windows PC's port is still up, the bridge with it"
[ -e "$ST/dnsmasq" ] || fail "(b) dnsmasq is still there"
# What must not be repeated: the address, a second dnsmasq, the enslaving.
# (The bridge's MAC and the up of the ports and the bridge are asked for
# again: idempotent, and they repair a bridge that lost one of them.)
n=$("$REAL_GREP" -c '^ip addr add \|^dnsmasq \|^ip link set dev .* master' "$t/trace" || true)
[ "$n" = 0 ] || fail "(b) a second run adds no address, starts no second dnsmasq, enslaves no port again ($n)"
echo "ok - auto twice: the second run rebuilds nothing: the bridge, its ports and the address stay"

# --- (c) the three hosts, on the same bridge ---------------------------------------------
# Each host brings its own port up; the bridge, its address and the firewall's
# name are the same for all three.  Linux may bring both up.
for h in ecm rndis both; do
    run auto
    plug "$h"
    up_ecm=0; up_rndis=0
    [ "$h" = ecm ] || [ "$h" = both ] && up_ecm=1
    [ "$h" = rndis ] || [ "$h" = both ] && up_rndis=1
    [ "$(carrier_of ecm0)" = "$up_ecm" ] || fail "(c) $h: ecm0 carrier $(carrier_of ecm0), wanted $up_ecm"
    [ "$(carrier_of rndis0)" = "$up_rndis" ] || fail "(c) $h: rndis0 carrier $(carrier_of rndis0), wanted $up_rndis"
    [ "$(carrier_of usb0)" = 1 ] || fail "(c) $h: the bridge is up"
    [ "$(addrs)" = "usb0 " ] || fail "(c) $h: the address is on usb0 only (got: $(addrs))"
    [ "$(hw_addr usb0)" = "a6:bf:b3:3c:ae:98" ] || fail "(c) $h: the bridge's MAC is the ECM dev_addr"
done
echo "ok - a Mac, a Windows PC, a Linux host: each brings its port up, the same bridge usb0 carries 172.16.42.1"

# --- (d) the cable moves from one host to another, and is unplugged ----------------------
run auto
plug ecm                                  # a Mac
[ "$(carrier_of usb0)" = 1 ] || fail "(d) a Mac: the bridge up"
plug rndis                                # the same cable, now into a Windows PC
[ "$(carrier_of ecm0)" = 0 ] && [ "$(carrier_of rndis0)" = 1 ] && [ "$(carrier_of usb0)" = 1 ] \
    || fail "(d) moved to a PC: ecm0 down, rndis0 up, the bridge up"
addr_on usb0 || fail "(d) moved to a PC: usb0 has the address"
plug none                                 # unplugged
[ "$(carrier_of ecm0)" = 0 ] && [ "$(carrier_of rndis0)" = 0 ] && [ "$(carrier_of usb0)" = 0 ] \
    || fail "(d) unplugged: no carrier"
addr_on usb0 || fail "(d) unplugged: the address stays on usb0"
plug ecm                                  # plugged again
[ "$(carrier_of usb0)" = 1 ] || fail "(d) plugged again: the bridge up"
addr_on usb0 || fail "(d) plugged again: usb0 has the address"
# Nothing ran in between: the script was started once.
[ "$("$REAL_GREP" -c 'USB link up' "$t/log")" = 1 ] || fail "(d) the script ran once"
echo "ok - the cable moves, is unplugged, is plugged again: the kernel follows, the address never moves"

# --- (e) the ifname attributes are written before the bind --------------------------------
# In the trace, the creation of the functions comes before the links and
# the bind; the names are read from the functions at the bind (the model's
# interfaces are named from them).  A name that were written after the link
# would be refused by the kernel (-EBUSY: refcnt), and after the bind the
# attribute would read the kernel's name.  The fault injection does it (the
# mutations); here: the order in the trace.
run auto
n_mkdir=$("$REAL_GREP" -n '^mkdir functions/rndis.0$' "$t/trace" | head -n1 | cut -d: -f1)
n_link=$("$REAL_GREP" -n '^ln configs/b.1/rndis.0' "$t/trace" | head -n1 | cut -d: -f1)
n_bind=$("$REAL_GREP" -n '^bind ' "$t/trace" | head -n1 | cut -d: -f1)
[ -n "$n_mkdir" ] && [ -n "$n_link" ] && [ -n "$n_bind" ] || fail "(e) the trace has the function's creation, its link and the bind: mkdir=$n_mkdir link=$n_link bind=$n_bind"
[ "$n_mkdir" -lt "$n_link" ] && [ "$n_link" -lt "$n_bind" ] || fail "(e) the function is created before it is linked, and linked before the bind (mkdir $n_mkdir, link $n_link, bind $n_bind)"
# The model gives the interfaces their names from the attributes at the
# bind: so the attributes held ecm%d and rndis%d by then.
[ "$(val "$G/functions/ecm.0/ifname")" = "ecm0" ] && [ "$(val "$G/functions/rndis.0/ifname")" = "rndis0" ] \
    || fail "(e) the interfaces are ecm0 and rndis0: the names were written before the bind"
# The model refuses what the kernel refuses: from a function's link on, a
# write to its ifname or dev_addr is lost (-EBUSY: u_ether_configfs.h, the
# store returns it for a refcnt that is not zero, and f_ecm.c raises the
# refcnt in ecm_alloc, at the link).  So the names the interfaces bear come
# from what the attributes held at the link, and a write after it changes
# nothing: the fault injection moves the writes after the bind, and the
# interfaces then are usb0 and usb1, which the groups above refuse.
echo "ok - the ifname attributes (and the ECM dev_addr) are written as the functions are created, before the links and the bind"

# --- (f) no rule that follows a carrier, and the unmanaged file names the three ----------
[ ! -e "$R/etc/udev/rules.d/75-usb-rndis-carrier.rules" ] || fail "(f) the udev rule 75-usb-rndis-carrier.rules is still in the overlay"
if "$REAL_GREP" -rIl 'ACTION=="change".*SUBSYSTEM=="net"\|--carrier' "$R/etc/udev" "$R/usr/local/sbin" 2>/dev/null | "$REAL_GREP" -q .; then
    fail "(f) something still matches a carrier change or calls --carrier: $("$REAL_GREP" -rIl 'ACTION=="change".*SUBSYSTEM=="net"\|--carrier' "$R/etc/udev" "$R/usr/local/sbin" 2>/dev/null | "$REAL_TR" '\n' ' ')"
fi
um="$R/etc/NetworkManager/conf.d/10-usb-rndis-unmanaged.conf"
"$REAL_GREP" -qx 'unmanaged-devices=interface-name:usb0;interface-name:rndis0;interface-name:ecm0' "$um" \
    || fail "(f) the unmanaged file does not list usb0, rndis0 and ecm0: $(command grep '^unmanaged-devices=' "$um")"
echo "ok - no udev rule on a carrier change; NetworkManager leaves usb0, rndis0 and ecm0 alone"

# --- (g) ecm and rndis: the gadget as before -----------------------------------------
# The same function value through the script as it was before "auto" (release
# 2.3.0's, tag v2.3.0: the last release before it; HEAD has "auto" since it was
# committed) and through this one: the gadget must be the same, file for file
# and link for link, and the address on the same interface.
ORIG="$t/setup.orig"
top=$(cd -- "$here/.." && pwd)          # the repository
has_orig=0
if git -C "$top" show "v2.3.0:${SRC#"$top"/}" > "$ORIG" 2>/dev/null; then
    has_orig=1
    command sed -i.bak -e "s|/sys/kernel/config|$root/sys/kernel/config|g" \
        -e "s|/sys/class|$root/sys/class|g" \
        -e "s|/etc/usb-rndis|$root/etc/usb-rndis|g" "$ORIG"
    "$RM" -f "$ORIG.bak"
fi
snapshot() { (cd -- "$G" && "$REAL_FIND" . \( -type f -o -type l \) | "$REAL_SORT" | while IFS= read -r p; do
                 printf '%s' "$p"; [ -L "$G/$p" ] && printf ' -> %s' "$(command readlink "$G/$p")"
                 printf '\n'; done); }
for fn in ecm rndis; do
    run "$fn"
    [ "$RC" = 0 ] || fail "(g) $fn: exits 0 (got $RC)"
    snap_new=$(snapshot); trace_new=$("$REAL_GREP" '^ip \|^bind ' "$t/trace" | command sort)
    addrs_new=$(addrs)
    if [ "$has_orig" = 1 ]; then
        # the original script, on a fresh gadget
        host=ecm
        "$RM" -rf "$root" "$ST"
        "$MKDIR" -p "$G" "$NET" "$UDC_DIR" "$ETC" "$ST" "$t/kernel"
        printf '%s\n' "$UDC" > "$UDC_DIR/$UDC"
        printf '%s\n' "$fn" > "$ETC/function"
        printf '%s\n' ecm rndis > "$t/kernel/functions"
        : > "$t/trace"; : > "$t/log"; : > "$t/out"
        RC=0
        env PATH="$t/bin:$PATH" /bin/bash "$ORIG" > "$t/out" 2>&1 || RC=$?
        ( . "$t/bin/.kernel"; kernel_sync )
        [ "$RC" = 0 ] || fail "(g) $fn: the original script exits 0 on the fixture (got $RC; a fixture fault otherwise hidden): $(command cat "$t/out")"
        snap_orig=$(snapshot); trace_orig=$("$REAL_GREP" '^ip \|^bind ' "$t/trace" | command sort)
        addrs_orig=$(addrs)
        [ "$snap_new" = "$snap_orig" ] || fail "(g) $fn: the gadget differs from the original's:
--- this one
$snap_new
--- the original
$snap_orig"
        [ "$trace_new" = "$trace_orig" ] || fail "(g) $fn: the addresses and the bind differ from the original's:
--- this one
$trace_new
--- the original
$trace_orig"
        [ "$addrs_new" = "$addrs_orig" ] || fail "(g) $fn: the address is on '$addrs_new', the original's on '$addrs_orig'"
    fi
    # As before: no OS descriptors turned on, no ifname written, one
    # function, one configuration.  (The rndis function's compatible ID
    # exists, zeroed, because the kernel creates it with the function;
    # the single-function gadget has no use for it and leaves it so.)
    [ -e "$G/os_desc" ] && fail "(g) $fn: no os_desc directory, as before"
    [ -z "$(val "$G/functions/$fn.0/os_desc/interface.$fn/compatible_id" 2>/dev/null)" ] \
        || fail "(g) $fn: the compatible ID is left as the kernel has it (got '$(val "$G/functions/$fn.0/os_desc/interface.$fn/compatible_id")')"
    [ "$($LS "$G/functions" | "$REAL_TR" '\n' ' ')" = "$fn.0 " ] || fail "(g) $fn: the one function (got: $($LS "$G/functions" | "$REAL_TR" '\n' ' '))"
    [ "$(links)" = "$fn.0" ] || fail "(g) $fn: the one link (got: $(links | "$REAL_TR" '\n' ' '))"
    [ "$(val "$G/functions/$fn.0/ifname")" = "usb0" ] || fail "(g) $fn: the interface is usb0, the kernel's default name (got '$(val "$G/functions/$fn.0/ifname")')"
done
if [ "$has_orig" = 1 ]; then
    echo "ok - ecm and rndis: the gadget, the bind and the address are the original script's, file for file"
else
    echo "ok - ecm and rndis: single-function gadget invariants verified (git tag v2.3.0 absent in fork clone, historical diff skipped)"
fi

# --- (h) a re-run of and rndis no longer unbinds the gadget ----------------------
# The one intended difference: the original replaced its link on every run
# (ln -sfn), and replacing a link in configfs unbinds the gadget, so the
# host's link dropped each time the unit was started again.  Both values.
for fn in ecm rndis; do
    run "$fn"
    again
    [ "$RC" = 0 ] || fail "(h) $fn: the second run exits 0 (got $RC)"
    "$REAL_GREP" -q '^unbind\|^link removed' "$t/trace" && fail "(h) $fn: the second run unbinds the gadget: $(command grep '^unbind\|^link removed' "$t/trace" | "$REAL_TR" '\n' ';')"
    [ -e "$NET/usb0" ] || fail "(h) $fn: the interface survives the second run"
    [ "$(val "$G/UDC")" = "$UDC" ] || fail "(h) $fn: still bound"
    addr_on usb0 || fail "(h) $fn: usb0 keeps its address"
done
# ...and the original did: shown once when tag v2.3.0 is present.
if [ "$has_orig" = 1 ]; then
    run ecm
    host=ecm
    again_with_orig() {
        : > "$t/trace"; RC=0
        env PATH="$t/bin:$PATH" /bin/bash "$ORIG" > "$t/out" 2>&1 || RC=$?
        ( . "$t/bin/.kernel"; kernel_sync )
    }
    again_with_orig
    "$REAL_GREP" -q '^link removed\|^unbind' "$t/trace" || fail "(h) the original script's second run was expected to unbind the gadget here (the fixture no longer models ln -sfn)"
    echo "ok - ecm and rndis twice: the second run keeps the gadget bound (the original's unbound it)"
else
    echo "ok - ecm and rndis twice: the second run keeps the gadget bound (git tag v2.3.0 absent, historical check skipped)"
fi

# --- (i) the function file: the default, an unknown value, no file -------------------
[ "$("$REAL_CAT" "$FUNCFILE")" = "auto" ] || fail "(i) /etc/usb-rndis/function in the overlay says auto (got '$("$REAL_CAT" "$FUNCFILE")')"
for fn in auto missing bogus RNDIS; do
    run "$fn"
    [ "$RC" = 0 ] || fail "(i) function '$fn': exits 0 (got $RC)"
    [ "$($LS "$G/functions" | "$REAL_SORT" | "$REAL_TR" '\n' ' ')" = "ecm.0 rndis.0 " ] \
        || fail "(i) function '$fn': the auto gadget (got: $($LS "$G/functions" | "$REAL_TR" '\n' ' '))"
    [ -L "$G/os_desc/b.1" ] || fail "(i) function '$fn': the auto gadget's OS descriptors"
    addr_on usb0 || fail "(i) function '$fn': the address on usb0 for a Mac"
done
echo "ok - the function file: auto is the default (the overlay's file, no file, an unknown value, the wrong case)"

# --- (j) the overlay's files ------------------------------------------------------------
[ -f "$RULE" ] && fail "(j) the udev rule $RULE is still in the overlay"
"$REAL_GREP" -qx 'interface=usb0' "$R/etc/usb-rndis/dnsmasq.conf" || fail "(j) dnsmasq.conf still names usb0 (the bridge)"
"$REAL_GREP" -qx 'bind-dynamic' "$R/etc/usb-rndis/dnsmasq.conf" || fail "(j) dnsmasq.conf still has bind-dynamic (a host plugged after the start is served)"
"$REAL_GREP" -qx 'unmanaged-devices=interface-name:usb0;interface-name:rndis0;interface-name:ecm0' "$R/etc/NetworkManager/conf.d/10-usb-rndis-unmanaged.conf" \
    || fail "(j) NetworkManager's rule does not leave usb0, rndis0 and ecm0 alone: $(command grep '^unmanaged-devices=' "$R/etc/NetworkManager/conf.d/10-usb-rndis-unmanaged.conf")"
# The firewall's rules name usb0: the bridge keeps the name for both functions.
for f in user.rules user6.rules; do
    # user.rules' chain is ufw-user-input, user6.rules' ufw6-user-input
    "$REAL_GREP" -q -- '-i usb0 -p tcp --dport 22 -j ACCEPT' "$R/../overlay-omarchy/etc/ufw/$f" \
        || fail "(j) $f no longer lets ssh in on usb0"
    "$REAL_GREP" -q -- '-i usb0 -p udp --dport 67 -j ACCEPT' "$R/../overlay-omarchy/etc/ufw/$f" \
        || fail "(j) $f no longer lets DHCP in on usb0"
done
echo "ok - the overlay: no udev rule, dnsmasq's names and bind-dynamic, NetworkManager's three names, the firewall's usb0"

# --- (k) the function changed and the unit started again: the other gadget -------
# The gadget is built once at boot; started again with the file changed, the
# script must take the gadget in place down and build the one asked for,
# with nothing of the previous left.  From "auto" that means the bridge
# too: it goes first, so that a one-function gadget's interface is usb0
# again (it would be usb1 behind a bridge that kept the name).  The teardown
# follows configfs's rules (the rmdir stand-in refuses a directory that
# still holds something the script made, or one a link points into).
for pair in 'auto ecm' 'auto rndis' 'ecm auto' 'rndis auto' 'ecm rndis' 'rndis ecm' 'ecm ecm'; do
    set -- $pair
    from=$1; to=$2
    run "$from"
    [ "$RC" = 0 ] || fail "(k) $from: exits 0 (got $RC)"
    before=$(gadget_files)
    switch_to "$to"
    [ "$RC" = 0 ] || fail "(k) $from to $to: exits 0 (got $RC): $(command cat "$t/out")"
    [ "$(val "$G/UDC")" = "$UDC" ] || fail "(k) $from to $to: bound again (UDC reads '$(val "$G/UDC")')"
    [ "$(linked_functions)" = "$(want_functions "$to")" ] \
        || fail "(k) $from to $to: the configuration holds only $to's functions (got: $(linked_functions))"
    [ "$($LS "$G/functions" | "$REAL_SORT" | "$REAL_TR" '\n' ' ')" = "$(want_functions "$to")" ] \
        || fail "(k) $from to $to: the functions are $to's only (got: $($LS "$G/functions" | "$REAL_TR" '\n' ' '))"
    case $to in
        auto) [ -L "$G/os_desc/b.1" ] && [ "$(val "$G/os_desc/use")" = 1 ] || fail "(k) $from to $to: the OS descriptors again"
              [ "$(val "$G/functions/rndis.0/ifname")" = "rndis0" ] && [ "$(val "$G/functions/ecm.0/ifname")" = "ecm0" ] \
                  || fail "(k) $from to $to: the interface names again"
              # The bridge is back, over the two ports, with the ECM address.
              is_bridge usb0 || fail "(k) $from to $to: usb0 is the bridge again"
              if ! port_of ecm0 usb0 || ! port_of rndis0 usb0; then fail "(k) $from to $to: the ports again"; fi
              [ "$(hw_addr usb0)" = "a6:bf:b3:3c:ae:98" ] || fail "(k) $from to $to: the bridge's MAC is the ECM dev_addr"
              [ "$(interfaces)" = "ecm0 rndis0 usb0 " ] || fail "(k) $from to $to: the interfaces are ecm0, rndis0, usb0 (got: $(interfaces))"
              [ "$(addrs)" = "usb0 " ] || fail "(k) $from to $to: the address on the bridge only (got: $(addrs))"
              "$REAL_GREP" -q 'USB link up: bridge usb0' "$t/log" || fail "(k) $from to $to: the log names the bridge"
              # ...and when the previous gadget was auto, its bridge was
              # deleted before it was taken down.
              if [ "$from" = auto ]; then
                  n_del=$("$REAL_GREP" -n '^ip link del dev usb0$' "$t/trace" | head -n1 | cut -d: -f1) || true
                  n_unbind=$("$REAL_GREP" -n '^unbind$' "$t/trace" | head -n1 | cut -d: -f1) || true
                  [ -n "$n_del" ] || fail "(k) $from to $to: the bridge of the previous run was deleted first (no ip link del in the trace)"
                  [ -n "$n_unbind" ] && [ "$n_del" -lt "$n_unbind" ] || fail "(k) $from to $to: the bridge is deleted before the gadget is unbound (del at $n_del, unbind at $n_unbind)"
              fi
              # A new bridge: the old one's ports were freed of it, and these
              # are the new gadget's interfaces.
              [ "$("$REAL_GREP" -c '^ip link del dev usb0$' "$t/trace" || true)" = "$( [ "$from" = auto ] && echo 1 || echo 0 )" ]                   || fail "(k) $from to $to: the bridge is deleted once, and only if there was one" ;;
        *)    # As before for one function: the OS descriptors are not in
              # use (no configuration named, use not 1).  The kernel gives
              # every rndis function its os_desc directory, empty.
              [ -L "$G/os_desc/b.1" ] && fail "(k) $from to $to: no os_desc link left"
              [ "$(val "$G/os_desc/use")" = "1" ] && fail "(k) $from to $to: os_desc/use is not 1"
              [ -z "$(val "$G/functions/$to.0/os_desc/interface.$to/compatible_id" 2>/dev/null)" ] \
                  || fail "(k) $from to $to: the compatible ID is left as the kernel has it"
              # No bridge is left, and the one interface is usb0.
              ! is_bridge usb0 || fail "(k) $from to $to: the bridge is gone"
              [ ! -e "$NET/usb0/bridge" ] || fail "(k) $from to $to: no bridge directory under usb0"
              [ "$(interfaces)" = "usb0 " ] || fail "(k) $from to $to: the one interface is usb0 (got: $(interfaces))"
              [ "$(addrs)" = "usb0 " ] || fail "(k) $from to $to: the address on usb0 (got: $(addrs))"
              for p in ecm0 rndis0; do [ ! -e "$ST/master.$p" ] || fail "(k) $from to $to: $p is a port of no bridge"; done
              "$REAL_GREP" -q "RNDIS up: usb0" "$t/log" || fail "(k) $from to $to: the log names the one-function gadget"
              if [ "$from" = auto ]; then
                  n_del=$("$REAL_GREP" -n '^ip link del dev usb0$' "$t/trace" | head -n1 | cut -d: -f1) || true
                  n_unbind=$("$REAL_GREP" -n '^unbind$' "$t/trace" | head -n1 | cut -d: -f1) || true
                  [ -n "$n_del" ] && [ "$n_unbind" ] && [ "$n_del" -lt "$n_unbind" ] \
                      || fail "(k) $from to $to: the bridge is deleted before the gadget is unbound (del at ${n_del:-none}, unbind at ${n_unbind:-none})"
              fi ;;
    esac
    if [ "$from" != "$to" ]; then
        [ "$before" != "$(gadget_files)" ] || fail "(k) $from to $to: the gadget changed"
        "$REAL_GREP" -q '^unbind' "$t/trace" || fail "(k) $from to $to: the previous gadget was taken down (unbind in the trace)"
    else
        "$REAL_GREP" -q 'taking it down\|^unbind\|^link removed\|^rmdir\|^ip link del' "$t/trace" "$t/log" \
            && fail "(k) $from to $to: the same gadget is left alone: $("$REAL_GREP" 'taking it down\|^unbind\|^link removed\|^rmdir\|^ip link del' "$t/trace" "$t/log" | "$REAL_TR" '\n' ';')"
        [ "$before" = "$(gadget_files)" ] || fail "(k) $from to $to: the same gadget is not rebuilt"
    fi
done
echo "ok - the function changed and the unit started again: the other gadget, the bridge first when it goes, nothing of the previous left; the same one, untouched"

# --- (l) a kernel without one of the functions ---------------------------------------
# auto needs RNDIS and CDC-ECM.  Without one the configfs gadget cannot be
# built: the legacy Android gadget is the fallback (it exists only where
# this fixture puts it), and without that the unit fails, saying so.  The
# one-function values need only their own function.
for case in ecm rndis none; do
    KERNEL_FUNCTIONS="$case" run auto
    if [ -n "$case" ]; then
        # no legacy gadget here: the unit fails, and says why
        [ "$RC" != 0 ] || fail "(l) kernel with '$case' only: auto fails (no legacy gadget to fall back to) (got $RC)"
        "$REAL_GREP" -q 'neither the auto configfs gadget nor the legacy gadget' "$t/log" || fail "(l) kernel with '$case' only: the log says so: $(tail -n 2 "$t/log")"
        [ -z "$(val "$G/UDC")" ] || fail "(l) kernel with '$case' only: nothing is bound"
    else
        [ "$RC" != 0 ] || fail "(l) kernel with neither: auto fails (got $RC)"
    fi
    # ...with the legacy Android gadget, that is the link (RNDIS on it).
    # run resets the fixture, so the gadget is put in place inside it:
    # LEGACY=1 makes run create it.
    LEGACY=1 KERNEL_FUNCTIONS="$case" run auto
    [ "$RC" = 0 ] || fail "(l) kernel with '$case' only, legacy gadget: exits 0 (got $RC): $(tail -n 2 "$t/log")"
    "$REAL_GREP" -q 'legacy android_usb gadget configured' "$t/log" || fail "(l) kernel with '$case' only: the legacy gadget is the fallback: $(tail -n 2 "$t/log")"
    [ "$(val "$root/sys/class/android_usb/android0/functions")" = "rndis" ] || fail "(l) kernel with '$case' only: the legacy gadget is asked for RNDIS"
    [ -e "$ST/dnsmasq" ] || fail "(l) kernel with '$case' only, legacy gadget: dnsmasq is started"
done
# and the one-function values need only their own function
for case in 'ecm' 'rndis'; do
    KERNEL_FUNCTIONS="$case" run "${case}"
    [ "$RC" = 0 ] || fail "(l) kernel with '$case' only, function $case: exits 0 (got $RC): $(tail -n 2 "$t/log")"
    [ "$(linked_functions)" = "$case.0 " ] || fail "(l) kernel with '$case' only, function $case: the gadget is built"
done
# the other one-function value cannot be, and says so
KERNEL_FUNCTIONS=ecm run rndis
[ "$RC" != 0 ] || fail "(l) kernel with ecm only, function rndis: fails"
"$REAL_GREP" -q 'neither configfs nor legacy gadget' "$t/log" || fail "(l) kernel with ecm only, function rndis: the log says so"
echo "ok - a kernel without one of the functions: auto falls back to the legacy gadget, or fails saying so; ecm and rndis need their own only"

echo "PASS"
