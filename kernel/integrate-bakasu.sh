#!/usr/bin/env bash
#
# Integrate BakaSU (KernelSU fork, https://github.com/Baka-SU/BakaSU) into the
# Raspberry Vanilla Android kernel (raspberry-vanilla/android_kernel_brcm_rpi).
#
# BakaSU's own kernel/setup.sh symlinks drivers/kernelsu -> ../KernelSU/kernel and
# derives its version from `git` at build time. Neither works inside Kleaf's
# hermetic Bazel sandbox (symlinks out of the package and the .git dir are not
# staged), so this script:
#   1. vendors BakaSU's kernel/ directory into drivers/kernelsu as real files,
#   2. freezes the git-derived version info (version code, tag, sha, branch)
#      into the copied Kbuild,
#   3. wires it into drivers/Makefile + drivers/Kconfig,
#   4. enables it in arch/arm64/configs/android_rpi5_defconfig,
#   5. applies the extra kernel patches in kernel/patches/.
#
# Usage: integrate-bakasu.sh <kernel-common-dir> [<bakasu-checkout>|<git-ref>]
#   If the 2nd arg is a directory it is used as the BakaSU checkout, otherwise
#   BakaSU is cloned and the given ref (default: main) is checked out.
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KDIR="$(realpath "${1:?usage: $0 <kernel-common-dir> [bakasu-dir|ref]}")"
ARG2="${2:-main}"
BAKASU_URL="${BAKASU_URL:-https://github.com/Baka-SU/BakaSU}"

[ -f "$KDIR/Makefile" ] && [ -d "$KDIR/drivers" ] || { echo "not a kernel tree: $KDIR" >&2; exit 1; }

if [ -d "$ARG2" ]; then
  KSU="$(realpath "$ARG2")"
else
  KSU="$(mktemp -d)/BakaSU"
  git clone --quiet "$BAKASU_URL" "$KSU"
  git -C "$KSU" checkout --quiet "$ARG2"
fi
# Version code = 30000 + commit count + 700, so full history is required.
if [ -f "$KSU/.git/shallow" ]; then
  git -C "$KSU" fetch --quiet --unshallow --tags
fi

KSU_LOCAL_VERSION="$(git -C "$KSU" rev-list --count HEAD)"
KSU_VERSION=$((30000 + KSU_LOCAL_VERSION + 700))
KSU_TAG_NAME="$(git -C "$KSU" describe --abbrev=0 --tags 2>/dev/null || echo v4.1.0)"
KSU_COMMIT_SHA="$(git -C "$KSU" rev-parse --short=8 HEAD)"
KSU_BRANCH_NAME="$(git -C "$KSU" branch --show-current 2>/dev/null || true)"
KSU_BRANCH_NAME="${KSU_BRANCH_NAME:-main}"
echo "[+] BakaSU ${KSU_TAG_NAME} (${KSU_COMMIT_SHA}), version code ${KSU_VERSION}"

DST="$KDIR/drivers/kernelsu"
rm -rf "$DST"
mkdir -p "$DST"
# -L: BakaSU symlinks kernel/include/uapi -> ../../uapi (repo root); Kleaf's
# sandbox only sees files inside the kernel tree, so copy real files.
cp -aL "$KSU/kernel/." "$DST/"
# The Makefile in kernel/ is only for out-of-tree LKM builds; Kbuild takes precedence.

python3 - "$DST/Kbuild" "$KSU_LOCAL_VERSION" "$KSU_TAG_NAME" "$KSU_COMMIT_SHA" "$KSU_BRANCH_NAME" <<'EOF'
import re, sys
path, count, tag, sha, branch = sys.argv[1:]
src = open(path).read()
subs = [
    (r'^LOCAL_GIT_EXISTS := .*$', 'LOCAL_GIT_EXISTS := 1'),
    (r'^\$\(shell cd \$\(KSU_SRC\); \[ -f \.\./\.git/shallow \].*$', '# (git unshallow removed: version frozen by integrate-bakasu.sh)'),
    (r'^KSU_LOCAL_VERSION := .*$', f'KSU_LOCAL_VERSION := {count}'),
    (r'^KSU_TAG_NAME\s*:= .*$', f'KSU_TAG_NAME    := {tag}'),
    (r'^KSU_COMMIT_SHA\s*:= \$\(shell .*$', f'KSU_COMMIT_SHA  := {sha}'),
    (r'^ifneq \(\$\(shell cd \$\(KSU_SRC\); \$\(GIT_BIN\) diff-index.*\n.*\nendif\n', ''),
    (r'^KSU_BRANCH_NAME := .*$', f'KSU_BRANCH_NAME := {branch}'),
]
for pat, rep in subs:
    src, n = re.subn(pat, rep, src, count=1, flags=re.M)
    if n != 1:
        sys.exit(f'integrate-bakasu: pattern not found in Kbuild: {pat}')
open(path, 'w').write(src)
EOF
echo "[+] Froze version info into drivers/kernelsu/Kbuild"

grep -q 'kernelsu/' "$KDIR/drivers/Makefile" || printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> "$KDIR/drivers/Makefile"
grep -q 'drivers/kernelsu/Kconfig' "$KDIR/drivers/Kconfig" || \
  sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"\n' "$KDIR/drivers/Kconfig"
echo "[+] Wired into drivers/Makefile and drivers/Kconfig"

DEFCONFIG="$KDIR/arch/arm64/configs/android_rpi5_defconfig"
sed -i '/^CONFIG_KSU[_=]/d; /^# CONFIG_KSU[_ ]/d' "$DEFCONFIG"
cat "$HERE/bakasu.config" >> "$DEFCONFIG"
echo "[+] Enabled BakaSU in $(basename "$DEFCONFIG")"

for p in "$HERE"/patches/*.patch; do
  [ -e "$p" ] || continue
  if patch -d "$KDIR" -p1 -R --dry-run -s -f < "$p" >/dev/null 2>&1; then
    echo "[=] already applied: $(basename "$p")"
  else
    patch -d "$KDIR" -p1 -s < "$p"
    echo "[+] applied: $(basename "$p")"
  fi
done

echo "[+] Done. BakaSU ${KSU_TAG_NAME}-${KSU_COMMIT_SHA} integrated into ${KDIR}"
