#!/bin/bash
# Install (or remove) the applespi driver with the Force Touch haptic click,
# as a DKMS package that rebuilds itself on kernel upgrades.
#
#   sudo ./install.sh        install, and reload the driver now
#   sudo ./install.sh -r     remove, and go back to the kernel's own applespi
#
# Reloading the driver drops the keyboard and trackpad for about a second.
set -eu

NAME=applespi-haptic
VERSION=1.1
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

[[ $EUID -eq 0 ]] || { echo "Run as root: sudo $0 ${1:-}"; exit 1; }

reload() {
    echo "Reloading applespi (keyboard and trackpad pause for a second)..."
    modprobe -r applespi 2>/dev/null || true
    modprobe applespi
}

# Remove every installed version of this package, not just the current one.
remove_all() {
    local v
    for v in $(dkms status -m $NAME 2>/dev/null | sed -n "s|^$NAME/\([^,:]*\)[,:].*|\1|p" | sort -u); do
        dkms remove -m $NAME -v "$v" --all >/dev/null || true
        rm -rf "/usr/src/$NAME-$v"
    done
}

# Some distributions copy applespi into the initramfs (Ubuntu 26.04 does).
# Then the boot loads that copy, not the one DKMS just installed, and an old
# copy there silently wins. Rebuild it every time.
refresh_initramfs() {
    echo "Rebuilding the initramfs, so the boot loads this driver..."
    if command -v update-initramfs >/dev/null; then
        update-initramfs -u -k all
    elif command -v dracut >/dev/null; then
        dracut --regenerate-all -f
    elif command -v mkinitcpio >/dev/null; then
        mkinitcpio -P
    else
        echo "WARNING: no initramfs tool found; rebuild it by hand if applespi is in it."
    fi
}

if [[ ${1:-} == -r || ${1:-} == --remove ]]; then
    remove_all
    depmod -a
    refresh_initramfs
    reload
    echo "Removed. The kernel's own applespi is back."
    exit 0
fi

command -v dkms >/dev/null || { echo "dkms is missing: sudo apt install dkms (or your distro's equivalent)"; exit 1; }
[[ -d /lib/modules/$(uname -r)/build ]] || { echo "Kernel headers for $(uname -r) are missing: sudo apt install linux-headers-$(uname -r)"; exit 1; }

remove_all
SRC=/usr/src/$NAME-$VERSION
mkdir -p "$SRC"
cp "$here"/{applespi.c,applespi.h,applespi_trace.h,Kbuild,dkms.conf} "$SRC"/

dkms add -m $NAME -v $VERSION
dkms install -m $NAME -v $VERSION
depmod -a
refresh_initramfs
reload

sleep 2
if journalctl -k -n 50 --no-pager 2>/dev/null | grep -q "Force Touch actuator found"; then
    echo "Done: the actuator was found and the haptic click is on. Press the trackpad."
else
    echo "Installed, but the actuator was not reported. Check: journalctl -k | grep -i applespi"
fi
