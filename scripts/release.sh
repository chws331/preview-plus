#!/usr/bin/env bash
#
# Release Preview Plus via xcarchive export, optional notarization, and DMG packaging.
# Source of truth: Version.xcconfig (and optional Secrets.xcconfig).
#
# Optional environment variables:
#   EXPORT_OPTIONS_PLIST  Path to ExportOptions.plist (uses xcodebuild -exportArchive when set)
#   NOTARY_PROFILE        Keychain profile for `xcrun notarytool submit` (notarizes + staples DMG when set)

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION_CONFIG="$PROJECT_ROOT/Version.xcconfig"
SECRETS_CONFIG="$PROJECT_ROOT/Secrets.xcconfig"
SCHEME="PreviewPlus"
PROJECT="$PROJECT_ROOT/PreviewPlus.xcodeproj"
DIST_DIR="$PROJECT_ROOT/dist"

read_xcconfig() {
    local key="$1"
    local value=""
    for cfg in "$VERSION_CONFIG" "$SECRETS_CONFIG"; do
        if [[ -f "$cfg" ]]; then
            local match
            match=$(grep -E "^[[:space:]]*${key}[[:space:]]*=" "$cfg" | tail -n 1 | sed -E 's/^[^=]*=[[:space:]]*//; s/[[:space:]]*$//' || true)
            if [[ -n "$match" ]]; then
                value="$match"
            fi
        fi
    done
    echo "$value"
}

VERSION="$(read_xcconfig MARKETING_VERSION)"
BUILD="$(read_xcconfig CURRENT_PROJECT_VERSION)"
ARCHIVE_PATH="$DIST_DIR/PreviewPlus-${VERSION}.xcarchive"
EXPORT_DIR="$(mktemp -d /tmp/previewplus-export-XXXXXX)"
STAGE_DIR="$(mktemp -d /tmp/previewplus-dmg-stage-XXXXXX)"
trap 'rm -rf "$EXPORT_DIR" "$STAGE_DIR"' EXIT
DMG_PATH="$DIST_DIR/PreviewPlus-${VERSION}.dmg"

echo "Building Preview Plus v${VERSION} (${BUILD})..."
rm -rf "$ARCHIVE_PATH" "$DIST_DIR/export" "$DMG_PATH"
mkdir -p "$DIST_DIR"

xcodebuild \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    archive

if [[ -n "${EXPORT_OPTIONS_PLIST:-}" ]]; then
    xcodebuild \
        -exportArchive \
        -archivePath "$ARCHIVE_PATH" \
        -exportPath "$EXPORT_DIR" \
        -exportOptionsPlist "$EXPORT_OPTIONS_PLIST"
else
    echo "WARNING: EXPORT_OPTIONS_PLIST not set; copying archive product directly without Developer ID export." >&2
    APP_PATH="$ARCHIVE_PATH/Products/Applications/Preview Plus.app"
    ditto --norsrc "$APP_PATH" "$EXPORT_DIR/Preview Plus.app"
fi

xattr -cr "$EXPORT_DIR/Preview Plus.app"
codesign --verify --deep --strict "$EXPORT_DIR/Preview Plus.app"

bash "$PROJECT_ROOT/scripts/check-bundle-metrics.sh" "$EXPORT_DIR/Preview Plus.app"

ditto --norsrc "$EXPORT_DIR/Preview Plus.app" "$STAGE_DIR/Preview Plus.app"

if command -v create-dmg >/dev/null 2>&1; then
    create-dmg --volname "Preview Plus ${VERSION}" "$DMG_PATH" "$STAGE_DIR"
else
    hdiutil create -volname "Preview Plus ${VERSION}" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH"
fi

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG_PATH"
else
    echo "WARNING: NOTARY_PROFILE not set; skipping Apple notarization and stapling." >&2
fi

echo "Release artifact created at $DMG_PATH"
