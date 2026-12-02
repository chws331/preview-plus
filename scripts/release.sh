#!/usr/bin/env bash
#
# Release Preview Plus via Developer ID archive, notarization, and DMG packaging.
# Source of truth: Version.xcconfig and CHANGELOG.md.

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION_CONFIG="$PROJECT_ROOT/Version.xcconfig"
SCHEME="PreviewPlus"
PROJECT="$PROJECT_ROOT/PreviewPlus.xcodeproj"
DIST_DIR="$PROJECT_ROOT/dist"

read_xcconfig() {
    grep "^$1" "$VERSION_CONFIG" | sed -E 's/^[A-Z_]+ *= *//'
}

VERSION="$(read_xcconfig MARKETING_VERSION)"
BUILD="$(read_xcconfig CURRENT_PROJECT_VERSION)"
ARCHIVE_PATH="$DIST_DIR/PreviewPlus-${VERSION}.xcarchive"
EXPORT_DIR="$(mktemp -d /tmp/previewplus-export-XXXXXX)"
trap 'rm -rf "$EXPORT_DIR"' EXIT
DMG_PATH="$DIST_DIR/PreviewPlus-${VERSION}.dmg"

echo "Building Preview Plus v${VERSION} (${BUILD})..."
rm -rf "$ARCHIVE_PATH" "$DIST_DIR/export"
mkdir -p "$DIST_DIR"

xcodebuild \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    archive

APP_PATH="$ARCHIVE_PATH/Products/Applications/Preview Plus.app"
ditto --norsrc "$APP_PATH" "$EXPORT_DIR/Preview Plus.app"
xattr -cr "$EXPORT_DIR/Preview Plus.app"
codesign --verify --deep --strict "$EXPORT_DIR/Preview Plus.app"

bash "$PROJECT_ROOT/scripts/check-bundle-metrics.sh" "$EXPORT_DIR/Preview Plus.app"

if command -v create-dmg >/dev/null 2>&1; then
    create-dmg --volname "Preview Plus ${VERSION}" "$DMG_PATH" "$EXPORT_DIR"
else
    hdiutil create -volname "Preview Plus ${VERSION}" -srcfolder "$EXPORT_DIR" -ov -format UDZO "$DMG_PATH"
fi

echo "Release artifact created at $DMG_PATH"
