import XCTest
@testable import FootbridgeNative

final class DiskAccessReportTests: XCTestCase {
    func testChecksActualStoresAndDistinguishesMissingData() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let mail = home.appendingPathComponent("Library/Mail/V10/MailData")
        try FileManager.default.createDirectory(at: mail, withIntermediateDirectories: true)
        try Data([1]).write(to: mail.appendingPathComponent("Envelope Index"))
        let report = DiskAccessReport.check(home: home)
        XCTAssertEqual(report.status, "authorized")
        XCTAssertEqual(report.readable, ["Mail"])
        XCTAssertEqual(report.unavailable, ["Messages"])

        var partial = report
        partial.denied = ["Messages"]
        XCTAssertEqual(partial.status, "partial")
    }
}
