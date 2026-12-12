#!/bin/sh
# Builds Zeigmal, puts it into /Applications and starts it.
set -eu
cd "$(dirname "$0")/.."
scripts/build-app.sh
target=/Applications/Zeigmal.app
signature() { codesign -dvvv "$1" 2>&1 | grep '^CDHash=' || true; }
old=$(signature "$target")
pkill -x Zeigmal 2>/dev/null && sleep 1 || true
rm -rf "$target"
mv build/Zeigmal.app "$target"
# Without a certificate macOS ties the permission to this exact build. The old entry would still
# look switched on but do nothing, so remove it and let the app ask again.
if [ -z "${CODESIGN_IDENTITY:-}" ] && [ -n "$old" ] && [ "$old" != "$(signature "$target")" ]; then
    tccutil reset ListenEvent xyz.wiemers.zeigmal || true
    echo "New build: please allow Input Monitoring again."
fi
open "$target"
