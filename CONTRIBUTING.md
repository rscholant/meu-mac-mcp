# Contributing to Meu Mac MCP

Thanks for helping. This guide covers building, testing, and the rules every change must follow.

## Layout

| Path | Contents |
|---|---|
| `Native/` | Swift package: the menu-bar app (`FootbridgeApp`) and the native bridge (`FootbridgeNative`, `footbridge-native-bridge`) that talks to EventKit, Contacts, MapKit, the apps' scripting interfaces, and the read-only Messages and Mail readers. Location is the exception: the app reads it, because macOS doesn't extend the app's Location Services access to the bridge |
| `engine/` | Go engine: MCP server and transports, client identity and grants, OAuth, tool definitions, interactive views, webhooks, private-network and remote access |
| `engine/internal/apps/views/` | MCP Apps views, embedded into the engine |
| `Scripts/` | Development build, release build, MCP Bundle packaging, and license inventory |
| `integrations/` | Listing packages for MCP directories and agent platforms: the MCP Bundle manifest, a Hermes plugin, and an OpenClaw skill. They start the same stdio relay and add no behavior |
| `docs/` | User and developer documentation |

## Requirements

- An Apple silicon or Intel Mac running macOS 14 or later.
- Xcode 15 or later. Development and CI currently use Xcode 26.
- Go 1.27.4 or later. Use the `toolchain` version in `go.mod` for release builds and license-inventory checks; the generated inventory records the compiler version.
- Python 3, for the license inventory.

## Build and test

The engine builds with two tags that leave out Tailscale's log upload and network logging. Always use them:

```sh
gofmt -l engine/
go vet -tags ts_omit_logtail,ts_omit_netlog ./engine/...
go test -race -count=1 -timeout 600s -tags ts_omit_logtail,ts_omit_netlog ./engine/...

swift build --package-path Native
swift test --package-path Native
```

`gofmt -l` must print nothing. CI runs the same commands; see `.github/workflows/ci.yml`.

## Run a development build

```sh
Scripts/build-development-app.sh --install
open "$HOME/Applications/Meu Mac MCP.app"
```

macOS ties privacy permissions to the code signature. The script signs with `FOOTBRIDGE_SIGN_IDENTITY` if set, or with the first Apple Development identity in your keychain. Without one, the build is ad-hoc signed and loses its permissions on every rebuild.

## Release previews

```sh
Scripts/build-release.sh --unsigned
```

This builds a universal ad-hoc disk image for local smoke checks. Pushes to `main` run `.github/workflows/release.yml`, which builds separate Apple silicon and Intel previews and publishes them to GitHub Releases. Those automated builds are not notarized by Apple. Developer ID distribution requires Apple signing and notarization credentials that are not stored in this repository.

The application icon is drawn by `Scripts/make-app-icon.swift`. After changing it, run `swift Scripts/make-app-icon.swift` and commit the regenerated `Native/Resources/AppIcon.icns`. The menu-bar glyph shares the product mark; update it too.

## Dependencies

All dependencies must have licenses compatible with Apache-2.0. After adding, removing, or updating a Go module, regenerate the inventory and commit it:

```sh
python3 Scripts/license-inventory.py --markdown THIRD_PARTY_LICENSES.md
```

CI fails if `THIRD_PARTY_LICENSES.md` is out of date. Update `NOTICE` when a dependency requires attribution there.

## Rules for changes

- **Authorization is enforced in the engine.** Every path that reaches an integration (tool calls, low-context dispatch, resources, interactive actions, attachments, and webhooks) must check the client's grant and the global integration switch on every request. Hiding a tool isn't authorization. Add a test that a client without the grant is refused.
- **Prefer public Apple frameworks.** Use a public framework when one can do the operation. Otherwise use the app's scripting interface or a command Apple documents, and read an app's database only when neither can provide the data. Never use private frameworks, UI scripting, or Accessibility. [Choosing a mechanism](#choosing-a-mechanism-for-an-operation) gives the full order and the checks to make.
- **Never write to an Apple app's database.** The Messages and Mail readers open their databases read-only. Changes go through public frameworks or the app's scripting interface.
- **Report, don't guess.** Unknown database schemas and content formats return `unsupported_schema` or `unsupported_format`. Missing permissions return a permission error, never an empty result.
- **Never retry a write automatically** after a timeout or an unknown outcome.
- **Pass values to scripts as parameters**, never by building script text from client input. Don't add tools that run arbitrary scripts or shell commands.
- **Don't log content or secrets.** Logs and audit records hold metadata only: no message text, keys, tokens, or attachment contents.
- **Keep the integration-level grant model.** Messages, Mail, Calendar, Reminders, Notes, Contacts, and iCloud Drive use Off, Read Only, or Full Access per client, not individual action toggles. New grants default to Read Only. Classify read-only tools accurately and enforce write access in the engine; MCP annotations alone are not authorization. iCloud Drive folders and public sharing remain separate restrictions.
- **Request only needed permissions.** Don't add Accessibility, Screen Recording, or similar permissions.
- **Write your own code.** Contributions must be your own work or properly licensed, and must keep required license notices. Don't copy code, text, or assets from other products.
- **Use synthetic test data.** Fixtures and test evidence must never contain real personal data or credentials.

Update the documentation in `docs/` when behavior changes.

### Choosing a mechanism for an operation

When a change adds a feature or an operation, first look for a public macOS framework that can do it, and use that framework if one exists. Frameworks have typed APIs, work without launching the target app, and survive macOS updates better than scripts, command-line tools, or database reads.

Some operations have no framework. As of macOS 27, Apple publishes none for the data in Mail, Notes, or Messages, or for listing and running shortcuts. Choose the mechanism in this order, and stop at the first one that can do the operation:

1. **A public framework.** Examples in this code: EventKit for Calendar and Reminders, the Contacts framework, and FileManager with NSFileCoordinator for iCloud Drive.
2. **The interface Apple documents for automating the app.** This is the app's scripting dictionary, called through `Scripting.run`, or a command that Apple documents, such as `/usr/bin/shortcuts`.
3. **A read-only read of the app's database, through `ReadOnlyDatabase`.** Use this only when the first two cannot provide the data, as with Mail search and Messages history.

If a framework covers part of an operation, use it for that part and a lower tier only for the rest. Opening an event in Calendar is an example: EventKit finds the event, and scripting shows it.

The same preference applies to system tasks. Call the framework, such as NSWorkspace, ServiceManagement, or Security, instead of running a command-line tool, such as `open`, `launchctl`, or `security`.

Before you choose a lower tier, confirm that no framework covers the operation. Check the macOS SDK headers or Apple's documentation, and don't rely on memory. A framework with a plausible name may not exist, and an existing framework may do less than its name suggests. MailKit, for example, only builds extensions that run inside Mail and cannot search or read a mailbox.

- Use one mechanism for each operation. Don't write code that tries a framework at run time and falls back to a script. The two paths would return different identifiers, fields, and errors.
- This rule is for new work. Leave an existing operation on its current mechanism unless the change is meant to move it.
- If an operation is possible only through private frameworks, UI scripting, or Accessibility, don't implement it. Open an issue instead.
- In the pull request description, name the mechanism you chose for each new operation. If it isn't a framework, say what you checked to rule a framework out.

## License

By contributing, you agree that your contributions are licensed under the [Apache License 2.0](LICENSE).
