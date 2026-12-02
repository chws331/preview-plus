#!/usr/bin/env bash
set -euo pipefail

APP_PATH="${1:?Usage: $0 <path-to-Preview Plus.app>}"

if [[ ! -d "$APP_PATH" ]]; then
    echo "error: app bundle not found: $APP_PATH" >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
VERSION_CONFIG="$ROOT_DIR/Version.xcconfig"
SECRETS_CONFIG="$ROOT_DIR/Secrets.xcconfig"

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

EXPECTED_VER="$(read_xcconfig MARKETING_VERSION)"
EXPECTED_BUILD="$(read_xcconfig CURRENT_PROJECT_VERSION)"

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

# 3. Verify otool -L links @rpath/PreviewCore.framework for HostApp and all 4 extensions
HOST_BIN="$APP_PATH/Contents/MacOS/Preview Plus"
if ! otool -L "$HOST_BIN" | grep -q "@rpath/PreviewCore.framework/Versions/A/PreviewCore"; then
    echo "FAIL: Preview Plus.app does not link @rpath/PreviewCore.framework" >&2
    otool -L "$HOST_BIN"
    exit 1
fi
for ext in ArchiveFolderQuickLook MarkdownQuickLook CodeQuickLook DataQuickLook; do
    BIN="$APP_PATH/Contents/PlugIns/${ext}.appex/Contents/MacOS/${ext}"
    if ! otool -L "$BIN" | grep -q "@rpath/PreviewCore.framework/Versions/A/PreviewCore"; then
        echo "FAIL: ${ext} does not link @rpath/PreviewCore.framework" >&2
        otool -L "$BIN"
        exit 1
    fi
done
echo "PASS: Host app and all 4 extensions dynamically link @rpath/PreviewCore.framework"

# 4. Vendor JS isolation and forbidden metadata resource checks
NON_MD_JS=$(find "$APP_PATH/Contents/PlugIns/ArchiveFolderQuickLook.appex" \
                 "$APP_PATH/Contents/PlugIns/CodeQuickLook.appex" \
                 "$APP_PATH/Contents/PlugIns/DataQuickLook.appex" \
                 "$APP_PATH/Contents/Frameworks" \
                 \( -name "*.js" -o -name "katex*" -o -name "pele*" -o -name "highlight*" -o -name "purify*" \) 2>/dev/null || true)
if [[ -n "$NON_MD_JS" ]]; then
    echo "FAIL: Vendor assets leaked outside MarkdownQuickLook.appex:" >&2
    echo "$NON_MD_JS" >&2
    exit 1
fi

FORBIDDEN_RES=$(find "$APP_PATH" \
    \( -iname "*LICENSE*" -o -iname "*README*" -o -name "*VERSION" -o -name "*.map" -o -name "*.d.ts" -o -name "package.json" \) \
    ! -path "*/_CodeSignature/*" \
    ! -path "*/Contents/Resources/Samples/*" 2>/dev/null || true)
if [[ -n "$FORBIDDEN_RES" ]]; then
    echo "FAIL: Non-runtime vendor/package metadata found inside bundle:" >&2
    echo "$FORBIDDEN_RES" >&2
    exit 1
fi
echo "PASS: Vendor JS/CSS assets isolated and zero non-runtime metadata files bundled"

# Helper to dump and check entitlements via PlistBuddy
ENT_TMP=$(mktemp /tmp/previewplus-ent-XXXXXX.plist)
trap 'rm -f "$ENT_TMP"' EXIT

dump_entitlements() {
    local target="$1"
    if ! codesign -d --entitlements :- "$target" > "$ENT_TMP" 2>/dev/null; then
        echo "FAIL: Unable to read entitlements from $target" >&2
        exit 1
    fi
}

# 5. Host Info.plist & entitlements checks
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

dump_entitlements "$APP_PATH"
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.app-sandbox' "$ENT_TMP" 2>/dev/null || true)" != "true" ]]; then
    echo "FAIL: Host app missing App Sandbox entitlement" >&2
    exit 1
fi
if /usr/libexec/PlistBuddy -c "Print :com.apple.security.files.user-selected.read-only" "$ENT_TMP" >/dev/null 2>&1; then
    echo "FAIL: Host app must not carry com.apple.security.files.user-selected.read-only" >&2
    exit 1
fi
if /usr/libexec/PlistBuddy -c "Print :com.apple.security.network.client" "$ENT_TMP" >/dev/null 2>&1; then
    echo "FAIL: Host app must not carry com.apple.security.network.client" >&2
    exit 1
fi
echo "PASS: Host Info.plist and entitlements clean, version $APP_VER ($APP_BUILD)"

# 6. Extension Info.plist, localizations & entitlements checks
for ext in ArchiveFolderQuickLook MarkdownQuickLook CodeQuickLook DataQuickLook; do
    EXT_PATH="$APP_PATH/Contents/PlugIns/${ext}.appex"
    PLIST="$EXT_PATH/Contents/Info.plist"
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
    EXT_LOCS=$(/usr/libexec/PlistBuddy -c "Print :CFBundleLocalizations" "$PLIST" 2>/dev/null || true)
    if ! echo "$EXT_LOCS" | grep -q "en" || ! echo "$EXT_LOCS" | grep -q "ko"; then
        echo "FAIL: ${ext} Info.plist missing en/ko CFBundleLocalizations" >&2
        exit 1
    fi

    dump_entitlements "$EXT_PATH"
    if [[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.app-sandbox' "$ENT_TMP" 2>/dev/null || true)" != "true" ]]; then
        echo "FAIL: ${ext} missing App Sandbox entitlement" >&2
        exit 1
    fi
    if ! /usr/libexec/PlistBuddy -c "Print :com.apple.security.application-groups:0" "$ENT_TMP" 2>/dev/null | grep -q "app.previewplus"; then
        echo "FAIL: ${ext} missing App Group entitlement" >&2
        exit 1
    fi
    if [[ "$ext" == "MarkdownQuickLook" ]]; then
        if ! /usr/libexec/PlistBuddy -c "Print :com.apple.security.temporary-exception.files.absolute-path.read-only" "$ENT_TMP" >/dev/null 2>&1; then
            echo "FAIL: MarkdownQuickLook missing read-only absolute-path exception" >&2
            exit 1
        fi
    else
        if /usr/libexec/PlistBuddy -c "Print :com.apple.security.network.client" "$ENT_TMP" >/dev/null 2>&1; then
            echo "FAIL: ${ext} must not carry com.apple.security.network.client" >&2
            exit 1
        fi
        if /usr/libexec/PlistBuddy -c "Print :com.apple.security.temporary-exception.files.absolute-path.read-only" "$ENT_TMP" >/dev/null 2>&1; then
            echo "FAIL: ${ext} must not carry absolute-path read-only exception" >&2
            exit 1
        fi
    fi
done
echo "PASS: Extension Info.plist, localizations, & sandbox entitlements verified"

# 7. Zero Sparkle / Sentry artifacts
if find "$APP_PATH" -iname "*Sparkle*" -o -iname "*Sentry*" | grep -q .; then
    echo "FAIL: Sparkle or Sentry artifacts found inside app bundle" >&2
    exit 1
fi
echo "PASS: Zero Sparkle / Sentry artifacts"
echo "=== ALL AUDIT CHECKS PASSED ==="
