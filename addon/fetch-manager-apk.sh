#!/usr/bin/env bash
#
# Download the manager app (APK) of a KernelSU-based root solution from the
# latest GitHub release of its repository.
#
# Usage: addon/fetch-manager-apk.sh <owner/repo> <output.apk> [<release-tag>]
#   e.g. addon/fetch-manager-apk.sh Baka-SU/BakaSU   dist/BakaSU-manager.apk
#        addon/fetch-manager-apk.sh LyraVoid/FinaSU  dist/FinaSU-manager.apk
# GH_TOKEN / GITHUB_TOKEN is used for the API call when set (rate limits).
#
set -euo pipefail
REPO="${1:?usage: $0 <owner/repo> <output.apk> [tag]}"
OUT="${2:?usage: $0 <owner/repo> <output.apk> [tag]}"
TAG="${3:-}"

if [ -n "$TAG" ]; then API="https://api.github.com/repos/$REPO/releases/tags/$TAG"
else API="https://api.github.com/repos/$REPO/releases/latest"; fi
AUTH=()
TOKEN="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
[ -n "$TOKEN" ] && AUTH=(-H "Authorization: Bearer $TOKEN")

URL="$(curl -fsSL "${AUTH[@]}" "$API" | python3 -c '
import json, sys
rel = json.load(sys.stdin)
apks = [a["browser_download_url"] for a in rel.get("assets", []) if a["name"].lower().endswith(".apk")]
# Prefer release/universal/arm64 builds over debug or other-ABI splits.
def rank(u):
    l = u.lower()
    return ("debug" in l, not any(k in l for k in ("release", "universal", "arm64")), len(l))
apks.sort(key=rank)
print(apks[0] if apks else "")
')"
[ -n "$URL" ] || { echo "No APK asset in $API" >&2; exit 1; }
echo "[+] $REPO manager: $URL"
mkdir -p "$(dirname "$OUT")"
curl -fL --retry 3 -o "$OUT.tmp" "$URL"
mv "$OUT.tmp" "$OUT"
