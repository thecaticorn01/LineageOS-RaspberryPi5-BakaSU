#!/usr/bin/env bash
#
# Prepare a LineageOS 24.0 source tree for the Raspberry Pi 5 (lineage_rpi5).
#
#   1. repo init LineageOS lineage-24.0 + the Raspberry Pi local manifest
#   2. repo sync
#   3. apply this project's patches (device/brcm/rpi5, build/soong)
#   4. install the BakaSU kernel into device/brcm/rpi5-kernel
#   5. install vendor/bakasu (optional manager app)
#
# Usage: scripts/setup-source.sh [-s <srcdir>] [-k <kernel-dir>] [-j <jobs>] [--shallow] [--no-sync] [--no-manager]
#   -s  LineageOS source tree        (default: ./lineage)
#   -k  BakaSU kernel to install     (default: ./out/rpi5-kernel, from
#       kernel/build-kernel.sh, or the prebuilt/rpi5-kernel shipped in this repo)
#   --shallow  sync only the latest commit of each project (~90 GB instead of ~250 GB)
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$PWD/lineage"
KERNEL=""
JOBS="$(nproc)"
SYNC=1
MANAGER=1
DEPTH_ARGS=()

while [ $# -gt 0 ]; do
  case "$1" in
    -s) SRC="$(realpath -m "$2")"; shift 2 ;;
    -k) KERNEL="$(realpath "$2")"; shift 2 ;;
    -j) JOBS="$2"; shift 2 ;;
    --shallow) DEPTH_ARGS=(--depth=1); shift ;;
    --no-sync) SYNC=0; shift ;;
    --no-manager) MANAGER=0; shift ;;
    *) sed -n '2,15p' "$0"; exit 0 ;;
  esac
done

if [ -z "$KERNEL" ]; then
  for k in "$PWD/out/rpi5-kernel" "$ROOT/out/rpi5-kernel" "$ROOT/prebuilt/rpi5-kernel"; do
    [ -f "$k/Image" ] && { KERNEL="$k"; break; }
  done
fi
[ -n "$KERNEL" ] && [ -f "$KERNEL/Image" ] || {
  echo "No BakaSU kernel found. Run kernel/build-kernel.sh first or pass -k <dir>." >&2; exit 1; }

apply_patches() { # <project-dir> <patch-dir>
  local dir="$1" pdir="$2"
  for p in "$pdir"/*.patch; do
    [ -e "$p" ] || continue
    if git -C "$dir" apply --reverse --check "$p" 2>/dev/null; then
      echo "[=] $(basename "$p") already applied in ${dir#$SRC/}"
    else
      git -C "$dir" am --3way --keep-cr -q "$p" || {
        git -C "$dir" am --abort || true
        echo "[!] failed to apply $p to $dir" >&2; exit 1; }
      echo "[+] applied $(basename "$p") to ${dir#$SRC/}"
    fi
  done
}

mkdir -p "$SRC"
cd "$SRC"
if [ ! -d .repo ]; then
  echo "[+] repo init LineageOS lineage-24.0 in $SRC"
  repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 --git-lfs --no-clone-bundle "${DEPTH_ARGS[@]}"
fi
mkdir -p .repo/local_manifests
cp "$ROOT/manifests/lineage-24.0-rpi5.xml" .repo/local_manifests/

if [ "$SYNC" = 1 ]; then
  # Re-runs: drop our patches / kernel files so repo can check out cleanly.
  for d in device/brcm/rpi5 device/brcm/rpi5-kernel build/soong; do
    if [ -d "$d/.git" ] || [ -f "$d/.git" ]; then
      git -C "$d" am --abort >/dev/null 2>&1 || true
      git -C "$d" reset -q --hard
      git -C "$d" clean -fdq
    fi
  done
  echo "[+] repo sync (this downloads a lot: ~90 GB shallow, ~250 GB full)"
  repo sync -c -d -j"$JOBS" --force-sync --no-tags --no-clone-bundle --optimized-fetch --prune
fi

git config --global user.email >/dev/null || git config --global user.email "builder@localhost"
git config --global user.name  >/dev/null || git config --global user.name  "builder"

apply_patches "$SRC/device/brcm/rpi5" "$ROOT/device-patches/device_brcm_rpi5"
apply_patches "$SRC/build/soong"      "$ROOT/device-patches/build_soong"

echo "[+] Installing BakaSU kernel from $KERNEL"
KDST="$SRC/device/brcm/rpi5-kernel"
rm -rf "$KDST/overlays" "$KDST/modules" "$KDST"/bcm2712*.dtb "$KDST/Image"
cp "$KERNEL/Image" "$KERNEL"/bcm2712*.dtb "$KDST/"
cp -r "$KERNEL/overlays" "$KERNEL/modules" "$KDST/"

echo "[+] Installing vendor/bakasu"
rm -rf "$SRC/vendor/bakasu"
cp -r "$ROOT/vendor/bakasu" "$SRC/vendor/bakasu"
if [ "$MANAGER" = 1 ]; then
  "$SRC/vendor/bakasu/fetch-manager.sh" || echo "[!] Could not download the BakaSU manager; building without it."
fi

echo "[+] Source tree ready: $SRC"
echo "    Next: scripts/build-lineage.sh -s $SRC"
