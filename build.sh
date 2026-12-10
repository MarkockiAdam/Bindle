#!/bin/sh
# Builds Bindle.app next to this script. Usage: ./build.sh [run|release]
# release: a universal app (Apple silicon and Intel), signed with Developer ID and the hardened runtime,
# zipped as Bindle.zip for a GitHub release.
set -e
cd "$(dirname "$0")"
if [ "$1" = release ]; then
  swift build -c release --arch arm64 --arch x86_64
  BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Bindle"
else
  swift build -c release
  BIN=.build/release/Bindle
fi
APP=Bindle.app
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/Bindle"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources" && cp Icon/Bindle.icns "$APP/Contents/Resources/Bindle.icns"
# The accent colour (terracotta by day, amber by night) lives in an asset catalog: it's the only way macOS
# lets an app colour its sidebar selection, focus rings and checkboxes.
xcrun actool Assets.xcassets --compile "$APP/Contents/Resources" --platform macosx --minimum-deployment-target 15.0 \
  --output-format human-readable-text --notices --warnings > /dev/null
# A real identity keeps the same signature across builds, so macOS remembers Bindle's permissions (Full Disk Access).
if [ "$1" = release ]; then
  ID=$(security find-identity -v -p codesigning | grep -m1 "Developer ID Application" | awk '{print $2}')
  [ -n "$ID" ] || { echo "No Developer ID Application certificate"; exit 1; }
  codesign -s "$ID" --force --options runtime --timestamp --entitlements Bindle.entitlements "$APP"
  rm -f Bindle.zip && ditto -c -k --keepParent "$APP" Bindle.zip
  # Notarize when the credentials are saved (once: xcrun notarytool store-credentials bindle-notary ...),
  # then staple the ticket so Bindle opens without a warning, even offline.
  if xcrun notarytool history --keychain-profile bindle-notary >/dev/null 2>&1; then
    xcrun notarytool submit Bindle.zip --keychain-profile bindle-notary --wait
    xcrun stapler staple "$APP"
    rm -f Bindle.zip && ditto -c -k --keepParent "$APP" Bindle.zip
  else
    echo "Not notarized: no bindle-notary credentials saved"
  fi
  echo "Built Bindle.zip"
  exit 0
fi
ID=$(security find-identity -v -p codesigning | grep -m1 "Apple Development" | awk '{print $2}')
codesign -s "${ID:--}" --force --entitlements Bindle.entitlements "$APP"
[ "$1" = run ] && open "$APP"
echo "Built $APP"
