#!/bin/sh
# Builds Bindle.app next to this script. Usage: ./build.sh [run]
set -e
cd "$(dirname "$0")"
swift build -c release
APP=Bindle.app
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS"
cp .build/release/Bindle "$APP/Contents/MacOS/Bindle"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources" && cp Icon/Bindle.icns "$APP/Contents/Resources/Bindle.icns"
# The accent colour (terracotta by day, amber by night) lives in an asset catalog: it's the only way macOS
# lets an app colour its sidebar selection, focus rings and checkboxes.
xcrun actool Assets.xcassets --compile "$APP/Contents/Resources" --platform macosx --minimum-deployment-target 15.0 \
  --output-format human-readable-text --notices --warnings > /dev/null
# A real identity keeps the same signature across builds, so macOS remembers Bindle's permissions (Full Disk Access).
ID=$(security find-identity -v -p codesigning | grep -m1 "Apple Development" | awk '{print $2}')
codesign -s "${ID:--}" --force "$APP"
[ "$1" = run ] && open "$APP"
echo "Built $APP"
