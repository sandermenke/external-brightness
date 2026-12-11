#!/bin/zsh
# Builds "External Brightness.app" into ./build as a universal (Apple Silicon + Intel) app.
#
#   ./build.sh              build, signed ad hoc
#   ./build.sh --install    build and copy to /Applications
#
# Set SIGN_ID to a code signing identity (see `security find-identity -v -p codesigning`)
# to keep the Accessibility permission across rebuilds. Ad hoc builds need it granted again.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="External Brightness"
EXECUTABLE="ExternalBrightness"
MIN_MACOS="13.0"
SIGN_ID="${SIGN_ID:--}"
APP="build/$APP_NAME.app"

rm -rf build
mkdir -p "$APP/Contents/MacOS"
cp Resources/Info.plist "$APP/Contents/Info.plist"

for arch in arm64 x86_64; do
  swiftc -O -swift-version 6 -target "$arch-apple-macos$MIN_MACOS" \
    Sources/*.swift -o "build/$EXECUTABLE-$arch"
done
lipo -create "build/$EXECUTABLE-arm64" "build/$EXECUTABLE-x86_64" -output "$APP/Contents/MacOS/$EXECUTABLE"
rm "build/$EXECUTABLE-arm64" "build/$EXECUTABLE-x86_64"

codesign --force --options runtime --sign "$SIGN_ID" "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x "$EXECUTABLE" 2>/dev/null || true
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" /Applications/
  open "/Applications/$APP_NAME.app"
  echo "Installed to /Applications"
fi
