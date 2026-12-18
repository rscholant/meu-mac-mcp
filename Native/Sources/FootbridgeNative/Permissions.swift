import AppKit
import Contacts
import CoreServices
import Darwin
import EventKit
import Foundation

public enum PermissionsOps {
    static let automationTargets: [String: String] = [
        "mail": "com.apple.mail",
        "notes": "com.apple.Notes",
        "messages": "com.apple.MobileSMS",
        "shortcuts": "com.apple.shortcuts.events",
        "calendar": "com.apple.iCal",
        "reminders": "com.apple.reminders",
    ]

    static func automation(_ bundleID: String, ask: Bool) -> String {
        var target = AEAddressDesc()
        let status = bundleID.withCString { ptr -> OSStatus in
            OSStatus(AECreateDesc(DescType(typeApplicationBundleID), ptr, strlen(ptr), &target))
        }
        guard status == noErr else { return "unknown" }
        defer { AEDisposeDesc(&target) }
        let result = AEDeterminePermissionToAutomateTarget(&target, AEEventClass(typeWildCard), AEEventID(typeWildCard), ask)
        switch result {
        case noErr: return "authorized"
        case OSStatus(errAEEventNotPermitted): return "denied"
        case OSStatus(errAEEventWouldRequireUserConsent): return "not_determined"
        case OSStatus(procNotFound): return "app_not_running"
        default: return "unknown"
        }
    }

    static func fullDiskAccess() -> String { DiskAccessReport.check().status }

    public static func diskAccessReport(_ p: Params) throws -> Any? {
        let report = DiskAccessReport.check()
        return ["readable": report.readable, "denied": report.denied,
                "unavailable": report.unavailable] as JSONObject
    }

    public static func dataAuthorization(_ p: Params) throws -> Any? {
        ["contacts": ContactsOps.status(), "calendars": EK.statusString(.event),
         "reminders": EK.statusString(.reminder)] as JSONObject
    }

    public static func status(_ p: Params) throws -> Any? {
        var apps: JSONObject = [:]
        for (key, bundle) in automationTargets { apps[key] = automation(bundle, ask: false) }
        return [
            "contacts": ContactsOps.status(),
            "calendars": EK.statusString(.event),
            "reminders": EK.statusString(.reminder),
            "automation": apps,
            "full_disk_access": fullDiskAccess(),
        ] as JSONObject
    }

    /// permissions.request {kind}: may show a system prompt; returns the resulting status.
    public static func request(_ p: Params) async throws -> Any? {
        let kind = try p.requiredString("kind")
        switch kind {
        case "contacts": return ["status": await ContactsOps.requestAccess()] as JSONObject
        case "calendars": return ["status": await EK.requestAccess(.event)] as JSONObject
        case "reminders": return ["status": await EK.requestAccess(.reminder)] as JSONObject
        case "full_disk_access":
            return ["status": fullDiskAccess(), "action": "open_settings"] as JSONObject
        default:
            guard kind.hasPrefix("automation."), let bundle = automationTargets[String(kind.dropFirst("automation.".count))] else {
                throw BridgeError.invalid("unknown permission kind")
            }
            var state = automation(bundle, ask: true)
            if state == "app_not_running", let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = false
                config.hides = true
                _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: config)
                for _ in 0..<20 where state == "app_not_running" {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    state = automation(bundle, ask: true)
                }
            }
            return ["status": state] as JSONObject
        }
    }
}

/// Checks only the protected stores used by Mail and Messages. macOS does not
/// expose a general Full Disk Access authorization API.
public struct DiskAccessReport: Codable, Equatable, Sendable {
    public var readable: [String] = []
    public var denied: [String] = []
    public var unavailable: [String] = []

    public var status: String {
        if !readable.isEmpty { return denied.isEmpty ? "authorized" : "partial" }
        return denied.isEmpty ? "unknown" : "denied"
    }

    public static func check(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Self {
        var report = Self()
        func probe(_ name: String, _ path: String) {
            let fd = open(path, O_RDONLY | O_NOFOLLOW)
            guard fd >= 0 else {
                if errno == EACCES || errno == EPERM { report.denied.append(name) }
                else { report.unavailable.append(name) }
                return
            }
            defer { close(fd) }
            var byte: UInt8 = 0
            let count = read(fd, &byte, 1)
            if count == 1 { report.readable.append(name) }
            else if count < 0 && (errno == EACCES || errno == EPERM) { report.denied.append(name) }
            else { report.unavailable.append(name) }
        }

        probe("Messages", home.appendingPathComponent("Library/Messages/chat.db").path)
        let mail = home.appendingPathComponent("Library/Mail")
        do {
            let versions = try FileManager.default.contentsOfDirectory(atPath: mail.path)
                .compactMap { name -> Int? in
                    guard name.first == "V" else { return nil }
                    return Int(name.dropFirst())
                }.sorted(by: >)
            if let version = versions.first {
                probe("Mail", mail.appendingPathComponent("V\(version)/MailData/Envelope Index").path)
            } else {
                report.unavailable.append("Mail")
            }
        } catch {
            let error = error as NSError
            let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError
            if [NSFileReadNoPermissionError].contains(error.code) ||
                [Int(EACCES), Int(EPERM)].contains(underlying?.code ?? error.code) {
                report.denied.append("Mail")
            } else { report.unavailable.append("Mail") }
        }
        return report
    }
}

public enum FilesOps {
    /// files.describe {path, name?, max_bytes?}: only for files the engine staged in the temporary directory.
    public static func describe(_ p: Params) throws -> Any? {
        let path = try p.requiredString("path")
        let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        let temp = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        guard url.path.hasPrefix(temp + "/") else { throw BridgeError.invalid("path is outside the staging directory") }
        return try Attachments.describe(file: url, name: try p.string("name"), maxBytes: min(try p.int("max_bytes") ?? 25_000_000, 25_000_000))
    }
}

/// Converts adapter results (which may contain nested optionals) into JSONSerialization-compatible values.
public func jsonValue(_ value: Any?) -> Any {
    guard let value else { return NSNull() }
    let mirror = Mirror(reflecting: value)
    if mirror.displayStyle == .optional {
        guard let child = mirror.children.first else { return NSNull() }
        return jsonValue(child.value)
    }
    // Checked first: a JSON-parsed boolean also matches the integer cases below.
    if let n = value as? NSNumber, isJSONBool(n) { return n }
    switch value {
    case let d as [String: Any?]:
        var out: [String: Any] = [:]
        for (k, v) in d { let j = jsonValue(v); if !(j is NSNull) { out[k] = j } }
        return out
    case let d as [String: Any]:
        var out: [String: Any] = [:]
        for (k, v) in d { let j = jsonValue(v); if !(j is NSNull) { out[k] = j } }
        return out
    case let a as [Any?]: return a.map(jsonValue)
    case let a as [Any]: return a.map(jsonValue)
    case let d as Date: return ISO.string(d)
    case let d as Data: return d.base64EncodedString()
    case let i as Int64: return NSNumber(value: i)
    case let i as Int32: return NSNumber(value: i)
    case let s as Substring: return String(s)
    case let n as NSNumber: return n
    case let s as String: return s
    case let b as Bool: return b
    case let i as Int: return i
    case let x as Double: return x
    default: return String(describing: value)
    }
}
