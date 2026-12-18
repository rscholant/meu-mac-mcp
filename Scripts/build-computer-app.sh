#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python="$root/modules/mac-cua/.venv/bin/python"
executable=$("$python" -c 'import os, sys; print(os.path.realpath(sys.executable))')
app="$root/Native/.build/Meu Mac MCP Computer.app"
identity=${FOOTBRIDGE_SIGN_IDENTITY:-}
if [ -z "$identity" ]; then
    identity=$(security find-identity -v -p codesigning 2>/dev/null \
        | awk -F'"' '/Apple Development:/ { print $2; exit }')
fi
if [ -z "$identity" ]; then
    echo "warning: ad-hoc signing can invalidate macOS permissions on rebuild" >&2
    identity="-"
fi
mkdir -p "$app/Contents/MacOS"
cp "$executable" "$app/Contents/MacOS/MeuMacComputer"
chmod 755 "$app/Contents/MacOS/MeuMacComputer"
cp "$root/Native/ComputerInfo.plist" "$app/Contents/Info.plist"
codesign --force --timestamp=none --sign "$identity" "$app"
codesign --verify --strict "$app"
if [ "${1:-}" = "--install" ]; then
    mkdir -p "$HOME/Applications"
    ditto "$app" "$HOME/Applications/Meu Mac MCP Computer.app"
    echo "Instalado em $HOME/Applications/Meu Mac MCP Computer.app"
fi
