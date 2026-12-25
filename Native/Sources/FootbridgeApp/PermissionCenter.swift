import AppKit
import Contacts
import CoreLocation
import CoreServices
import EventKit
import FootbridgeNative
import Foundation
import Network

enum PermissionKind: String, CaseIterable, Identifiable {
    case contacts
    case calendars
    case reminders
    case location
    case mailAutomation
    case notesAutomation
    case messagesAutomation
    case calendarAutomation
    case remindersAutomation
    case shortcutsAutomation
    case fullDiskAccess
    case localNetwork

    var id: String { rawValue }

    var title: String {
        switch self {
        case .contacts: "Contacts"
        case .calendars: "Calendars"
        case .reminders: "Reminders"
        case .location: "Location Services"
        case .mailAutomation: "Mail"
        case .notesAutomation: "Notes"
        case .messagesAutomation: "Messages"
        case .calendarAutomation: "Calendar Automation"
        case .remindersAutomation: "Reminders Automation"
        case .shortcutsAutomation: "Shortcuts Events"
        case .fullDiskAccess: "Full Disk Access"
        case .localNetwork: "Local Network"
        }
    }

    var purpose: String {
        switch self {
        case .contacts:
            "Let clients you grant Contacts search, browse, create, and update contacts."
        case .calendars:
            "Read and change events for clients you grant Calendar."
        case .reminders:
            "Read and change reminders for clients you grant Reminders."
        case .location:
            "Share this Mac's current location with clients you grant Location."
        case .mailAutomation:
            "Compose drafts, send, move, and open messages through Mail's scripting interface."
        case .notesAutomation:
            "Read, create, update, delete, and open notes through Notes' scripting interface."
        case .messagesAutomation:
            "Send messages through Messages' scripting interface."
        case .calendarAutomation:
            "Show an event in the Calendar app when a client asks to open it."
        case .remindersAutomation:
            "Show a reminder in the Reminders app when a client asks to open it."
        case .shortcutsAutomation:
            "List your shortcuts and find the one a client asks to inspect or run."
        case .fullDiskAccess:
            "Read-only access to the local Messages and Mail databases for search and new-message events."
        case .localNetwork:
            "Serve clients and deliver webhooks on your private network when you configure it."
        }
    }

    enum Icon {
        case integration(Integration)
        case system(String)
    }

    var icon: Icon {
        switch self {
        case .contacts: .integration(.contacts)
        case .calendars, .calendarAutomation: .integration(.calendar)
        case .reminders, .remindersAutomation: .integration(.reminders)
        case .mailAutomation: .integration(.mail)
        case .notesAutomation: .integration(.notes)
        case .messagesAutomation: .integration(.messages)
        case .shortcutsAutomation: .integration(.shortcuts)
        case .location: .system("location")
        case .fullDiskAccess: .system("externaldrive")
        case .localNetwork: .system("network")
        }
    }

    var automationBundleIdentifier: String? {
        switch self {
        case .mailAutomation: "com.apple.mail"
        case .notesAutomation: "com.apple.Notes"
        case .messagesAutomation: "com.apple.MobileSMS"
        case .calendarAutomation: "com.apple.iCal"
        case .remindersAutomation: "com.apple.reminders"
        case .shortcutsAutomation: "com.apple.shortcuts.events"
        default: nil
        }
    }

    var settingsAnchor: String {
        switch self {
        case .contacts: "Privacy_Contacts"
        case .calendars: "Privacy_Calendars"
        case .reminders: "Privacy_Reminders"
        case .location: "Privacy_LocationServices"
        case .mailAutomation, .notesAutomation, .messagesAutomation,
             .calendarAutomation, .remindersAutomation, .shortcutsAutomation: "Privacy_Automation"
        case .fullDiskAccess: "Privacy_AllFiles"
        case .localNetwork: "Privacy_LocalNetwork"
        }
    }
}

enum PermissionStatus: Equatable {
    case granted
    case notRequested
    case requesting
    case checking
    case denied
    case restricted
    case limited(String)
    case lastChecked(String)
    case settingsConfirmed(Bool)
    case notGrantedInSettings
    case appNotRunning
    case unavailable(String)

