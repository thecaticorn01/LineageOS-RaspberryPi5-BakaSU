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

AUTH=()
TOKEN="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
[ -n "$TOKEN" ] && AUTH=(-H "Authorization: Bearer $TOKEN")

pick_apk() { # reads a release (or list of releases) JSON on stdin
  python3 -c '
import json, sys
data = json.load(sys.stdin)
releases = data if isinstance(data, list) else [data]
def rank(u):
    l = u.lower()
    return ("debug" in l, not any(k in l for k in ("release", "universal", "arm64")), len(l))
for rel in releases:  # newest first; pre-releases included
    if rel.get("draft"):
        continue
    apks = sorted((a["browser_download_url"] for a in rel.get("assets", [])
                   if a["name"].lower().endswith(".apk")), key=rank)
    if apks:
        print(apks[0]); break
'
}

if [ -n "$TAG" ]; then
  API="https://api.github.com/repos/$REPO/releases/tags/$TAG"
  URL="$(curl -fsSL "${AUTH[@]}" "$API" | pick_apk)"
else
  # /releases/latest ignores pre-releases (e.g. BakaSU v4.2.0-rc*), so fall
  # back to the newest release of any kind that has an APK.
  API="https://api.github.com/repos/$REPO/releases/latest"
  URL="$(curl -fsSL "${AUTH[@]}" "$API" 2>/dev/null | pick_apk || true)"
  if [ -z "$URL" ]; then
    API="https://api.github.com/repos/$REPO/releases?per_page=20"
    URL="$(curl -fsSL "${AUTH[@]}" "$API" | pick_apk)"
  fi
fi
[ -n "$URL" ] || { echo "No APK asset in $API" >&2; exit 1; }
echo "[+] $REPO manager: $URL"
mkdir -p "$(dirname "$OUT")"
curl -fL --retry 3 -o "$OUT.tmp" "$URL"
mv "$OUT.tmp" "$OUT"
