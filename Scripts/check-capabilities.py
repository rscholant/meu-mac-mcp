#!/usr/bin/env python3
"""Check available read-only capabilities without printing personal data."""

import asyncio
import sys
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT = Path(__file__).resolve().parents[1]
READS = {
    "Calendário": "apps__calendar_list_calendars",
    "Lembretes": "apps__reminders_list_lists",
    "Mail": "apps__mail_list_accounts",
    "Notas": "apps__notes_list_accounts",
}


async def check(session):
    available = {tool.name: tool for tool in (await session.list_tools()).tools}
    results = {}
    for label, name in READS.items():
        tool = available.get(name)
        if not tool:
            results[label] = "sem autorização ou integração desativada"
        elif not tool.annotations or not tool.annotations.readOnlyHint:
            results[label] = "ignorado, leitura não confirmada"
        else:
            try:
                response = await session.call_tool(name, {})
                results[label] = "erro na leitura" if response.isError else "OK"
            except Exception:
                results[label] = "erro na conexão"
    return results


async def main():
    params = StdioServerParameters(command=sys.executable, args=[str(ROOT / "gateway.py")])
    async with stdio_client(params) as (read, write):
        async with ClientSession(read, write) as session:
            await session.initialize()
            results = await check(session)
    for label, result in results.items():
        print(f"{label} — {result}")
    return 0 if all(result == "OK" for result in results.values()) else 2


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main()))
