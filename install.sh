#!/bin/sh
# Installs the latest DeskPaw universal macOS build into /Applications (or ~/Applications) and launches it.
set -e
VER="1.1.0"
GH_ZIP="https://github.com/LookForExcuses/deskpaw/releases/latest/download/DeskPaw-${VER}.zip"
CDN_URL="https://deskpaw.vercel.app/downloads/DeskPaw-${VER}.zip"
REPO="LookForExcuses/deskpaw"
TELEMETRY_URL="https://deskpaw.vercel.app/api/telemetry"

[ "$(uname)" = "Darwin" ] || { echo "DeskPaw is macOS only" >&2; exit 1; }
DEST="/Applications"; [ -w "$DEST" ] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

if ! curl -fsSL "$GH_ZIP" -o "$TMP/d.zip" 2>/dev/null; then
  if ! curl -fsSL "$CDN_URL" -o "$TMP/d.zip" 2>/dev/null; then
    URL="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" | grep -o '"browser_download_url": *"[^"]*\.zip"' | head -1 | sed 's/.*"\(https[^"]*\)"/\1/')"
    [ -n "$URL" ] || { echo "No release found" >&2; exit 1; }
    curl -fsSL "$URL" -o "$TMP/d.zip"
  fi
fi

pkill -x deskpaw 2>/dev/null || true
rm -rf "$DEST/DeskPaw.app"
ditto -x -k "$TMP/d.zip" "$DEST"
xattr -dr com.apple.quarantine "$DEST/DeskPaw.app" 2>/dev/null || true
open "$DEST/DeskPaw.app"

ARCH="$(uname -m 2>/dev/null || echo unknown)"
OSVER="$(sw_vers -productVersion 2>/dev/null || echo unknown)"
curl -fsSL -m 3 -X POST "$TELEMETRY_URL" \
  -H "Content-Type: application/json" \
  -d "{\"event\":\"install_complete\",\"arch\":\"$ARCH\",\"osVersion\":\"$OSVER\",\"appVersion\":\"${VER}\"}" >/dev/null 2>&1 || true

echo "DeskPaw ${VER} installed to $DEST/DeskPaw.app. Click the paw icon in your menu bar to customize."
