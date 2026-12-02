#!/usr/bin/env bash
#
# Package a kernel (from kernel/build-kernel.sh) as recovery-flashable zips:
#   <name>.zip          installs the root kernel into the boot partition
#   <name>-restore.zip  puts back the kernel backed up by the install zip
#
# Usage: addon/build-addon-zip.sh <kernel-dir> <output-dir> [<name> [<root-name>]]
#   <root-name>  shown by the installer, e.g. BakaSU or FinaSU (default: BakaSU)
#
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KDIR="$(realpath "${1:?usage: $0 <kernel-dir> <output-dir> [name]}")"
OUTDIR="$(realpath -m "${2:?usage: $0 <kernel-dir> <output-dir> [name]}")"
KVER="$(grep -a -m1 -o 'Linux version [^ ]*' "$KDIR/Image" | cut -d' ' -f3)"
ROOTNAME="${4:-BakaSU}"
NAME="${3:-${ROOTNAME}-kernel-rpi5-${KVER%%-*}-$(date -u +%Y%m%d)}"

command -v zip >/dev/null || { echo "zip is required" >&2; exit 1; }
mkdir -p "$OUTDIR"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

make_meta() { # <dir>
  mkdir -p "$1/META-INF/com/google/android"
  install -m 0755 "$HERE/update-binary" "$1/META-INF/com/google/android/update-binary"
  echo "#RPI5-ROOT-KERNEL-ADDON" > "$1/META-INF/com/google/android/updater-script"
  printf 'name=%s\nkernel=%s\n' "$ROOTNAME" "$KVER" > "$1/addon.prop"
}

# Install zip
I="$STAGE/install"
make_meta "$I"
mkdir -p "$I/kernel/overlays"
cp "$KDIR/Image" "$KDIR"/bcm2712*.dtb "$I/kernel/"
cp "$KDIR"/overlays/* "$I/kernel/overlays/"
cat > "$I/README.txt" <<EOF
$ROOTNAME kernel for Raspberry Pi 5 LineageOS
Kernel: $KVER
Flash from LineageOS recovery (Apply update), then reboot and install the
$ROOTNAME manager app. Undo with ${NAME}-restore.zip.
EOF
(cd "$I" && rm -f "$OUTDIR/$NAME.zip" && zip -qr9 -X "$OUTDIR/$NAME.zip" .)

# Restore zip
R="$STAGE/restore"
make_meta "$R"
touch "$R/restore"
echo "Restores the kernel backed up by $NAME.zip (from /data/rpi5-kernel-backup)." > "$R/README.txt"
(cd "$R" && rm -f "$OUTDIR/$NAME-restore.zip" && zip -qr9 -X "$OUTDIR/$NAME-restore.zip" .)

ls -l "$OUTDIR/$NAME.zip" "$OUTDIR/$NAME-restore.zip"
