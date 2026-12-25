# Installing Meu Mac MCP for an AI agent

Meu Mac MCP is a macOS menu-bar app that runs an MCP server. The user must install the app, grant macOS permissions, and create a client key.

Requirements: Apple silicon or Intel Mac running macOS 14 or later.

1. **User:** download the latest disk image from [GitHub Releases](https://github.com/rscholant/meu-mac-mcp/releases/latest). Choose arm64 for Apple silicon or x86_64 for Intel. Open the disk image, drag **Meu Mac MCP** to **Applications**, and open it.
2. **User:** open **Settings > Permissions** and grant the macOS permissions for the integrations they plan to use.
3. **User:** in **Settings > Clients**, choose **New Client...**, name the client after this agent, enable only the needed integrations, and copy the key. The key is shown once.
4. Add the exact MCP configuration shown by Meu Mac MCP to the agent. Do not repeat the key in chat or save it in the repository.

The app must stay open while local MCP requests run. For remote clients, configure **Settings > Server** first and use its HTTPS endpoint with OAuth.

## Notes for agents

The stdio configuration uses the app's bundled local relay. HTTP clients can connect to http://127.0.0.1:39281/mcp with the generated client key as a bearer token. Use the names and endpoint shown by the app if the port has changed.
