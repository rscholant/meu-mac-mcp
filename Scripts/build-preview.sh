#!/bin/bash
# Build a self-contained, ad-hoc signed macOS preview for the current architecture.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
work="$root/.build/preview"
app="$work/Meu Mac MCP.app"
contents="$app/Contents"
helper="$contents/Helpers/Meu Mac MCP Computer.app"
runtime="$helper/Contents"
python="$root/modules/mac-cua/.venv/bin/python"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Native/AppInfo.plist)
arch=$(uname -m)
build=${RELEASE_BUILD:-1}
[[ "$build" =~ ^[0-9]+$ ]] || { echo "Invalid build number" >&2; exit 1; }

swift build --package-path Native -c release --product FootbridgeApp
swift build --package-path Native -c release --product footbridge-native-bridge
bin=$(swift build --package-path Native -c release --show-bin-path)
rm -rf "$work"
mkdir -p "$contents/MacOS" "$contents/Helpers" "$contents/Resources/modules/mac-cua" "$runtime/MacOS"
cp "$bin/FootbridgeApp" "$contents/MacOS/"
cp "$bin/footbridge-native-bridge" "$contents/Helpers/"
go build -trimpath -tags ts_omit_logtail,ts_omit_netlog -ldflags "-s -w -X main.version=$version" \
    -o "$contents/Helpers/footbridge-engine" ./engine/cmd/footbridge-engine
cp Native/AppInfo.plist "$contents/Info.plist"
plutil -replace CFBundleVersion -string "$build" "$contents/Info.plist"
cp Native/ComputerInfo.plist "$runtime/Info.plist"
cp Native/Resources/AppIcon.icns LICENSE NOTICE "$contents/Resources/"
cp gateway.py footbridge_oauth.py mac_keychain.py install_codex.py "$contents/Resources/"
cp modules/mac-cua/main.py "$contents/Resources/modules/mac-cua/"
ditto modules/mac-cua/app "$contents/Resources/modules/mac-cua/app"
cp modules/mac-cua/LICENSE "$contents/Resources/mac-cua-LICENSE"

# uv's managed Python is relocatable. Keep its standard library beside the helper.
python_home=$("$python" -c 'import sys; print(sys.base_prefix)')
packages=$("$python" -c 'import sysconfig; print(sysconfig.get_path("purelib"))')
ditto "$python_home/lib" "$runtime/lib"
ditto "$packages" "$runtime/lib/python3.13/site-packages"
cp -L "$python" "$runtime/MacOS/MeuMacComputer"
chmod 755 "$runtime/MacOS/MeuMacComputer"
while IFS= read -r -d '' library; do
    codesign --force --sign - "$library"
done < <(find "$runtime/lib" -type f \( -name '*.so' -o -name '*.dylib' \) -print0)
codesign --force --sign - "$helper"
codesign --force --sign - --entitlements Native/Footbridge.entitlements "$contents/Helpers/footbridge-native-bridge"
codesign --force --sign - "$contents/Helpers/footbridge-engine"
sh Scripts/embed-sparkle.sh "$bin" "$app" - --timestamp=none
codesign --force --sign - --entitlements Native/Footbridge.entitlements "$app"
codesign --verify --strict --deep "$app"

mkdir -p dist
ln -s /Applications "$work/Applications"
dmg="Meu-Mac-MCP-$version-build.$build-$arch-ADHOC.dmg"
hdiutil create -volname "Meu Mac MCP" -srcfolder "$work" -format UDZO -ov "dist/$dmg" >/dev/null
(cd dist && shasum -a 256 "$dmg" > "$dmg.sha256")