    var label: String {
        switch self {
        case .granted: "Allowed"
        case .notRequested: "Not requested"
        case .requesting: "Waiting for your answer…"
        case .checking: "Checking…"
        case .denied: "Denied"
        case .restricted: "Restricted by macOS"
        case .limited(let detail): detail
        case .lastChecked(let detail): "\(detail) · last checked"
        case .settingsConfirmed(let allowed): "\(allowed ? "Allowed" : "Denied") · confirmed in Settings"
        case .notGrantedInSettings: "Not enabled"
        case .appNotRunning: "Unknown · app closed"
        case .unavailable(let detail): detail
        }
    }

    var isGranted: Bool { self == .granted }
    var needsPermission: Bool {
        switch self {
        case .notRequested, .denied, .restricted, .limited, .notGrantedInSettings: true
        default: false
        }
    }
    var isUnverified: Bool {
        switch self {
        case .appNotRunning, .lastChecked, .settingsConfirmed, .unavailable: true
        default: false
        }
    }
    var previouslyAllowed: Bool {
        self == .lastChecked("Allowed") || self == .settingsConfirmed(true)
    }
    var isRecordedAutomation: Bool {
        switch self {
        case .lastChecked, .settingsConfirmed: true
        default: false
        }
    }
}

@MainActor
final class PermissionCenter: ObservableObject {
    /// Starts a Local Network check and returns the object to keep alive until it completes.
    typealias LocalNetworkCheck = (@escaping (PermissionStatus) -> Void) -> AnyObject

    /// Set once macOS has answered for Local Network, so checking at launch doesn't show its prompt.
    static let localNetworkAnsweredKey = "permissions.localNetworkAnswered"
    static let localNetworkResultKey = "permissions.localNetworkResult"

    @Published private(set) var statuses: [PermissionKind: PermissionStatus] = [:]
    @Published private(set) var diskAccessReport: DiskAccessReport?
    private static let diskReportKey = "permissions.diskAccessReport"

    var onContactsChanged: (() -> Void)?

    private let defaults: UserDefaults
    private let startLocalNetworkCheck: LocalNetworkCheck
    private var checkingAutomation: Set<PermissionKind> = []
    private var localNetworkCheck: AnyObject?
    private lazy var locationAuthorization = LocationAuthorization { [weak self] status in
        self?.statuses[.location] = status
    }
    private var activationObserver: NSObjectProtocol?
    private var workspaceObservers: [NSObjectProtocol] = []

