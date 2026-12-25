"""Local OAuth login and token renewal for the Meu Mac MCP MCP endpoint."""

import base64
import contextlib
import fcntl
import hashlib
import hmac
import json
import os
import secrets
import stat
import sys
import time
import webbrowser
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlencode, urlsplit

import httpx
import mac_keychain


RUNTIME = Path.home() / "Library/Application Support/Meu Mac MCP/runtime.json"
STORE = Path.home() / "Library/Application Support/Meu Mac MCP"
REDIRECT = "http://127.0.0.1:39282/callback"


def local_origin(url: str) -> str:
    parsed = urlsplit(url)
    if (parsed.scheme != "http" or parsed.hostname not in ("127.0.0.1", "::1")
            or parsed.username or parsed.password or parsed.query or parsed.fragment or not parsed.port):
        raise ValueError("O endpoint do Meu Mac MCP precisa ser HTTP em loopback.")
    return f"{parsed.scheme}://{parsed.netloc}"


def endpoint() -> str:
    url = json.loads(RUNTIME.read_text())["local_url"]
    local_origin(url)
    if urlsplit(url).path != "/mcp":
        raise ValueError("Endpoint MCP inválido no runtime do Meu Mac MCP.")
    return url


def private_directory() -> None:
    STORE.mkdir(mode=0o700, parents=True, exist_ok=True)
    info = STORE.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise PermissionError(f"A pasta {STORE} precisa pertencer ao usuário e ter modo 0700.")


@contextlib.contextmanager
def locked_store():
    private_directory()
    fd = os.open(STORE / "oauth.lock", os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "r+") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        yield


def read_legacy_store() -> dict:
    fd = os.open(STORE / "oauth.json", os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(fd) as file:
        info = os.fstat(file.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
            raise PermissionError("O arquivo OAuth precisa ser privado e pertencer ao usuário.")
        return json.load(file)


def read_store() -> dict:
    try:
        return json.loads(mac_keychain.read())
    except KeyError:
        data = read_legacy_store()
        save_store(data)
        if json.loads(mac_keychain.read()) != data:
            raise RuntimeError("Não foi possível confirmar a migração para o Keychain.")
        (STORE / "oauth.json").unlink()
        return data


def save_store(data: dict) -> None:
    mac_keychain.write(json.dumps(data).encode())


def metadata(client: httpx.Client, url: str) -> dict:
    origin = local_origin(url)
    response = client.get(origin + "/.well-known/oauth-authorization-server")
    response.raise_for_status()
    data = response.json()
    for key in ("authorization_endpoint", "token_endpoint", "registration_endpoint"):
        target = urlsplit(data[key])
        if (f"{target.scheme}://{target.netloc}" != origin or target.username or target.password
                or target.query or target.fragment):
            raise ValueError("O servidor OAuth anunciou um endpoint fora do Meu Mac MCP local.")
    return data


def token_data(response: httpx.Response) -> dict:
    response.raise_for_status()
    data = response.json()
    if (data.get("token_type", "").lower() != "bearer" or not data.get("access_token")
            or not data.get("refresh_token") or not isinstance(data.get("expires_in"), int)):
        raise ValueError("O Meu Mac MCP não retornou tokens renováveis válidos.")
    data["expires_at"] = time.time() + data["expires_in"]
    return data


def access_token(url: str) -> str:
    local_origin(url)
    # Refresh tokens rotate. Serialize refresh and storage across gateway processes.
    with locked_store():
        try:
            data = read_store()
        except FileNotFoundError as exc:
            raise RuntimeError("Faça login com footbridge_oauth.py antes de conectar o gateway.") from exc
        if data["endpoint"] != url:
            raise RuntimeError("O endpoint do Meu Mac MCP mudou. Faça login novamente.")
        tokens = data["tokens"]
        if tokens["expires_at"] <= time.time() + 60:
            with httpx.Client(timeout=15, trust_env=False, follow_redirects=False) as client:
                config = metadata(client, url)
                tokens = token_data(client.post(config["token_endpoint"], data={
                    "grant_type": "refresh_token", "refresh_token": tokens["refresh_token"],
                    "client_id": data["client_id"], "resource": url,
                }))
            data["tokens"] = tokens
            save_store(data)
        return tokens["access_token"]


class FootbridgeAuth(httpx.Auth):
    def __init__(self, url: str):
        self.url = url

    async def async_auth_flow(self, request):
        import asyncio

        if local_origin(str(request.url)) != local_origin(self.url):
            raise ValueError("Recusado envio de token fora do Meu Mac MCP local.")
        request.headers["Authorization"] = "Bearer " + await asyncio.to_thread(access_token, self.url)
        yield request


def login() -> None:
    url = endpoint()
    state = secrets.token_urlsafe(32)
    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    result: dict[str, str] = {}

    class Callback(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            parsed = urlsplit(self.path)
            query = parse_qs(parsed.query)
            returned = query.get("state", [""])[0]
            if parsed.path != "/callback" or not hmac.compare_digest(returned, state):
                self.send_error(400)
                return
            result.update({key: values[0] for key, values in query.items()})
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"Login recebido. Pode fechar esta janela.")

    with HTTPServer(("127.0.0.1", 39282), Callback) as server:
        with httpx.Client(timeout=15, trust_env=False, follow_redirects=False) as client:
            config = metadata(client, url)
            registration = client.post(config["registration_endpoint"], json={
                "client_name": "Meu Mac MCP", "redirect_uris": [REDIRECT],
                "token_endpoint_auth_method": "none", "grant_types": ["authorization_code", "refresh_token"],
                "response_types": ["code"],
            })
            registration.raise_for_status()
            client_id = registration.json()["client_id"]
            authorize = config["authorization_endpoint"] + "?" + urlencode({
                "response_type": "code", "client_id": client_id, "redirect_uri": REDIRECT,
                "state": state, "code_challenge": challenge, "code_challenge_method": "S256",
                "scope": "mcp offline_access", "resource": url,
            })
            if not webbrowser.open(authorize):
                raise RuntimeError("Não foi possível abrir o navegador.")
            deadline = time.monotonic() + 300
            server.timeout = 1
            while not result and time.monotonic() < deadline:
                server.handle_request()
            if not result.get("code"):
                raise RuntimeError("Login negado ou expirado.")
            tokens = token_data(client.post(config["token_endpoint"], data={
                "grant_type": "authorization_code", "code": result["code"], "client_id": client_id,
                "redirect_uri": REDIRECT, "code_verifier": verifier, "resource": url,
            }))
    with locked_store():
        save_store({"endpoint": url, "client_id": client_id, "tokens": tokens})
    print("Login concluído. Tokens salvos localmente.")


if __name__ == "__main__":
    try:
        login()
    except (OSError, ValueError, KeyError, RuntimeError, httpx.HTTPError) as exc:
        print(f"Login não concluído ({type(exc).__name__}). Confira se o Meu Mac MCP está aberto.", file=sys.stderr)
        raise SystemExit(1) from None
