#!/bin/sh
# Renders card.html to website/assets/og.png at 1200x630.
cd "$(dirname "$0")"
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=1 --window-size=1200,630 --virtual-time-budget=3000 \
  --allow-file-access-from-files --screenshot="$PWD/../../website/assets/og.png" "file://$PWD/card.html" 2>/dev/null
