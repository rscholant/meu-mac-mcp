#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python="$root/modules/mac-cua/.venv/bin/python"
executable=$("$python" -c 'import os, sys; print(os.path.realpath(sys.executable))')
app="$root/Native/.build/Meu Mac MCP Computer.app"
mkdir -p "$app/Contents/MacOS"
cp "$executable" "$app/Contents/MacOS/MeuMacComputer"
chmod 755 "$app/Contents/MacOS/MeuMacComputer"
cp "$root/Native/ComputerInfo.plist" "$app/Contents/Info.plist"
codesign --force --sign - "$app"
if [ "${1:-}" = "--install" ]; then
    mkdir -p "$HOME/Applications"
    ditto "$app" "$HOME/Applications/Meu Mac MCP Computer.app"
    echo "Instalado em $HOME/Applications/Meu Mac MCP Computer.app"
fi
