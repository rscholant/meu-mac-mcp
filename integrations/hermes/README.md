# Meu Mac MCP for Hermes

Gives Hermes access to the Apple apps on your Mac through [Meu Mac MCP](https://github.com/rscholant/meu-mac-mcp), a menu-bar app that speaks MCP: SMS and iMessage in Messages, iCloud Drive, Reminders, Notes, Mail, Calendar, Contacts, Shortcuts, Maps, Location, and Weather (75 tools in 11 integrations).

This is a portable Agent Plugins v1 package: `mcp.json` registers the Meu Mac MCP stdio server and `skills/meu-mac-mcp/` tells Hermes how to use it safely.

## Install

1. Install Meu Mac MCP on an Apple silicon or Intel Mac running macOS 14 or later. Download it from the [latest release](https://github.com/rscholant/meu-mac-mcp/releases/latest), drag it to Applications, and open it. Meu Mac MCP must be running.
2. In Meu Mac MCP, open **Settings > Permissions** and allow the macOS permissions for the apps you plan to use.
3. In **Settings > Clients**, choose **New Client...**, name it `Hermes`, and switch on only the apps Hermes may use. Copy the key. It is shown once.
4. Add the key to `~/.hermes/.env`:

   ```sh
   FOOTBRIDGE_API_KEY=<the key from step 3>
   ```

5. Install and enable the plugin:

   ```sh
   hermes plugins install meu-mac-mcp
   hermes plugins enable meu-mac-mcp
   ```

Then ask Hermes "What's on my calendar today?" or "Remind me to renew my passport on Monday at 9."

## Disclosure

- The plugin runs `bin/meu-mac-mcp`, a short shell script (read it before you install) that starts `footbridge-engine stdio` from `/Applications/Meu Mac MCP.app` or `~/Applications/Meu Mac MCP.app`. That relay forwards MCP messages to the Meu Mac MCP app on this Mac over loopback and has no access of its own. If Meu Mac MCP is not installed or not running, tool calls fail with an error that says to install or open the app.
- The plugin ships no binary and downloads nothing. The relay comes from the Meu Mac MCP app you installed.
- The only credential is `FOOTBRIDGE_API_KEY`, read through Hermes's secret scope and sent to the relay as an environment variable. Hermes never sees your Apple data except in tool results you ask for.
- Meu Mac MCP decides what Hermes can reach. A new client can use no app until you switch apps on for it, and you can revoke or rotate its key at any time.
- Tools can change data: send messages, write mail drafts, create or delete reminders, notes, calendar events, and iCloud Drive files. Mail is saved as a draft unless Hermes is told to send. Meu Mac MCP never retries a write that timed out.
- Maps and Weather requests go to Apple to be answered. Everything else stays on your Mac unless you configure a webhook or remote access in Meu Mac MCP.
- No telemetry.

See the [Meu Mac MCP documentation](https://github.com/rscholant/meu-mac-mcp/tree/main/docs) for permissions, privacy, and the full tool list.
