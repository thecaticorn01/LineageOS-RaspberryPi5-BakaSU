#!/usr/bin/env bash
#
# Build LineageOS 24.0 for the Raspberry Pi 5 and create the flashable SD card
# image plus a recovery-flashable OTA zip.
#
# Usage: scripts/build-lineage.sh [-s <srcdir>] [-v user|userdebug|eng] [-j <jobs>] [--no-img]
#
# Outputs in $OUT (out/target/product/rpi5):
#   lineage-24.0-<date>-UNOFFICIAL-BakaSU-rpi5.img  SD card image (rpi5-mkimg.sh)
#   lineage-24.0-<date>-UNOFFICIAL-rpi5.zip         OTA zip for recovery (mka bacon)
#   boot.img system.img vendor.img recovery.img     partition images
#
set -euo pipefail

SRC="$PWD/lineage"
VARIANT="userdebug"
JOBS="$(nproc)"
MKIMG=1

while [ $# -gt 0 ]; do
  case "$1" in
    -s) SRC="$(realpath "$2")"; shift 2 ;;
    -v) VARIANT="$2"; shift 2 ;;
    -j) JOBS="$2"; shift 2 ;;
    --no-img) MKIMG=0; shift ;;
    *) sed -n '2,13p' "$0"; exit 0 ;;
  esac
done

cd "$SRC"
for tool in mkfs.fat mcopy mmd; do
  command -v "$tool" >/dev/null || { echo "missing host tool $tool (apt install dosfstools mtools)" >&2; exit 1; }
done

# rpi5-mkimg.sh chowns the image to $USER (unset under CI runner services).
export USER="${USER:-$(id -un)}"
export USE_CCACHE="${USE_CCACHE:-1}"
export CCACHE_EXEC="${CCACHE_EXEC:-$(command -v ccache || true)}"

set +u
# shellcheck disable=SC1091
source build/envsetup.sh
breakfast rpi5 "$VARIANT"
set -u

# bacon builds every image (boot incl. both ramdisks, system, vendor,
# recovery) and the signed-by-test-keys OTA package.
m bacon -j"$JOBS"

if [ "$MKIMG" = 1 ]; then
  ./rpi5-mkimg.sh
fi

echo
echo "[+] Build finished. Artifacts:"
ls -1sh "$OUT"/lineage-*.img "$OUT"/lineage-*.zip "$OUT"/{boot,system,vendor,recovery}.img 2>/dev/null || true
