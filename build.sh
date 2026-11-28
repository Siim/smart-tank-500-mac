#!/bin/bash
# Builds "HP Smart Tank 500 Color Setup" and packages it as a DMG in build/.
#
#   ./build.sh                                   build and sign with Developer ID
#   NOTARY_PROFILE=my-profile ./build.sh         ...then notarize and staple
#   SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./build.sh
#   SIGNING_IDENTITY=- ./build.sh                ad-hoc signature, for local use only
#
# NOTARY_PROFILE is a keychain profile made once with `xcrun notarytool store-credentials`.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/build"
APP_NAME="HP Smart Tank 500 Color Setup"
EXECUTABLE="SmartTank500ColorSetup"
MIN_MACOS="12.0"
IDENTITY="${SIGNING_IDENTITY:-Developer ID Application: Haugas Development OU (5ZJ9N8WURW)}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
APP="$OUT/$APP_NAME.app"
DMG="$OUT/$APP_NAME.dmg"

if [ "$IDENTITY" = "-" ] && [ -n "$NOTARY_PROFILE" ]; then
  echo "Ad-hoc signed builds can't be notarized." >&2
  exit 1
fi

step() { printf '\n==> %s\n' "$*"; }

# Apple's timestamp server occasionally doesn't answer; try a few times.
retry() {
  local attempt
  for attempt in 1 2 3; do
    "$@" && return 0
    echo "Attempt $attempt failed; retrying in 5 seconds..." >&2
    sleep 5
  done
  return 1
}

sign() {
  if [ "$IDENTITY" = "-" ]; then
    codesign --force --sign - "$1"
  elif [ "${1##*.}" = "app" ]; then
    retry codesign --force --options runtime --timestamp --sign "$IDENTITY" "$1"
  else
    retry codesign --force --timestamp --sign "$IDENTITY" "$1"
  fi
}

notarize() {
  local file="$1" log id
  log="$(mktemp -t notary)"
  step "Notarizing $(basename "$file") (usually takes a few minutes)"
  xcrun notarytool submit "$file" --keychain-profile "$NOTARY_PROFILE" --wait 2>&1 | tee "$log"
  if ! grep -q 'status: Accepted' "$log"; then
    id="$(awk '/^  id: / { print $2; exit }' "$log")"
    [ -n "$id" ] && xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE"
    echo "Notarization failed." >&2
    exit 1
  fi
  rm -f "$log"
}

mkdir -p "$OUT"
rm -rf "$APP" "$DMG" "$OUT/AppIcon.iconset" "$OUT/dmg-staging"

step "Compiling (Apple silicon + Intel)"
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos$MIN_MACOS" \
    "$ROOT/Sources/Setup.swift" "$ROOT/Sources/Views.swift" "$ROOT/Sources/main.swift" \
    -o "$OUT/$EXECUTABLE-$arch"
done
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "$OUT/$EXECUTABLE-arm64" "$OUT/$EXECUTABLE-x86_64" \
  -output "$APP/Contents/MacOS/$EXECUTABLE"
rm -f "$OUT/$EXECUTABLE-arm64" "$OUT/$EXECUTABLE-x86_64"

step "Assembling the app"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp "$ROOT/Resources/HP_Smart_Tank_500_Color.ppd" "$ROOT/Resources/Color test page.pdf" \
  "$APP/Contents/Resources/"
swift "$ROOT/Tools/icon.swift" "$OUT/icon-1024.png"
ICONSET="$OUT/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$OUT/icon-1024.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" "$OUT/icon-1024.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

step "Signing the app"
sign "$APP"
codesign --verify --strict --verbose=2 "$APP"

if [ -n "$NOTARY_PROFILE" ]; then
  ditto -c -k --keepParent "$APP" "$OUT/app-for-notary.zip"
  notarize "$OUT/app-for-notary.zip"
  rm -f "$OUT/app-for-notary.zip"
  xcrun stapler staple "$APP"
fi

step "Building the disk image"
STAGING="$OUT/dmg-staging"
mkdir -p "$STAGING"
ditto "$APP" "$STAGING/$APP_NAME.app"
cp "$ROOT/DMG/Read Me.txt" "$STAGING/"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -fs HFS+ -format UDZO \
  -imagekey zlib-level=9 -ov "$DMG" >/dev/null
rm -rf "$STAGING"
sign "$DMG"

if [ -n "$NOTARY_PROFILE" ]; then
  notarize "$DMG"
  xcrun stapler staple "$DMG"
  step "Gatekeeper checks"
  spctl --assess --type execute --verbose=2 "$APP"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
  xcrun stapler validate "$DMG"
fi

step "Done"
echo "$DMG"
shasum -a 256 "$DMG"