    init(defaults: UserDefaults = .standard, localNetworkCheck: LocalNetworkCheck? = nil) {
        self.defaults = defaults
        startLocalNetworkCheck = localNetworkCheck ?? Self.probeLocalNetwork
        if let data = defaults.data(forKey: Self.diskReportKey),
           let report = try? JSONDecoder().decode(DiskAccessReport.self, from: data) {
            diskAccessReport = report
            statuses[.fullDiskAccess] = Self.diskStatus(report)
        }
        refreshAll()
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshAll() }
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let bundleID = app.bundleIdentifier else { return }
                MainActor.assumeIsolated {
                    guard let self, let kind = PermissionKind.allCases.first(where: {
                        $0.automationBundleIdentifier == bundleID
                    }), self.status(for: kind) != .requesting else { return }
                    self.refreshAutomation(kind, bundleIdentifier: bundleID)
                }
            })
        }
    }

    deinit {
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }

    func status(for kind: PermissionKind) -> PermissionStatus {
        statuses[kind] ?? .notRequested
    }

    var grantedCount: Int {
        PermissionKind.allCases.filter { status(for: $0).isGranted }.count
    }

    func refreshAll() {
        for kind in PermissionKind.allCases where status(for: kind) != .requesting {
            if kind == .fullDiskAccess {
                // Opening protected stores can itself trigger a macOS privacy prompt.
                if statuses[kind] == nil { statuses[kind] = .unavailable("Not checked") }
                continue
            }
            if kind == .localNetwork {
                refreshLocalNetwork()
                continue
            }
            if kind == .location {
                locationAuthorization.refresh()
                continue
            }
            if let bundleIdentifier = kind.automationBundleIdentifier {
                refreshAutomation(kind, bundleIdentifier: bundleIdentifier)
            } else {
                statuses[kind] = Self.currentStatus(for: kind)
            }
        }
    }

    func checkFullDiskAccess() {
        guard statuses[.fullDiskAccess] != .checking else { return }
        statuses[.fullDiskAccess] = .checking
        let bridge = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/footbridge-native-bridge")
        Task {
            guard let report = await Task.detached(priority: .utility, operation: {
                guard let data = Self.bridgeCall("permissions.disk_access_report", bridge: bridge) else { return nil as DiskAccessReport? }
                return try? JSONDecoder().decode(DiskAccessReport.self, from: data)
            }).value else {
                statuses[.fullDiskAccess] = .unavailable("Could not check the native bridge")
                return
            }
            diskAccessReport = report
            statuses[.fullDiskAccess] = Self.diskStatus(report)
            if let data = try? JSONEncoder().encode(report) {
                defaults.set(data, forKey: Self.diskReportKey)
            }
        }
    }

    nonisolated private static func bridgeCall(_ op: String, params: [String: String] = [:], bridge: URL) -> Data? {
        let process = Process()
        let input = Pipe(), output = Pipe()
        process.executableURL = bridge
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let request = try JSONSerialization.data(withJSONObject: ["op": op, "params": params])
            try input.fileHandleForWriting.write(contentsOf: request)
            try input.fileHandleForWriting.close()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let response = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  response["ok"] as? Bool == true, let result = response["result"] else { return nil }
            return try JSONSerialization.data(withJSONObject: result)
        } catch {
            return nil
        }
    }

    private static func diskStatus(_ report: DiskAccessReport) -> PermissionStatus {
        switch report.status {
        case "authorized": .granted
        case "partial": .limited("Partial data access")
        case "denied": .limited("Protected data inaccessible")
        default: .unavailable("Mail and Messages data unavailable")
        }
    }

    func request(_ kind: PermissionKind) {
        guard status(for: kind) != .requesting else { return }
        switch kind {
        case .contacts, .calendars, .reminders:
            statuses[kind] = .requesting
            Task {
                switch kind {
                case .contacts: _ = try? await CNContactStore().requestAccess(for: .contacts)
                case .calendars: _ = try? await EKEventStore().requestFullAccessToEvents()
                default: _ = try? await EKEventStore().requestFullAccessToReminders()
                }
                statuses[kind] = Self.currentStatus(for: kind)
                if kind == .contacts { onContactsChanged?() }
            }
        case .mailAutomation, .notesAutomation, .messagesAutomation,
             .calendarAutomation, .remindersAutomation, .shortcutsAutomation:
            guard let bundleIdentifier = kind.automationBundleIdentifier else { return }
            statuses[kind] = .requesting
            requestAutomation(kind, bundleIdentifier: bundleIdentifier)
        case .fullDiskAccess:
            openSystemSettings(for: kind)
        case .location:
            statuses[kind] = .requesting
            locationAuthorization.request()
        case .localNetwork:
            statuses[kind] = .requesting
            checkLocalNetwork()
        }
    }

    /// Checking Local Network can show a prompt, even after an earlier answer.
    /// Restore the last result and probe only when the user asks.
    private func refreshLocalNetwork() {
        guard statuses[.localNetwork] == nil else { return }
        switch defaults.string(forKey: Self.localNetworkResultKey) {
        case "granted": statuses[.localNetwork] = .granted
        case "denied": statuses[.localNetwork] = .denied
        default:
            statuses[.localNetwork] = defaults.bool(forKey: Self.localNetworkAnsweredKey)
                ? .limited("Check access") : .notRequested
        }
    }

    private func checkLocalNetwork() {
        guard localNetworkCheck == nil else { return }
        localNetworkCheck = startLocalNetworkCheck { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.localNetworkCheck = nil
                self.statuses[.localNetwork] = result
                if result == .granted || result == .denied {
                    self.defaults.set(true, forKey: Self.localNetworkAnsweredKey)
                    self.defaults.set(result == .granted ? "granted" : "denied", forKey: Self.localNetworkResultKey)
                }
            }
        }
    }

    private static func probeLocalNetwork(completion: @escaping (PermissionStatus) -> Void) -> AnyObject {
        let probe = LocalNetworkProbe(completion: completion)
        probe.start()
        return probe
    }

    func canRequestInApp(_ kind: PermissionKind) -> Bool {
        switch status(for: kind) {
        case .notRequested:
            kind != .fullDiskAccess
        case .limited:
            kind == .calendars || kind == .reminders
        default:
            false
        }
    }

    func openSystemSettings(for kind: PermissionKind) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(kind.settingsAnchor)"),
           NSWorkspace.shared.open(url) {
            return
        }
        if let settings = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            NSWorkspace.shared.openApplication(at: settings, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    static func automationDisplayStatus(_ status: PermissionStatus, kind: PermissionKind, defaults: UserDefaults) -> PermissionStatus {
        let key = "permissions.automation.\(kind.rawValue)"
        switch status {
        case .granted, .denied, .notRequested:
            defaults.set(status.label, forKey: key)
            return status
        case .appNotRunning:
            guard let previous = defaults.string(forKey: key) else { return .appNotRunning }
            if previous == "settings:allowed" { return .settingsConfirmed(true) }
            if previous == "settings:denied" { return .settingsConfirmed(false) }
            return .lastChecked(previous)
        default:
            return status
        }
    }

    func recordAutomationSetting(_ allowed: Bool, for kind: PermissionKind) {
        guard kind.automationBundleIdentifier != nil else { return }
        defaults.set(allowed ? "settings:allowed" : "settings:denied", forKey: "permissions.automation.\(kind.rawValue)")
        statuses[kind] = .settingsConfirmed(allowed)
    }

    private func refreshAutomation(_ kind: PermissionKind, bundleIdentifier: String) {
        guard !checkingAutomation.contains(kind) else { return }
        checkingAutomation.insert(kind)
        statuses[kind] = .checking
        Task { @MainActor in
            defer { checkingAutomation.remove(kind) }
            let status = await Task.detached(priority: .utility) {
                Self.automationStatus(bundleIdentifier: bundleIdentifier, askUserIfNeeded: false)
            }.value
            if statuses[kind] != .requesting {
                statuses[kind] = Self.automationDisplayStatus(status, kind: kind, defaults: defaults)
            }
        }
    }

    private func requestAutomation(_ kind: PermissionKind, bundleIdentifier: String) {
        Task { @MainActor in
            let launched = await Self.ensureRunning(bundleIdentifier: bundleIdentifier)
            guard launched else {
                statuses[kind] = .unavailable("Could not open the app")
                return
            }
            let status = await Task.detached(priority: .userInitiated) {
                Self.automationStatus(bundleIdentifier: bundleIdentifier, askUserIfNeeded: true)
            }.value
            statuses[kind] = Self.automationDisplayStatus(status, kind: kind, defaults: defaults)
        }
    }

    private static func ensureRunning(bundleIdentifier: String) async -> Bool {
        if !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty {
            return true
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return false
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        configuration.addsToRecentItems = false
        do {
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        } catch {
            return false
        }
        for _ in 0..<40 {
            if NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
                .contains(where: { $0.isFinishedLaunching }) {
                return true
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return false
    }

    nonisolated private static func automationStatus(
        bundleIdentifier: String,
        askUserIfNeeded: Bool
    ) -> PermissionStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleIdentifier)
        guard let descriptor = target.aeDesc else {
            return .unavailable("Unavailable")
        }
        let result = AEDeterminePermissionToAutomateTarget(
            descriptor,
            fourCharacterCode("core"),
            fourCharacterCode("getd"),
            askUserIfNeeded
        )
        switch result {
        case noErr:
            return .granted
        case OSStatus(errAEEventNotPermitted):
            return .denied
        case OSStatus(errAEEventWouldRequireUserConsent):
            return .notRequested
        case OSStatus(procNotFound):
            return .appNotRunning
        default:
            return .unavailable("Check failed (\(result))")
        }
    }

    nonisolated private static func fourCharacterCode(_ value: String) -> UInt32 {
        value.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    static func currentStatus(for kind: PermissionKind) -> PermissionStatus {
        switch kind {
        case .contacts:
            switch CNContactStore.authorizationStatus(for: .contacts) {
            case .authorized: return .granted
            case .notDetermined: return .notRequested
            case .denied: return .denied
            case .restricted: return .restricted
            @unknown default: return .limited("Limited access")
            }
        case .calendars, .reminders:
            switch EKEventStore.authorizationStatus(for: kind == .calendars ? .event : .reminder) {
            case .fullAccess: return .granted
            case .writeOnly: return .limited("Add-only access")
            case .notDetermined: return .notRequested
            case .denied: return .denied
            case .restricted: return .restricted
            @unknown default: return .unavailable("Unknown state")
            }
        case .fullDiskAccess:
            return .unavailable("Not checked")
        case .mailAutomation, .notesAutomation, .messagesAutomation,
             .calendarAutomation, .remindersAutomation, .shortcutsAutomation, .localNetwork, .location:
            return .notRequested
        }
    }

}

/// Tracks Meu Mac MCP's Location Services authorization and asks for it.
/// Core Location reports every change, including the first state, to the delegate.
@MainActor
private final class LocationAuthorization: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let onChange: (PermissionStatus) -> Void
    private var servicesEnabled = true
    private var asking = false

    init(onChange: @escaping (PermissionStatus) -> Void) {
        self.onChange = onChange
        super.init()
        manager.delegate = self
    }

    /// Whether Location Services is on for the whole Mac; that check can block, so it runs off the main thread.
    func refresh() {
        publish()
        Task {
            servicesEnabled = await Task.detached(priority: .utility) { CLLocationManager.locationServicesEnabled() }.value
            publish()
        }
    }

    func request() {
        if manager.authorizationStatus == .notDetermined {
            asking = true
            manager.requestWhenInUseAuthorization()
        }
        refresh()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.publish() }
    }

    private func publish() {
        let authorization = manager.authorizationStatus
        if authorization != .notDetermined || !servicesEnabled { asking = false }
        let status: PermissionStatus
        switch authorization {
        case _ where !servicesEnabled: status = .unavailable("Location Services is off")
        case .authorizedAlways, .authorizedWhenInUse: status = .granted
        case .notDetermined: status = asking ? .requesting : .notRequested
        case .denied: status = .denied
        case .restricted: status = .restricted
        @unknown default: status = .unavailable("Unknown state")
        }
        onChange(status)
    }
}

