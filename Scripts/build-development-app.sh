#!/bin/sh
# Builds a local development copy of Meu Mac MCP.
#
# Signing: set FOOTBRIDGE_SIGN_IDENTITY to a code-signing identity (name or SHA-1). If unset, the first
# "Apple Development" identity in the keychain is used; otherwise the build is ad-hoc signed.
# A stable identity matters: macOS ties privacy permissions to the signature, so ad-hoc builds
# lose Contacts, Calendar, Automation, and Full Disk Access grants on every rebuild.
#
# Pass --install to install Meu Mac MCP in ~/Applications.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
NATIVE="$ROOT/Native"
APP="$NATIVE/.build/Meu Mac MCP.app"
ENTITLEMENTS="$NATIVE/Footbridge.entitlements"
INSTALL=0
[ "${1:-}" = "--install" ] && INSTALL=1

IDENTITY=${FOOTBRIDGE_SIGN_IDENTITY:-}
if [ -z "$IDENTITY" ]; then
    IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null \
        | awk -F'"' '/Apple Development:/ { print $2; exit }')
fi
[ -z "$IDENTITY" ] && IDENTITY="-"

ENGINE_TAGS="ts_omit_logtail,ts_omit_netlog"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$NATIVE/AppInfo.plist")

swift build --package-path "$NATIVE" --configuration debug --product FootbridgeApp
swift build --package-path "$NATIVE" --configuration debug --product footbridge-native-bridge

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources"
cp "$NATIVE/.build/debug/FootbridgeApp" "$APP/Contents/MacOS/FootbridgeApp"
cp "$NATIVE/.build/debug/footbridge-native-bridge" "$APP/Contents/Helpers/footbridge-native-bridge"
# These tags remove the remote-access library's log and network-flow uploaders.
# The engine refuses to start remote access if they are missing.
(cd "$ROOT" && go build -trimpath -tags "$ENGINE_TAGS" -ldflags "-X main.version=$VERSION-dev" \
    -o "$APP/Contents/Helpers/footbridge-engine" ./engine/cmd/footbridge-engine)
cp "$NATIVE/AppInfo.plist" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert MeuMacProjectRoot -string "$ROOT" "$APP/Contents/Info.plist"
PYTHON_PACKAGES=$("$ROOT/modules/mac-cua/.venv/bin/python" -c 'import sysconfig; print(sysconfig.get_path("purelib"))')
/usr/bin/plutil -insert MeuMacPythonPackages -string "$PYTHON_PACKAGES" "$APP/Contents/Info.plist"
cp "$ROOT/install_codex.py" "$APP/Contents/Resources/install_codex.py"
cp "$ROOT/LICENSE" "$ROOT/NOTICE" "$NATIVE/Resources/AppIcon.icns" "$APP/Contents/Resources/"
sh "$ROOT/Scripts/embed-sparkle.sh" "$NATIVE/.build/debug" "$APP" "$IDENTITY" --timestamp=none
FOOTBRIDGE_SIGN_IDENTITY="$IDENTITY" sh "$ROOT/Scripts/build-computer-app.sh" \
    "$APP/Contents/Helpers/Meu Mac MCP Computer.app"

# The native bridge is the only process that reads Apple-app data, so it alone carries the
# privacy entitlements. The engine handles networking and authorization and needs none.
if [ "$IDENTITY" = "-" ]; then
    echo "warning: no Apple Development identity found; using an ad-hoc signature" >&2
    codesign --force --sign - "$APP/Contents/Helpers/footbridge-native-bridge"
    codesign --force --sign - "$APP/Contents/Helpers/footbridge-engine"
    codesign --force --sign - "$APP"
else
    codesign --force --options runtime --timestamp=none --entitlements "$ENTITLEMENTS" \
        --identifier "dev.footbridge.Footbridge.footbridge-native-bridge" --sign "$IDENTITY" \
        "$APP/Contents/Helpers/footbridge-native-bridge"
    codesign --force --options runtime --timestamp=none \
        --identifier "dev.footbridge.Footbridge.footbridge-engine" --sign "$IDENTITY" \
        "$APP/Contents/Helpers/footbridge-engine"
    codesign --force --options runtime --timestamp=none --entitlements "$ENTITLEMENTS" \
        --sign "$IDENTITY" "$APP"
fi
codesign --verify --strict --deep "$APP"
printf 'Development app built at %s (signed with: %s)\n' "$APP" "$IDENTITY"

if [ "$INSTALL" = 1 ]; then
    DEST="$HOME/Applications/Meu Mac MCP.app"
    mkdir -p "$HOME/Applications"
    STAGING=$(mktemp -d "$HOME/Applications/.meu-mac-install.XXXXXX")
    trap 'rm -rf "$STAGING"' EXIT
    ditto "$APP" "$STAGING/Meu Mac MCP.app"
    "$ROOT/modules/mac-cua/.venv/bin/python" - <<'PY'
from AppKit import NSRunningApplication
from Foundation import NSDate, NSRunLoop
from pathlib import Path

paths = {Path.home() / "Applications/Footbridge.app", Path.home() / "Applications/Meu Mac MCP.app"}
for app in NSRunningApplication.runningApplicationsWithBundleIdentifier_("dev.footbridge.Footbridge"):
    if app.bundleURL() and Path(app.bundleURL().path()) in paths:
        app.terminate()
        for _ in range(50):
            if app.isTerminated():
                break
            NSRunLoop.currentRunLoop().runUntilDate_(NSDate.dateWithTimeIntervalSinceNow_(0.1))
        else:
            raise SystemExit("Feche o app anterior para concluir a instalação.")
PY
    BACKUP_DIR="$HOME/Library/Application Support/Meu Mac MCP/Backups"
    mkdir -p "$BACKUP_DIR"
    BACKUP=""
    if [ -e "$DEST" ]; then
        BACKUP="$BACKUP_DIR/Meu Mac MCP-$(date +%Y%m%d%H%M%S)-$$.app"
        mv "$DEST" "$BACKUP"
    fi
    if ! mv "$STAGING/Meu Mac MCP.app" "$DEST"; then
        [ -z "$BACKUP" ] || mv "$BACKUP" "$DEST"
        exit 1
    fi
    rmdir "$STAGING"
    trap - EXIT
    LEGACY="$HOME/Applications/Meu Mac MCP Computer.app"
    if [ -d "$LEGACY" ] && [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$LEGACY/Contents/Info.plist" 2>/dev/null || true)" = "dev.meumacmcp.computer" ]; then
        mv "$LEGACY" "$BACKUP_DIR/Meu Mac MCP Computer-$(date +%Y%m%d%H%M%S)-$$.app"
    fi
    printf 'Installed at %s\n' "$DEST"
fi
