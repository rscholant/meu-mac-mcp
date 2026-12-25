#!/usr/bin/env python3
"""One stdio MCP entry point for the personal Apple and computer-use servers."""

from __future__ import annotations

import asyncio
import os
import sys
import sysconfig
from contextlib import AsyncExitStack
from pathlib import Path
from typing import Any

import httpx
from mcp import ClientSession, StdioServerParameters, types
from mcp.client.stdio import stdio_client
from mcp.client.streamable_http import streamable_http_client
from mcp.server.lowlevel import NotificationOptions, Server
from mcp.server.stdio import stdio_server

from footbridge_oauth import FootbridgeAuth, access_token, endpoint


ROOT = Path(__file__).resolve().parent
MAC_CUA = ROOT / "modules" / "mac-cua"
MAC_CUA_MAIN = MAC_CUA / "main.py"
HELPERS = ROOT.parent / "Helpers"
BUNDLED = (ROOT / "gateway.py").is_file() and (HELPERS / "footbridge-engine").is_file()
COMPUTER_APP = (HELPERS if BUNDLED else Path.home() / "Applications/Meu Mac MCP.app/Contents/Helpers") / "Meu Mac MCP Computer.app/Contents/MacOS/MeuMacComputer"
MAC_CUA_PYTHON = COMPUTER_APP if BUNDLED else MAC_CUA / ".venv" / "bin" / "python"
FOOTBRIDGE_ENGINE = HELPERS / "footbridge-engine" if BUNDLED else ROOT / "Native/.build/Meu Mac MCP.app/Contents/Helpers/footbridge-engine"


def configured_upstreams() -> tuple[list[tuple[str, StdioServerParameters | str]], list[tuple[str, str]]]:
    """Return ready backends and startup problems, checked independently."""
    upstreams: list[tuple[str, StdioServerParameters | str]] = []
    failures: list[tuple[str, str]] = []
    api_key = os.environ.get("FOOTBRIDGE_API_KEY", "").strip()

    apps_problems: list[str] = []
    if api_key:
        if not FOOTBRIDGE_ENGINE.is_file() or not os.access(FOOTBRIDGE_ENGINE, os.X_OK):
            apps_problems.append(f"engine ausente ou sem permissão: {FOOTBRIDGE_ENGINE}")
    else:
        try:
            url = endpoint()
            access_token(url)
        except (OSError, ValueError, KeyError, RuntimeError, httpx.HTTPError) as exc:
            apps_problems.append(f"OAuth local indisponível ({type(exc).__name__}). Execute footbridge_oauth.py com o Meu Mac MCP aberto.")
    if apps_problems:
        failures.append(("apps", "; ".join(apps_problems)))
    elif api_key:
        upstreams.append((
            "apps",
            StdioServerParameters(
                command=str(FOOTBRIDGE_ENGINE),
                args=["stdio"],
                env={"FOOTBRIDGE_API_KEY": api_key},
                cwd=str(ROOT),
            ),
        ))
    else:
        upstreams.append(("apps", url))

    computer_problems: list[str] = []
    if not COMPUTER_APP.is_file() or not os.access(COMPUTER_APP, os.X_OK):
        computer_problems.append("auxiliar do Computer Use ausente. Reinstale Meu Mac MCP.app.")
    if not MAC_CUA_PYTHON.is_file():
        computer_problems.append(f"Python do mac-cua ausente: {MAC_CUA_PYTHON}")
    elif not os.access(MAC_CUA_PYTHON, os.X_OK):
        computer_problems.append(f"Python do mac-cua sem permissão de execução: {MAC_CUA_PYTHON}")
    if not MAC_CUA_MAIN.is_file():
        computer_problems.append(f"servidor mac-cua ausente: {MAC_CUA_MAIN}")
    if computer_problems:
        failures.append(("computer", "; ".join(computer_problems)))
    else:
        upstreams.append((
            "computer",
            StdioServerParameters(
                command=str(COMPUTER_APP),
                args=[str(MAC_CUA_MAIN)],
                env={
                    "PYTHONHOME": str(MAC_CUA_PYTHON.resolve().parent.parent),
                    "PYTHONPATH": os.pathsep.join((str(MAC_CUA), sysconfig.get_path("purelib"))),
                },
                cwd=str(MAC_CUA),
            ),
        ))

    return upstreams, failures


