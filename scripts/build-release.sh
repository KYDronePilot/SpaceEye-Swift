#!/bin/bash
#
# Build SpaceEye for one kind of Mac, as a zip for distribution outside of the Mac App Store.
#
# usage: scripts/build-release.sh <arm64|x86_64>
#
# The zip is written to dist/: SpaceEye-<version>-mac-apple-silicon.zip (arm64) or
# SpaceEye-<version>-mac-intel.zip (x86_64).
#
# Environment:
#   SIGNING_IDENTITY   Certificate to sign with, such as "Developer ID Application". Without it,
#                      the app is signed ad hoc: fine for trying a build on the Mac that made
#                      it, but Gatekeeper turns it away everywhere else.
#   DEVELOPMENT_TEAM   Team the certificate belongs to (default: the team in the Xcode project)
#   NOTARY_KEY_PATH    App Store Connect API key (.p8 file) to notarize with. Without it, the
#   NOTARY_KEY_ID      app is not notarized. All three are needed, and so is a certificate.
#   NOTARY_ISSUER_ID
#
set -euo pipefail

ARCH="${1:-}"
case "$ARCH" in
    arm64) LABEL="apple-silicon" ;;
    x86_64) LABEL="intel" ;;
    *)
        echo "usage: $0 <arm64|x86_64>" >&2
        exit 64
        ;;
esac

cd "$(dirname "$0")/.."

IDENTITY="${SIGNING_IDENTITY:--}"
BUILD_DIR="build/$ARCH"
DIST_DIR="dist"

SIGNING_SETTINGS=(CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$IDENTITY" PROVISIONING_PROFILE_SPECIFIER=)
if [ "$IDENTITY" = "-" ]; then
    echo "==> Building for $ARCH, signed ad hoc"
    SIGNING_SETTINGS+=(DEVELOPMENT_TEAM=)
else
    echo "==> Building for $ARCH, signed with: $IDENTITY"
    # Notarization needs a secure timestamp in every signature
    SIGNING_SETTINGS+=(OTHER_CODE_SIGN_FLAGS=--timestamp)
    if [ -n "${DEVELOPMENT_TEAM:-}" ]; then
        SIGNING_SETTINGS+=("DEVELOPMENT_TEAM=$DEVELOPMENT_TEAM")
    fi
fi

rm -rf "$BUILD_DIR"
mkdir -p "$DIST_DIR"

# CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO keeps the debugging entitlement (get-task-allow) out of
# the signature, which notarization does not accept
xcodebuild \
    -project SpaceEyePlus.xcodeproj \
    -scheme SpaceEyePlus \
    -configuration Release \
    -destination "generic/platform=macOS" \
    -derivedDataPath "$BUILD_DIR" \
    "ARCHS=$ARCH" \
    ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    "${SIGNING_SETTINGS[@]}" \
    build

APP="$BUILD_DIR/Build/Products/Release/SpaceEye.app"
LAUNCHER="$APP/Contents/Library/LoginItems/SpaceEyePlusLauncher.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
ZIP="$DIST_DIR/SpaceEye-$VERSION-mac-$LABEL.zip"

echo "==> Checking the build"
for binary in "$APP/Contents/MacOS/SpaceEye" "$LAUNCHER/Contents/MacOS/SpaceEyePlusLauncher"; do
    archs="$(lipo -archs "$binary")"
    if [ "$archs" != "$ARCH" ]; then
        echo "error: $binary is built for '$archs', not '$ARCH'" >&2
        exit 1
    fi
done
codesign --verify --deep --strict --verbose=2 "$APP"
if codesign --display --entitlements - --xml "$APP" 2>/dev/null | grep -q "get-task-allow"; then
    echo "error: the app is signed with the debugging entitlement (get-task-allow)" >&2
    exit 1
fi

# ditto keeps what zip loses (symbolic links, extended attributes), as Finder's Compress does
make_zip() {
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
}
make_zip

if [ -n "${NOTARY_KEY_PATH:-}" ]; then
    if [ "$IDENTITY" = "-" ]; then
        echo "error: an app signed ad hoc can't be notarized: set SIGNING_IDENTITY" >&2
        exit 1
    fi
    echo "==> Notarizing (this takes a few minutes)"
    xcrun notarytool submit "$ZIP" \
        --key "$NOTARY_KEY_PATH" \
        --key-id "$NOTARY_KEY_ID" \
        --issuer "$NOTARY_ISSUER_ID" \
        --wait --timeout 45m
    # Attach the notarization ticket to the app, so it opens on a Mac that is offline, and zip
    # the app again with the ticket in it
    xcrun stapler staple "$APP"
    make_zip
    xcrun stapler validate "$APP"
    spctl --assess --type execute --verbose=2 "$APP"
else
    echo "==> Not notarizing (no NOTARY_KEY_PATH)"
fi

echo "==> Built $ZIP"
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$ZIP")")
