#!/usr/bin/env python3
"""One stdio MCP entry point for the personal Apple and computer-use servers."""

from __future__ import annotations

import asyncio
import os
import sys
from contextlib import AsyncExitStack
from pathlib import Path
from typing import Any

from mcp import ClientSession, StdioServerParameters, types
from mcp.client.stdio import stdio_client
from mcp.server.lowlevel import NotificationOptions, Server
from mcp.server.stdio import stdio_server


ROOT = Path(__file__).resolve().parent
MAC_CUA = ROOT / "modules" / "mac-cua"
MAC_CUA_PYTHON = MAC_CUA / ".venv" / "bin" / "python"
MAC_CUA_MAIN = MAC_CUA / "main.py"
FOOTBRIDGE_ENGINE = ROOT / "Native" / ".build" / "Footbridge.app" / "Contents" / "Helpers" / "footbridge-engine"


def configured_upstreams() -> tuple[list[tuple[str, StdioServerParameters]], list[tuple[str, str]]]:
    """Return ready backends and startup problems, checked independently."""
    upstreams: list[tuple[str, StdioServerParameters]] = []
    failures: list[tuple[str, str]] = []
    api_key = os.environ.get("FOOTBRIDGE_API_KEY", "").strip()

    apps_problems: list[str] = []
    if not api_key:
        apps_problems.append("FOOTBRIDGE_API_KEY não definida")
    if not FOOTBRIDGE_ENGINE.is_file():
        apps_problems.append(f"engine ausente: {FOOTBRIDGE_ENGINE}")
    elif not os.access(FOOTBRIDGE_ENGINE, os.X_OK):
        apps_problems.append(f"engine sem permissão de execução: {FOOTBRIDGE_ENGINE}")
    if apps_problems:
        failures.append(("apps", "; ".join(apps_problems)))
    else:
        upstreams.append((
            "apps",
            StdioServerParameters(
                command=str(FOOTBRIDGE_ENGINE),
                args=["stdio"],
                env={"FOOTBRIDGE_API_KEY": api_key},
                cwd=str(ROOT),
            ),
        ))

    computer_problems: list[str] = []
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
                command=str(MAC_CUA_PYTHON),
                args=[str(MAC_CUA_MAIN)],
                env={},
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
    parameters: StdioServerParameters,
) -> tuple[ClientSession, list[types.Tool]]:
    """Open one backend atomically; failed startup closes its partial resources."""
    backend_stack = AsyncExitStack()
    await backend_stack.__aenter__()
    try:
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
