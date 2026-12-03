#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="Eave"
DEST_APP="/Applications/${APP_NAME}.app"
BUILT_APP="build/Build/Products/Release/${APP_NAME}.app"
ENTITLEMENTS="Eave/Resources/Eave.entitlements"
KEYCHAIN="${HOME}/Library/Keychains/login.keychain-db"

# Resolve a local code-signing identity without committing any identity name.
# Order: EAVE_SIGN_IDENTITY -> MACOS_SIGN_IDENTITY -> APPLE_SIGNING_IDENTITY ->
# ~/.config/macos-codesign/identity (written by abcdlsj/macos-codesign install.sh)
# -> ad-hoc "-". CI and fresh clones therefore stay ad-hoc.
resolve_sign_identity() {
    local cand="${EAVE_SIGN_IDENTITY:-${MACOS_SIGN_IDENTITY:-${APPLE_SIGNING_IDENTITY:-}}}"
    if [[ -z "$cand" && -f "${HOME}/.config/macos-codesign/identity" ]]; then
        cand="$(sed -n '1p' "${HOME}/.config/macos-codesign/identity" | sed 's/\r$//')"
    fi
    if [[ -n "$cand" ]] && security find-identity -v -p codesigning "$KEYCHAIN" 2>/dev/null | grep -Fq "\"${cand}\""; then
        echo "$cand"
        return
    fi
    echo "-"
}

SIGN_IDENTITY="$(resolve_sign_identity)"
echo "==> Building ${APP_NAME} (Release, arm64)..."
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "⚠️  No local codesigning identity found. Falling back to ad-hoc signing."
    echo "    macOS Accessibility permission may reset across rebuilds. Run install.sh from"
    echo "    abcdlsj/macos-codesign (or set EAVE_SIGN_IDENTITY) to use a stable cert."
else
    echo "==> Using stable signing identity: ${SIGN_IDENTITY}"
fi

BUILD_REVISION="$(git describe --tags --always --dirty 2>/dev/null || true)"
xcodebuild build \
    -project Eave.xcodeproj \
    -scheme Eave \
    -configuration Release \
    -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath build \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="-" \
    EAVE_BUILD_REVISION="$BUILD_REVISION" \
    -quiet

echo "==> Signing ${BUILT_APP}..."
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    codesign --force --deep --options runtime --entitlements "$ENTITLEMENTS" --sign "-" "$BUILT_APP"
else
    codesign --force --deep --options runtime --timestamp=none --entitlements "$ENTITLEMENTS" --sign "$SIGN_IDENTITY" "$BUILT_APP"
fi

codesign --verify --deep --strict "$BUILT_APP"

echo "==> Replacing ${DEST_APP}..."
osascript -e "tell application \"${APP_NAME}\" to quit" 2>/dev/null || true
pkill -x "$APP_NAME" 2>/dev/null || true
sleep 0.5

rm -rf "$DEST_APP"
ditto "$BUILT_APP" "$DEST_APP"

echo "==> Verifying installed signature & designated requirement:"
codesign -d -r - "$DEST_APP" 2>&1

echo "==> Launching ${DEST_APP}..."
open -a "$DEST_APP"
sleep 0.8
pgrep -fl "${DEST_APP}/Contents/MacOS/${APP_NAME}"
