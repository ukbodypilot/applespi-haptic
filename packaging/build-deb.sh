#!/bin/sh
# Builds dist/applespi-haptic_<version>-1_all.deb with dpkg-deb (works on any distro with dpkg).
set -e
cd "$(dirname "$0")/.."
VER=$(sed -n 's/^PACKAGE_VERSION="\(.*\)"/\1/p' dkms.conf)
DEBVER="$VER-1"
ROOT=$(mktemp -d)
chmod 755 "$ROOT"
trap 'rm -rf "$ROOT"' EXIT
SRC="$ROOT/usr/src/applespi-haptic-$VER"
DOC="$ROOT/usr/share/doc/applespi-haptic"
mkdir -p "$SRC" "$DOC" "$ROOT/DEBIAN"
install -m644 applespi.c applespi.h applespi_trace.h Kbuild dkms.conf "$SRC/"
install -m644 README.md mb81-spi-pio.conf "$DOC/"
cat > "$DOC/copyright" <<EOT
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: applespi-haptic
Source: https://github.com/ukbodypilot/applespi-haptic

Files: *
Copyright: applespi: 2015-2018 Federico Lorenzi, 2017-2018 Ronald Tschalär;
 haptic click: 2026 ukbodypilot
License: GPL-2
 On Debian systems the full text of the GPL-2 is in
 /usr/share/common-licenses/GPL-2.
EOT
printf '%s\n\n  * Release %s.\n\n -- ukbodypilot <ukbodypilot@users.noreply.github.com>  %s\n' \
	"applespi-haptic ($DEBVER) unstable; urgency=medium" "$VER" "$(LC_ALL=C date -R)" | gzip -9n > "$DOC/changelog.Debian.gz"
SIZE=$(du -sk "$ROOT" | cut -f1)
for f in control preinst postinst prerm postrm; do
	sed -e "s/@VERSION@/$DEBVER/" -e "s/@VERSION_DKMS@/$VER/" -e "s/@SIZE@/$SIZE/" packaging/deb/$f > "$ROOT/DEBIAN/$f"
done
chmod 755 "$ROOT/DEBIAN/preinst" "$ROOT/DEBIAN/postinst" "$ROOT/DEBIAN/prerm" "$ROOT/DEBIAN/postrm"
mkdir -p dist
dpkg-deb --root-owner-group -Zxz --build "$ROOT" "dist/applespi-haptic_${DEBVER}_all.deb"
ls -la dist/*.deb
