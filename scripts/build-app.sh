#!/bin/sh
# Builds build/Zeigmal.app. Needs only the Command Line Tools.
# Set CODESIGN_IDENTITY to a certificate name to keep the Input Monitoring permission across builds.
set -eu
cd "$(dirname "$0")/.."
swift build -c release --product Zeigmal
app=build/Zeigmal.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Zeigmal" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/Keymaps Resources/Fonts Resources/AppIcon.icns "$app/Contents/Resources/"
codesign --force --options runtime --sign "${CODESIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
echo "Built $PWD/$app"
