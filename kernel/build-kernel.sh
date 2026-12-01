#!/usr/bin/env bash
#
# Build the Raspberry Pi 5 Android kernel (raspberry-vanilla, Linux 6.18) with
# BakaSU root built in, using Google's Kleaf/Bazel toolchain exactly like
# Raspberry Vanilla does, and export it in the device/brcm/rpi5-kernel layout.
#
# Usage: kernel/build-kernel.sh [-w <workdir>] [-o <outdir>] [-b <bakasu-ref-or-dir>]
#   -w  kernel workspace (default: ./kernel-src)       ~31 GB after sync
#   -o  output directory  (default: ./out/rpi5-kernel)
#   -b  BakaSU git ref or local checkout (default: main)
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$PWD/kernel-src"
OUT="$PWD/out/rpi5-kernel"
BAKASU="main"
KERNEL_MANIFEST_BRANCH="common-android17-6.18-lts"
RPI_KERNEL_MANIFEST="https://raw.githubusercontent.com/raspberry-vanilla/android_kernel_manifest/android-17.0/manifest_brcm_rpi.xml"

while getopts "w:o:b:h" opt; do
  case "$opt" in
    w) WORK="$(realpath -m "$OPTARG")" ;;
    o) OUT="$(realpath -m "$OPTARG")" ;;
    b) BAKASU="$OPTARG"; [ -d "$BAKASU" ] && BAKASU="$(realpath "$BAKASU")" ;;
    *) sed -n '2,12p' "$0"; exit 0 ;;
  esac
done

for tool in repo git python3 rsync patch; do
  command -v "$tool" >/dev/null || { echo "missing host tool: $tool" >&2; exit 1; }
done

mkdir -p "$WORK"
cd "$WORK"
if [ ! -d .repo ]; then
  echo "[+] Initialising kernel workspace in $WORK"
  repo init -u https://android.googlesource.com/kernel/manifest -b "$KERNEL_MANIFEST_BRANCH" --depth=1
  mkdir -p .repo/local_manifests
  # Pin the Raspberry Pi kernel to the revision this port was tested with.
  curl -fsSL "$RPI_KERNEL_MANIFEST" \
    | sed 's|name="raspberry-vanilla/android_kernel_brcm_rpi" remote="github" revision="android-17.0"|name="raspberry-vanilla/android_kernel_brcm_rpi" remote="github" revision="'"${RPI_KERNEL_REV:-android-17.0}"'"|' \
    > .repo/local_manifests/manifest_brcm_rpi.xml
fi
echo "[+] Syncing kernel sources"
repo sync -c -j"$(nproc)" --no-tags --fail-fast

echo "[+] Integrating BakaSU"
git -C common reset --quiet --hard
git -C common clean -fdq
"$HERE/integrate-bakasu.sh" "$WORK/common" "$BAKASU"

echo "[+] Building //common:rpi5 with Kleaf"
tools/bazel build --config=fast --config=stamp //common:rpi5

BIN="$WORK/bazel-bin/common/rpi5"
echo "[+] Exporting to $OUT"
rm -rf "$OUT"
mkdir -p "$OUT/overlays" "$OUT/modules"
cp "$BIN/Image" "$OUT/"
cp "$BIN"/bcm2712*.dtb "$OUT/"
if [ -d "$BIN/arch/arm64/boot/dts/overlays" ]; then
  cp "$BIN"/arch/arm64/boot/dts/overlays/*.dtbo "$OUT/overlays/"
  cp "$BIN"/arch/arm64/boot/dts/overlays/README "$OUT/overlays/" 2>/dev/null || true
else
  find "$BIN" -name '*.dtbo' -exec cp {} "$OUT/overlays/" \;
fi
find "$BIN" -name '*.ko' -exec cp {} "$OUT/modules/" \;
cp "$BIN/System.map" "$OUT/" 2>/dev/null || true
cp "$WORK/bazel-bin/common/rpi5_config/out_dir/.config" "$OUT/config" 2>/dev/null || true

grep -q 'CONFIG_KSU=y' "$OUT/config" 2>/dev/null && echo "[+] CONFIG_KSU=y confirmed in kernel config"
strings "$OUT/Image" | grep -m1 'Linux version' || true
echo "[+] Kernel ready in $OUT"
