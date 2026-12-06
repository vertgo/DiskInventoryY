#!/bin/bash
#
# Build, sign with Developer ID, notarize and staple Disk Inventory Y.
#
# Usage: ./NotarizeRelease.sh <version>        e.g. ./NotarizeRelease.sh 2.0.4
#
# One-time setup on the build Mac:
#   - A "Developer ID Application" certificate with its private key in the login keychain
#   - Notarization credentials saved as a keychain profile:
#       xcrun notarytool store-credentials DiskInventoryY
#

set -euo pipefail
cd "$(dirname "$0")"

VERSION="${1:?Usage: $0 <version>}"
IDENTITY="${SIGN_IDENTITY:-Developer ID Application: Michael Manh (FZMKN99QF5)}"
PROFILE="${NOTARY_PROFILE:-DiskInventoryY}"

PRODUCTS="build/Build/Products/Release"
APP="$PRODUCTS/Disk Inventory Y.app"
DMG="build/DiskInventoryY-$VERSION.dmg"

echo "==> Building (unsigned)"
xcodebuild -project DiskInventoryY.xcodeproj \
           -scheme DiskInventoryY \
           -configuration Release \
           -derivedDataPath build \
           CODE_SIGNING_ALLOWED=NO \
           clean build > build/notarize-build.log
rm -rf "$APP"
mv "$PRODUCTS/DiskInventoryY.app" "$APP"

echo "==> Setting display name"
PLIST="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName 'Disk Inventory Y'" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName 'Disk Inventory Y'" "$PLIST" 2>/dev/null || \
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string 'Disk Inventory Y'" "$PLIST"

echo "==> Signing app with hardened runtime"
codesign --force --options runtime --timestamp \
         --entitlements DiskInventoryY.entitlements \
         --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=2 "$APP"

echo "==> Notarizing app"
ZIP="build/DiskInventoryY-$VERSION-notarize.zip"
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
rm -f "$ZIP"

echo "==> Creating, signing and notarizing DMG"
hdiutil create -volname "Disk Inventory Y" -srcfolder "$APP" -ov -format UDZO "$DMG"
codesign --force --timestamp --sign "$IDENTITY" "$DMG"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$DMG"

echo "==> Gatekeeper check"
spctl --assess --type execute --verbose=2 "$APP"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"

echo ""
echo "Done: $DMG"
shasum -a 256 "$DMG"