/// Triggers the macOS Local Network prompt by advertising and browsing for this app's own Bonjour service.
/// Discovering the service proves access; a policy-denied browser state proves denial.
private final class LocalNetworkProbe: @unchecked Sendable {
    private let queue = DispatchQueue(label: "dev.footbridge.local-network-probe")
    private let completion: (PermissionStatus) -> Void
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var finished = false
    private let serviceName = "Footbridge-\(UUID().uuidString.prefix(8))"

    init(completion: @escaping (PermissionStatus) -> Void) {
        self.completion = completion
    }

    func start() {
        queue.async { [self] in
            do {
                let parameters = NWParameters.tcp
                parameters.includePeerToPeer = false
                let listener = try NWListener(using: parameters)
                listener.service = NWListener.Service(name: serviceName, type: "_footbridge._tcp")
                listener.newConnectionHandler = { $0.cancel() }
                listener.stateUpdateHandler = { [weak self] state in
                    if case .failed = state { self?.finish(.unavailable("Probe failed")) }
                }
                self.listener = listener
                listener.start(queue: queue)
            } catch {
                finish(.unavailable("Probe failed"))
                return
            }

            let browser = NWBrowser(for: .bonjour(type: "_footbridge._tcp", domain: nil), using: .tcp)
            browser.stateUpdateHandler = { [weak self] state in
                if case .waiting(let error) = state, Self.isPolicyDenied(error) {
                    self?.finish(.denied)
                }
            }
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                guard let self else { return }
                let found = results.contains { result in
                    if case .service(let name, _, _, _) = result.endpoint {
                        return name == self.serviceName
                    }
                    return false
                }
                if found { self.finish(.granted) }
            }
            self.browser = browser
            browser.start(queue: queue)

            queue.asyncAfter(deadline: .now() + 60) { [weak self] in
                self?.finish(.limited("No answer yet; try again"))
            }
        }
    }

    private static func isPolicyDenied(_ error: NWError) -> Bool {
        if case .dns(let code) = error {
            return code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied)
        }
        return false
    }

    private func finish(_ status: PermissionStatus) {
        guard !finished else { return }
        finished = true
        browser?.cancel()
        listener?.cancel()
        completion(status)
    }
}
