#!/usr/bin/env bash
# Build the arm64 susfs_insmod loader from the SUSFS LKM source tree, using the
# Android clang shipped in the kernel workspace (prebuilts/clang). No NDK needed.
#
# Usage: build-insmod.sh <susfs-lkm-src> <kernel-workspace> <out-binary>
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(realpath "${1:?susfs-lkm source dir}")"
KWS="$(realpath "${2:?kernel workspace (has prebuilts/clang)}")"
OUT="$(realpath -m "${3:?output binary path}")"
CLANGBIN="$(ls -d "$KWS"/prebuilts/clang/host/linux-x86/clang-r*/bin | head -1)"
[ -x "$CLANGBIN/clang" ] || { echo "clang not found under $KWS/prebuilts/clang" >&2; exit 1; }
mkdir -p "$(dirname "$OUT")"
# Compile from the repo's tools/ dir so ../kernel/*.h include paths resolve.
( cd "$SRC" && "$CLANGBIN/clang" --target=aarch64-linux-android -O2 \
    -ffreestanding -nostdlib -static -fno-pic -fno-pie \
    -fno-stack-protector -fno-builtin -mno-outline-atomics \
    -fuse-ld=lld -Wl,-e,_start \
    -o "$OUT" "$HERE/insmod_start.S" tools/susfs_insmod.c )
"$CLANGBIN/llvm-strip" "$OUT" 2>/dev/null || true
