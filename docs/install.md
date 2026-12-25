# Installing Meu Mac MCP

## Requirements

- An Apple silicon (M1 or later) or Intel Mac.
- macOS 14 Sonoma or later.
- About 100 MB for the app, plus space for downloads.

The release disk image includes the app and its runtime.

## Install

1. Download the latest disk image from [GitHub Releases](https://github.com/rscholant/meu-mac-mcp/releases/latest). Choose the `arm64` asset for Apple silicon or `x86_64` for Intel.
2. Optionally verify its `.sha256` file with `shasum -a 256 -c <downloaded-file>.sha256`.
3. Open the disk image and drag **Meu Mac MCP** to **Applications**.
4. Eject the disk image and open the app. It runs in the menu bar.

Automatic release builds are ad-hoc signed and are not notarized by Apple. Download only from this repository and check the published checksum. macOS may show a Gatekeeper warning.

## First run

Open **Settings…** from the menu bar and grant the permissions for the integrations you plan to use. Full Disk Access must be enabled in System Settings. For Computer Use, follow the Acessibility and Screen Recording prompts. See [Permissions and privacy](permissions-and-privacy.md).

In **Clients**, create a client for each app that will connect. Choose its integrations and copy its key and configuration. Each key is shown once. See [Connecting clients](clients.md).

The MCP server listens only on `127.0.0.1:39281` until you enable private-network or public remote access.

## Update

Download the newer disk image from [GitHub Releases](https://github.com/rscholant/meu-mac-mcp/releases), quit Meu Mac MCP, replace the app in **Applications**, then open it again. Keep the app installed under the same name so existing client configurations continue to find its engine.

## Uninstall

1. If public remote access is enabled, open **Settings › Server** and choose **Forget This Mac…** first.
2. Quit Meu Mac MCP and move `/Applications/Meu Mac MCP.app` to the Trash.
3. To remove saved settings and data too, delete `~/Library/Application Support/Footbridge`. This existing storage path is retained so upgrades keep the user's clients, keys, permissions, and remote-access settings.
4. The app's existing Keychain service is `Footbridge`; its encryption item has account `engine-seal-key`. To delete it, run `security delete-generic-password -s Footbridge -a engine-seal-key`.
5. The macOS bundle identifier remains `dev.footbridge.Footbridge` to preserve granted system permissions. Remove its preferences with `defaults delete dev.footbridge.Footbridge` if needed.

Removing the app does not change data in Apple apps or content already delivered to clients and webhook receivers.
