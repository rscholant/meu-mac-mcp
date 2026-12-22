import AppKit
import FootbridgeNative
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case permissions
    case integrations
    case clients
    case server
    case webhooks
    case activity
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .permissions: "Permissions"
        case .integrations: "Integrations"
        case .clients: "Clients"
        case .server: "Server"
        case .webhooks: "Webhooks"
        case .activity: "Activity"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .permissions: "lock.shield"
        case .integrations: "square.grid.2x2"
        case .clients: "person.2"
        case .server: "network"
        case .webhooks: "paperplane"
        case .activity: "list.bullet.rectangle"
        case .about: "info.circle"
        }
    }

    var needsService: Bool { self != .permissions && self != .about }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var permissions: PermissionCenter

    var body: some View {
        NavigationSplitView {
            List(selection: $model.settingsSelection) {
                ForEach(SettingsSection.allCases) { section in
                    Label(section.title, systemImage: section.symbol)
                        .tag(section)
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
            .listStyle(.sidebar)
            .safeAreaInset(edge: .bottom) {
                ServiceFooter(model: model)
            }
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .alert("Meu Mac MCP", isPresented: errorBinding) {
            Button("OK", role: .cancel) {
                model.errorMessage = nil
            }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .sheet(item: $model.keyReveal) { reveal in
            KeyRevealView(reveal: reveal, model: model)
        }
        .background {
            Color.clear
                .sheet(item: $model.webhookSecretReveal) { reveal in
                    WebhookSecretRevealView(reveal: reveal, model: model)
                        .interactiveDismissDisabled()
                }
                .background {
                    Color.clear
                        .sheet(item: $model.consentRequest) { request in
                            OAuthConsentSheet(request: request, model: model)
                                .interactiveDismissDisabled()
                        }
                }
        }
    }

    @ViewBuilder
    private var detail: some View {
        let section = model.settingsSelection ?? .permissions
        if section.needsService, !model.isRunning {
            ServiceUnavailableView(model: model, section: section)
        } else {
            switch section {
            case .permissions:
                PermissionsSettings(permissions: permissions)
            case .integrations:
                IntegrationsSettings(model: model, permissions: permissions)
            case .clients:
                ClientsSettings(model: model)
            case .server:
                ServerSettings(model: model)
            case .webhooks:
                WebhooksSettings(model: model, permissions: permissions)
            case .activity:
                ActivitySettings(model: model)
            case .about:
                AboutSettings(updates: model.updates)
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }
}

private struct ServiceFooter: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            StateDot(color: model.engineState.tint)
            Text(model.engineState.label)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Service: \(model.engineState.label)")
    }
}

private struct ServiceUnavailableView: View {
    @ObservedObject var model: AppModel
    let section: SettingsSection

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: section.symbol)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(headline)
                .font(.title3.weight(.semibold))
            Text(explanation)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
                .fixedSize(horizontal: false, vertical: true)
            switch model.engineState {
            case .starting:
                ProgressView()
                    .controlSize(.small)
            case .stopped, .failed:
                Button("Start Service") {
                    model.startService()
                }
                .keyboardShortcut(.defaultAction)
            case .running:
                EmptyView()
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(section.title)
    }

    private var headline: String {
        switch model.engineState {
        case .starting: "Starting the service…"
        case .failed: "The service stopped unexpectedly"
        default: "The service is off"
        }
    }

    private var explanation: String {
        switch model.engineState {
        case .failed(let reason):
            "\(reason)\n\nFootbridge retries automatically. Details are in engine.log in the Footbridge application-support folder."
        case .starting:
            "Settings appear when the service is ready."
        default:
            "\(section.title) settings are managed by the Footbridge service. Clients cannot connect while it is off."
        }
    }
}

extension EngineState {
    var tint: Color {
        switch self {
        case .running: Palette.grassGreen
        case .starting: Palette.chromeYellow
        case .stopped: .secondary
        case .failed: Palette.oxideOrange
        }
    }
}

private struct PermissionsSettings: View {
    @ObservedObject var permissions: PermissionCenter
    @AppStorage(SettingsWindowController.showAtLaunchKey) private var showSetupAtLaunch = false

    var body: some View {
        Form {
            ComputerPermissionsSection()
            Section {
                ForEach(PermissionKind.allCases) { kind in
                    PermissionRow(kind: kind, permissions: permissions)
                }
            } header: {
                Text("macOS permissions")
            } footer: {
                Text("Clients still need an explicit grant for each integration. Automation is checked without opening apps. Last checked results may have changed. Full Disk Access is checked on request.")
            }

            Section("Shortcuts") {
                Text("Shortcuts run with the access you gave them in the Shortcuts app, not the permissions above. A shortcut can reach other apps, files, and network services on its own, so granting Shortcuts to a client is a broad trust decision.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Show this window when Meu Mac MCP starts", isOn: $showSetupAtLaunch)
            }
        }
        .formStyle(.grouped)
        .padding(24)
        .navigationTitle("Permissions")
    }
}

private struct ComputerPermissionsSection: View {
    @State private var helperStatus = "Not checked"
    private var helperBundle: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Meu Mac MCP Computer.app")
    }

    var body: some View {
        Section {
            Text(helperStatus)
            Text("System audio: not checked. Computer Use does not capture system audio.")
                .foregroundStyle(.secondary)
            HStack {
                Button("Check again") { check() }
                Button("Request screen access") { check(requestScreen: true) }
            }
            HStack {
                Button("Accessibility settings") { open("Privacy_Accessibility") }
                Button("Screen Recording settings") { open("Privacy_ScreenCapture") }
                Button("Show built-in helper") { NSWorkspace.shared.activateFileViewerSelecting([helperBundle]) }
            }
        } header: {
            Text("Computer Use")
        } footer: {
            Text("Computer Use is included in Meu Mac MCP. macOS may list its built-in helper separately in Privacy settings. Restart if macOS asks after granting access.")
        }
        .onAppear { check() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            check()
        }
    }

    private func open(_ anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }

    private func check(requestScreen: Bool = false) {
        let bundled = Bundle.main.url(forResource: "gateway", withExtension: "py") != nil
        guard let root = bundled ? Bundle.main.resourcePath : Bundle.main.object(forInfoDictionaryKey: "MeuMacProjectRoot") as? String else {
            helperStatus = "Local project configuration is missing."
            return
        }
        let project = URL(fileURLWithPath: root)
        let module = project.appendingPathComponent("modules/mac-cua")
        let python = module.appendingPathComponent(".venv/bin/python")
        let helper = helperBundle.appendingPathComponent("Contents/MacOS/MeuMacComputer")
        let process = Process()
        let output = Pipe()
        process.executableURL = helper
        process.arguments = [
            module.appendingPathComponent("main.py").path,
            requestScreen ? "--request-screen-permission" : "--permission-status"
        ]
        process.environment = ProcessInfo.processInfo.environment.merging([
            "PYTHONHOME": bundled ? helperBundle.appendingPathComponent("Contents").path : python.resolvingSymlinksInPath().deletingLastPathComponent().deletingLastPathComponent().path,
            "PYTHONPATH": module.path + ":" + (Bundle.main.object(forInfoDictionaryKey: "MeuMacPythonPackages") as? String ?? "")
        ]) { _, new in new }
        process.standardOutput = output
        process.terminationHandler = { _ in
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let values = (try? JSONSerialization.jsonObject(with: data)) as? [String: Bool]
            DispatchQueue.main.async {
                guard let values, let ax = values["accessibility"], let screen = values["screen"] else {
                    helperStatus = "Could not check the helper."
                    return
                }
                helperStatus = "Accessibility: \(ax ? "Allowed" : "Not granted") · Screen recording: \(screen ? "Allowed" : "Not granted")"
            }
        }
        do { try process.run() } catch { helperStatus = "Unavailable: \(error.localizedDescription)" }
    }
}

private struct PermissionRow: View {
    let kind: PermissionKind
    @ObservedObject var permissions: PermissionCenter

    var body: some View {
        let status = permissions.status(for: kind)
        HStack(alignment: .center, spacing: 14) {
            Group {
                switch kind.icon {
                case .integration(let integration):
                    IntegrationIcon(integration: integration, size: 24)
                case .system(let name):
                    Image(systemName: name)
                        .font(.title3)
                }
            }
            .frame(width: 26)
            .foregroundStyle(Palette.teal)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(kind.title)
                    .fontWeight(.medium)
                Text(kind.purpose)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if kind == .fullDiskAccess, let report = permissions.diskAccessReport {
                    Text(diskDetail(report))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            Text(kind == .fullDiskAccess && status.isGranted ? "Access verified" : status.label)
                .font(.callout.weight(.medium))
                .foregroundStyle(tint(for: status))
            action(for: status)
                .frame(minWidth: 150, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(kind.title): \(status.label)")
    }

    private func diskDetail(_ report: DiskAccessReport) -> String {
        var parts: [String] = []
        if !report.readable.isEmpty { parts.append("Readable: " + report.readable.joined(separator: ", ")) }
        if !report.denied.isEmpty { parts.append("Denied: " + report.denied.joined(separator: ", ")) }
        if !report.unavailable.isEmpty { parts.append("Unavailable: " + report.unavailable.joined(separator: ", ")) }
        return "Last check · " + parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func action(for status: PermissionStatus) -> some View {
        if kind == .fullDiskAccess {
            HStack {
                Button("Check access") { permissions.checkFullDiskAccess() }
                    .disabled(status == .checking)
                Button("Settings") { permissions.openSystemSettings(for: kind) }
            }
        } else if kind == .localNetwork {
            Button("Check access") { permissions.request(.localNetwork) }
                .disabled(status == .requesting || status == .checking)
        } else if status == .requesting || status == .checking {
            ProgressView()
                .controlSize(.small)
        } else if status == .appNotRunning || status.isRecordedAutomation {
            Menu("Settings") {
                Button("Open System Settings") { permissions.openSystemSettings(for: kind) }
                Divider()
                Button("Record Allowed from Settings") { permissions.recordAutomationSetting(true, for: kind) }
                Button("Record Denied from Settings") { permissions.recordAutomationSetting(false, for: kind) }
            }
        } else if status.isGranted {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Palette.grassGreen)
                .accessibilityHidden(true)
        } else if permissions.canRequestInApp(kind) {
            Button("Request") {
                permissions.request(kind)
            }
        } else {
            Button("Open System Settings") {
                permissions.openSystemSettings(for: kind)
            }
        }
    }

    private func tint(for status: PermissionStatus) -> Color {
        switch status {
        case .granted, .settingsConfirmed(true): Palette.grassGreen
        case .notRequested, .requesting, .checking, .appNotRunning, .limited, .lastChecked: Palette.chromeYellow
        default: Palette.oxideOrange
        }
    }
}