def safe_error(exc: Exception, secret: str) -> str:
    detail = " ".join(str(exc).split()) or type(exc).__name__
    if secret:
        detail = detail.replace(secret, "[redacted]")
    return detail[:400]


async def connect_backend(
    parent_stack: AsyncExitStack,
    parameters: StdioServerParameters | str,
) -> tuple[ClientSession, list[types.Tool]]:
    """Open one backend atomically; failed startup closes its partial resources."""
    backend_stack = AsyncExitStack()
    await backend_stack.__aenter__()
    try:
        if isinstance(parameters, str):
            client = await backend_stack.enter_async_context(httpx.AsyncClient(
                auth=FootbridgeAuth(parameters), timeout=httpx.Timeout(30, read=300), trust_env=False,
            ))
            read_stream, write_stream, _ = await backend_stack.enter_async_context(
                streamable_http_client(parameters, http_client=client)
            )
        else:
            read_stream, write_stream = await backend_stack.enter_async_context(stdio_client(parameters))
        session = await backend_stack.enter_async_context(ClientSession(read_stream, write_stream))
        await session.initialize()
        result = await session.list_tools()
    except BaseException:
        await backend_stack.aclose()
        raise

    parent_stack.push_async_callback(backend_stack.aclose)
    return session, result.tools


async def serve() -> None:
    server = Server("meu-mac-mcp", version="0.1.0")
    sessions: dict[str, ClientSession] = {}
    tools_by_name: dict[str, tuple[str, str]] = {}
    exposed_tools: list[types.Tool] = []
    upstreams, failures = configured_upstreams()

    async with AsyncExitStack() as stack:
        for prefix, parameters in upstreams:
            try:
                session, tools = await connect_backend(stack, parameters)
            except Exception as exc:
                detail = safe_error(exc, os.environ.get("FOOTBRIDGE_API_KEY", "").strip())
                failures.append((prefix, detail))
                print(f"meu-mac-mcp: backend {prefix} indisponível: {detail}", file=sys.stderr, flush=True)
                continue

            sessions[prefix] = session
            for tool in tools:
                public_name = f"{prefix}__{tool.name}"
                tools_by_name[public_name] = (prefix, tool.name)
                definition: dict[str, Any] = tool.model_dump(by_alias=True, exclude_none=True)
                definition["name"] = public_name
                # Tool metadata can contain host-specific UI resource references.
                # This gateway forwards portable schemas and tool results only.
                definition.pop("_meta", None)
                exposed_tools.append(types.Tool.model_validate(definition))

        if not sessions:
            details = "; ".join(f"{prefix}: {reason}" for prefix, reason in failures)
            raise RuntimeError(f"Nenhum backend MCP iniciou. {details or 'Revise a configuração local.'}")

        for prefix, reason in failures:
            print(f"meu-mac-mcp: backend {prefix} indisponível: {reason}", file=sys.stderr, flush=True)

        @server.list_tools()
        async def list_tools(_request: types.ListToolsRequest) -> types.ListToolsResult:
            return types.ListToolsResult(tools=exposed_tools)

        @server.call_tool()
        async def call_tool(name: str, arguments: dict[str, Any] | None) -> types.CallToolResult:
            target = tools_by_name.get(name)
            if target is None:
                return types.CallToolResult(
                    content=[types.TextContent(type="text", text=f"Ferramenta desconhecida: {name}")],
                    isError=True,
                )
            prefix, upstream_name = target
            try:
                return await sessions[prefix].call_tool(upstream_name, arguments=arguments or {})
            except Exception as exc:
                return types.CallToolResult(
                    content=[types.TextContent(type="text", text=f"Falha no backend {prefix}: {safe_error(exc, os.environ.get('FOOTBRIDGE_API_KEY', '').strip())}")],
                    isError=True,
                )

        async with stdio_server() as (read_stream, write_stream):
            await server.run(
                read_stream,
                write_stream,
                server.create_initialization_options(
                    notification_options=NotificationOptions(tools_changed=False),
                ),
            )


if __name__ == "__main__":
    try:
        asyncio.run(serve())
    except Exception as exc:
        print(f"meu-mac-mcp: {exc}", file=sys.stderr)
        raise SystemExit(1) from exc
