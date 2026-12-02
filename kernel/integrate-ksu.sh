#!/usr/bin/env bash
#
# Integrate a KernelSU-based root solution into the Raspberry Vanilla Android
# kernel (raspberry-vanilla/android_kernel_brcm_rpi):
#
#   bakasu  BakaSU  https://github.com/Baka-SU/BakaSU   (default ref: main)
#   finasu  FinaSU  https://github.com/LyraVoid/FinaSU  (default ref: master)
#
# Both projects' setup.sh symlink drivers/kernelsu -> ../KernelSU/kernel and
# compute the version with `git` at build time. Neither works inside Kleaf's
# hermetic Bazel sandbox (symlinks out of the package and .git are not
# staged), so this script:
#   1. vendors <repo>/kernel into drivers/kernelsu as real files (symlinks
#      such as include/uapi -> ../../uapi are dereferenced),
#   2. freezes the git-derived version info into the copied Kbuild,
#   3. wires it into drivers/Makefile + drivers/Kconfig,
#   4. appends kernel/<variant>.config to android_rpi5_defconfig,
#   5. applies the extra kernel patches in kernel/patches/.
#
# Usage: integrate-ksu.sh <kernel-common-dir> <bakasu|finasu> [<checkout-dir>|<git-ref>]
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KDIR="$(realpath "${1:?usage: $0 <kernel-common-dir> <bakasu|finasu> [dir|ref]}")"
VARIANT="${2:?usage: $0 <kernel-common-dir> <bakasu|finasu> [dir|ref]}"

case "$VARIANT" in
  bakasu) NAME=BakaSU; URL="${BAKASU_URL:-https://github.com/Baka-SU/BakaSU}"; DEFREF=main ;;
  finasu) NAME=FinaSU; URL="${FINASU_URL:-https://github.com/LyraVoid/FinaSU}"; DEFREF=master ;;
  *) echo "unknown variant: $VARIANT (bakasu|finasu)" >&2; exit 1 ;;
esac
ARG3="${3:-$DEFREF}"

[ -f "$KDIR/Makefile" ] && [ -d "$KDIR/drivers" ] || { echo "not a kernel tree: $KDIR" >&2; exit 1; }

if [ -d "$ARG3" ]; then
  KSU="$(realpath "$ARG3")"
else
  KSU="$(mktemp -d)/$NAME"
  git clone --quiet "$URL" "$KSU"
  git -C "$KSU" checkout --quiet "$ARG3"
fi
# Version codes are derived from the commit count, so full history is required.
if [ -f "$KSU/.git/shallow" ]; then
  git -C "$KSU" fetch --quiet --unshallow --tags
fi

COUNT="$(git -C "$KSU" rev-list --count HEAD)"
TAG="$(git -C "$KSU" describe --abbrev=0 --tags 2>/dev/null || true)"
SHA="$(git -C "$KSU" rev-parse --short=8 HEAD)"
BRANCH="$(git -C "$KSU" branch --show-current 2>/dev/null || true)"
BRANCH="${BRANCH:-$DEFREF}"

DST="$KDIR/drivers/kernelsu"
rm -rf "$DST"
mkdir -p "$DST"
cp -aL "$KSU/kernel/." "$DST/"

python3 - "$VARIANT" "$DST/Kbuild" "$COUNT" "$TAG" "$SHA" "$BRANCH" <<'EOF'
import re, sys
variant, path, count, tag, sha, branch = sys.argv[1:]
src = open(path).read()

def sub(pat, rep, flags=re.M):
    global src
    src, n = re.subn(pat, lambda m: rep, src, count=1, flags=flags)
    if n != 1:
        sys.exit(f'integrate-ksu ({variant}): pattern not found in Kbuild: {pat}')

if variant == 'bakasu':
    tag = tag or 'v4.1.0'
    sub(r'^LOCAL_GIT_EXISTS := .*$', 'LOCAL_GIT_EXISTS := 1')
    sub(r'^\$\(shell cd \$\(KSU_SRC\); \[ -f \.\./\.git/shallow \].*$',
        '# (git unshallow removed: version frozen by integrate-ksu.sh)')
    sub(r'^KSU_LOCAL_VERSION := .*$', f'KSU_LOCAL_VERSION := {count}')
    sub(r'^KSU_TAG_NAME\s*:= .*$', f'KSU_TAG_NAME    := {tag}')
    sub(r'^KSU_COMMIT_SHA\s*:= \$\(shell .*$', f'KSU_COMMIT_SHA  := {sha}')
    sub(r'^ifneq \(\$\(shell cd \$\(KSU_SRC\); \$\(GIT_BIN\) diff-index.*\n.*\nendif\n', '')
    sub(r'^KSU_BRANCH_NAME := .*$', f'KSU_BRANCH_NAME := {branch}')
else:  # finasu
    tag = (tag or 'unknown').lstrip('v')
    sub(r'^# Calculate version if git version is available$',
        '# Version frozen by integrate-ksu.sh (no .git inside the Kleaf sandbox)\n'
        f'KSU_GIT_VERSION := {count}\nKSU_GIT_VERSION_VALID := 1\n\n'
        '# Calculate version if git version is available')
    sub(r'^KSU_VERSION_TAG := \$\(shell .*$', f'KSU_VERSION_TAG := {tag}')
    sub(r'^KSU_VERSION_SHA := \$\(shell .*$', f'KSU_VERSION_SHA := {sha}')
    sub(r'^KSU_VERSION_BRANCH := \$\(shell .*$', f'KSU_VERSION_BRANCH := {branch}')
    # Fail instead of silently dropping the preinit runner.
    src = 'KSU_REQUIRE_PREINIT := 1\n' + src
open(path, 'w').write(src)
EOF
echo "[+] $NAME ${TAG:-untagged} ($SHA, $COUNT commits) vendored into drivers/kernelsu"

grep -q 'kernelsu/' "$KDIR/drivers/Makefile" || printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> "$KDIR/drivers/Makefile"
grep -q 'drivers/kernelsu/Kconfig' "$KDIR/drivers/Kconfig" || \
  sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"\n' "$KDIR/drivers/Kconfig"
echo "[+] Wired into drivers/Makefile and drivers/Kconfig"

DEFCONFIG="$KDIR/arch/arm64/configs/android_rpi5_defconfig"
sed -i '/^CONFIG_KSU[_=]/d; /^# CONFIG_KSU[_ ]/d' "$DEFCONFIG"
cat "$HERE/$VARIANT.config" >> "$DEFCONFIG"
echo "[+] Enabled $NAME in $(basename "$DEFCONFIG")"

for p in "$HERE"/patches/*.patch; do
  [ -e "$p" ] || continue
  if patch -d "$KDIR" -p1 -R --dry-run -s -f < "$p" >/dev/null 2>&1; then
    echo "[=] already applied: $(basename "$p")"
  else
    patch -d "$KDIR" -p1 -s < "$p"
    echo "[+] applied: $(basename "$p")"
  fi
done

echo "[+] Done: $NAME integrated into $KDIR"
