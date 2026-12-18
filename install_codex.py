"""Install the local Meu Mac MCP gateway in Codex without rewriting other settings."""

import argparse
import json
import os
import tempfile
import tomllib
from pathlib import Path


def install(config: Path, python: str, gateway: str) -> Path | None:
    if config.is_symlink():
        raise ValueError("A configuração é um link simbólico. Edite o destino diretamente.")
    original = config.read_bytes() if config.exists() else b""
    parsed = tomllib.loads(original.decode())
    entry = {"command": python, "args": [gateway]}
    servers = parsed.get("mcp_servers", {})
    if not isinstance(servers, dict):
        raise ValueError("A seção mcp_servers é inválida.")
    if "meu_mac" in servers:
        if servers["meu_mac"] == entry:
            return None
        raise ValueError("Já existe um servidor meu_mac diferente. A configuração foi preservada.")
    addition = ("\n[mcp_servers.meu_mac]\ncommand = " + json.dumps(python, ensure_ascii=False)
                + "\nargs = [" + json.dumps(gateway, ensure_ascii=False) + "]\n").encode()
    output = original + addition
    if tomllib.loads(output.decode())["mcp_servers"]["meu_mac"] != entry:
        raise ValueError("Não foi possível validar a configuração resultante.")
    config.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    backup = None
    if config.exists():
        fd, name = tempfile.mkstemp(prefix=config.name + ".backup-", dir=config.parent)
        backup = Path(name)
        with os.fdopen(fd, "wb") as file:
            file.write(original)
    fd, name = tempfile.mkstemp(prefix=".codex-", dir=config.parent)
    try:
        with os.fdopen(fd, "wb") as file:
            file.write(output)
            file.flush()
            os.fsync(file.fileno())
        if config.is_symlink() or (config.read_bytes() if config.exists() else b"") != original:
            raise ValueError("A configuração mudou durante a instalação. Tente novamente.")
        os.replace(name, config)
    finally:
        if os.path.exists(name):
            os.unlink(name)
    return backup


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", type=Path, default=Path(os.environ.get("CODEX_HOME", Path.home() / ".codex")) / "config.toml")
    parser.add_argument("--python", required=True)
    parser.add_argument("--gateway", required=True)
    args = parser.parse_args()
    try:
        backup = install(args.config, args.python, args.gateway)
        print("Codex configurado." + (f" Backup: {backup}" if backup else ""))
    except (OSError, ValueError, KeyError) as error:
        parser.exit(1, f"Configuração preservada ou não concluída: {error}\n")
