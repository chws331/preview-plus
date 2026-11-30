#!/usr/bin/env bash
set -euo pipefail

APP_PATH="${1:?Usage: $0 <path-to-Preview Plus.app>}"

if [[ ! -d "$APP_PATH" ]]; then
    echo "error: app bundle not found: $APP_PATH" >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSION_CONFIG="$SCRIPT_DIR/../Version.xcconfig"
EXPECTED_VER=$(grep "^MARKETING_VERSION" "$VERSION_CONFIG" | sed -E 's/^[A-Z_]+ *= *//')
EXPECTED_BUILD=$(grep "^CURRENT_PROJECT_VERSION" "$VERSION_CONFIG" | sed -E 's/^[A-Z_]+ *= *//')

echo "=== Preview Plus Bundle Audit ==="
echo "Bundle: $APP_PATH"

# 1. Size breakdown
TOTAL_KB=$(du -sk "$APP_PATH" | awk '{print $1}')
TOTAL_MB=$(awk -v kb="$TOTAL_KB" 'BEGIN { printf "%.2f", kb / 1024 }')
echo "Total bundle size: ${TOTAL_MB} MB (${TOTAL_KB} KB)"

if [[ -d "$APP_PATH/Contents/Frameworks/PreviewCore.framework" ]]; then
    CORE_KB=$(du -sk "$APP_PATH/Contents/Frameworks/PreviewCore.framework" | awk '{print $1}')
    echo "  PreviewCore.framework: ${CORE_KB} KB"
else
    echo "FAIL: Missing Contents/Frameworks/PreviewCore.framework" >&2
    exit 1
fi

for ext in ArchiveFolderQuickLook MarkdownQuickLook CodeQuickLook DataQuickLook; do
    EXT_PATH="$APP_PATH/Contents/PlugIns/${ext}.appex"
    if [[ ! -d "$EXT_PATH" ]]; then
        echo "FAIL: Missing ${ext}.appex" >&2
        exit 1
    fi
    EXT_KB=$(du -sk "$EXT_PATH" | awk '{print $1}')
    echo "  ${ext}.appex: ${EXT_KB} KB"
done

if (( TOTAL_KB > 10240 )); then
    echo "FAIL: Bundle exceeds 10 MB limit (${TOTAL_MB} MB)" >&2
    exit 1
fi
echo "PASS: Bundle size <= 10 MB"

# 2. Single PreviewCore.framework copy
FRAMEWORK_COPIES=$(find "$APP_PATH" -name "PreviewCore.framework" -type d | wc -l | tr -d ' ')
if [[ "$FRAMEWORK_COPIES" != "1" ]]; then
    echo "FAIL: Expected exactly 1 PreviewCore.framework copy, found $FRAMEWORK_COPIES" >&2
    exit 1
fi
echo "PASS: Exactly 1 PreviewCore.framework in Contents/Frameworks/"

# 3. Verify otool -L links @rpath/PreviewCore.framework for all 4 extensions
for ext in ArchiveFolderQuickLook MarkdownQuickLook CodeQuickLook DataQuickLook; do
    BIN="$APP_PATH/Contents/PlugIns/${ext}.appex/Contents/MacOS/${ext}"
    if ! otool -L "$BIN" | grep -q "@rpath/PreviewCore.framework/Versions/A/PreviewCore"; then
        echo "FAIL: ${ext} does not link @rpath/PreviewCore.framework" >&2
        otool -L "$BIN"
        exit 1
    fi
done
echo "PASS: All 4 extensions dynamically link @rpath/PreviewCore.framework"

# 4. Vendor JS isolation (only MarkdownQuickLook.appex)
NON_MD_JS=$(find "$APP_PATH/Contents/PlugIns/ArchiveFolderQuickLook.appex" \
                 "$APP_PATH/Contents/PlugIns/CodeQuickLook.appex" \
                 "$APP_PATH/Contents/PlugIns/DataQuickLook.appex" \
                 "$APP_PATH/Contents/Frameworks" \
                 -name "*.js" -o -name "katex*" -o -name "pele*" -o -name "highlight*" -o -name "purify*" 2>/dev/null || true)
if [[ -n "$NON_MD_JS" ]]; then
    echo "FAIL: Vendor assets leaked outside MarkdownQuickLook.appex:" >&2
    echo "$NON_MD_JS" >&2
    exit 1
fi
echo "PASS: Vendor JS/CSS assets isolated to MarkdownQuickLook.appex"

# 5. Host Info.plist checks (no CFBundleDocumentTypes, no Sparkle, no Sentry)
HOST_PLIST="$APP_PATH/Contents/Info.plist"
if /usr/libexec/PlistBuddy -c "Print :CFBundleDocumentTypes" "$HOST_PLIST" >/dev/null 2>&1; then
    echo "FAIL: Host Info.plist must not declare CFBundleDocumentTypes" >&2
    exit 1
fi
if /usr/libexec/PlistBuddy -c "Print :SUFeedURL" "$HOST_PLIST" >/dev/null 2>&1; then
    echo "FAIL: Host Info.plist must not contain Sparkle SUFeedURL" >&2
    exit 1
fi
APP_VER=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$HOST_PLIST")
APP_BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$HOST_PLIST")
if [[ "$APP_VER" != "$EXPECTED_VER" || "$APP_BUILD" != "$EXPECTED_BUILD" ]]; then
    echo "FAIL: Expected version $EXPECTED_VER ($EXPECTED_BUILD), got $APP_VER ($APP_BUILD)" >&2
    exit 1
fi
echo "PASS: Host Info.plist clean, version $APP_VER ($APP_BUILD)"

# 6. Extension Info.plist & entitlements checks
for ext in ArchiveFolderQuickLook MarkdownQuickLook CodeQuickLook DataQuickLook; do
    PLIST="$APP_PATH/Contents/PlugIns/${ext}.appex/Contents/Info.plist"
    if /usr/libexec/PlistBuddy -c "Print :UTExportedTypeDeclarations" "$PLIST" >/dev/null 2>&1; then
        echo "FAIL: ${ext} must use UTImportedTypeDeclarations, not UTExportedTypeDeclarations" >&2
        exit 1
    fi
    EXT_VER=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST")
    EXT_BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$PLIST")
    if [[ "$EXT_VER" != "$EXPECTED_VER" || "$EXT_BUILD" != "$EXPECTED_BUILD" ]]; then
        echo "FAIL: ${ext} version mismatch: $EXT_VER ($EXT_BUILD)" >&2
        exit 1
    fi

    ENT_OUT=$(codesign -d --entitlements :- "$APP_PATH/Contents/PlugIns/${ext}.appex" 2>/dev/null || true)
    if [[ "$ext" == "MarkdownQuickLook" ]]; then
        if ! echo "$ENT_OUT" | grep -q "com.apple.security.temporary-exception.files.absolute-path.read-only"; then
            echo "FAIL: MarkdownQuickLook missing read-only absolute-path exception" >&2
            exit 1
        fi
    else
        if echo "$ENT_OUT" | grep -q "com.apple.security.temporary-exception.files.absolute-path.read-only"; then
            echo "FAIL: ${ext} must not carry absolute-path read-only exception" >&2
            exit 1
        fi
    fi
done
echo "PASS: Extension Info.plist & minimal sandbox entitlements verified"

# 7. Zero Sparkle / Sentry artifacts
if find "$APP_PATH" -iname "*Sparkle*" -o -iname "*Sentry*" | grep -q .; then
    echo "FAIL: Sparkle or Sentry artifacts found inside app bundle" >&2
    exit 1
fi
echo "PASS: Zero Sparkle / Sentry artifacts"
echo "=== ALL AUDIT CHECKS PASSED ==="
