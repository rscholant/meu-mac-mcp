import XCTest
@testable import FootbridgeApp

final class PermissionCenterTests: XCTestCase {
    func testClosedAutomationDoesNotRequestPermission() {
        for status in [PermissionStatus.appNotRunning, .lastChecked("Allowed"), .settingsConfirmed(true)] {
            XCTAssertFalse(status.needsPermission)
            XCTAssertTrue(status.isUnverified)
        }
        XCTAssertTrue(PermissionStatus.lastChecked("Allowed").previouslyAllowed)
        XCTAssertTrue(PermissionStatus.settingsConfirmed(true).previouslyAllowed)
        XCTAssertTrue(PermissionStatus.denied.needsPermission)
        XCTAssertTrue(PermissionStatus.notRequested.needsPermission)
    }

    private let suite = "FootbridgePermissionTests.\(UUID().uuidString)"
    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private final class FakeCheck {
        var completions: [(PermissionStatus) -> Void] = []

        func start(_ completion: @escaping (PermissionStatus) -> Void) -> AnyObject {
            completions.append(completion)
            return self
        }
    }

    @MainActor
    private func finish(_ check: FakeCheck, with status: PermissionStatus) async {
        check.completions.removeLast()(status)
        let delivered = expectation(description: "Check result delivered")
        DispatchQueue.main.async { delivered.fulfill() }
        await fulfillment(of: [delivered], timeout: 1)
    }

    @MainActor
    func testAnsweredRequestIsRestoredWithoutPromptingAfterRelaunch() async {
        let first = FakeCheck()
        let center = PermissionCenter(defaults: defaults, localNetworkCheck: first.start)
        XCTAssertEqual(center.status(for: .localNetwork), .notRequested)
        XCTAssertTrue(first.completions.isEmpty)

        center.request(.localNetwork)
        XCTAssertEqual(center.status(for: .localNetwork), .requesting)
        await finish(first, with: .granted)
        XCTAssertEqual(center.status(for: .localNetwork), .granted)

        let relaunch = FakeCheck()
        let relaunched = PermissionCenter(defaults: defaults, localNetworkCheck: relaunch.start)
        XCTAssertEqual(relaunched.status(for: .localNetwork), .granted)
        XCTAssertTrue(relaunch.completions.isEmpty)
        relaunched.request(.localNetwork)
        XCTAssertEqual(relaunch.completions.count, 1)
        await finish(relaunch, with: .denied)
        XCTAssertEqual(relaunched.status(for: .localNetwork), .denied)

        relaunched.refreshAll()
        XCTAssertEqual(relaunched.status(for: .localNetwork), .denied)
        XCTAssertTrue(relaunch.completions.isEmpty)
    }

    @MainActor
    func testUnansweredRequestIsNotCheckedAfterRelaunch() async {
        let first = FakeCheck()
        let center = PermissionCenter(defaults: defaults, localNetworkCheck: first.start)
        center.request(.localNetwork)
        await finish(first, with: .limited("No answer yet; try again"))

        let relaunch = FakeCheck()
        let relaunched = PermissionCenter(defaults: defaults, localNetworkCheck: relaunch.start)
        XCTAssertEqual(relaunched.status(for: .localNetwork), .notRequested)
        XCTAssertTrue(relaunch.completions.isEmpty)
    }

    @MainActor
    func testRefreshReadsDataPermissionsWithoutRequesting() {
        let center = PermissionCenter(defaults: defaults)
        center.refreshAll()
        for kind in [PermissionKind.contacts, .calendars, .reminders] {
            XCTAssertEqual(center.status(for: kind), PermissionCenter.currentStatus(for: kind))
        }
    }

    @MainActor
    func testClosedAutomationUsesLastCheckWithoutClaimingCurrentAccess() {
        XCTAssertEqual(
            PermissionCenter.automationDisplayStatus(.appNotRunning, kind: .notesAutomation, defaults: defaults),
            .appNotRunning
        )
        XCTAssertEqual(
            PermissionCenter.automationDisplayStatus(.granted, kind: .notesAutomation, defaults: defaults),
            .granted
        )
        let cached = PermissionCenter.automationDisplayStatus(.appNotRunning, kind: .notesAutomation, defaults: defaults)
        XCTAssertEqual(cached, .lastChecked("Allowed"))
        XCTAssertFalse(cached.isGranted)
        XCTAssertEqual(
            PermissionCenter.automationDisplayStatus(.denied, kind: .notesAutomation, defaults: defaults),
            .denied
        )
        XCTAssertEqual(
            PermissionCenter.automationDisplayStatus(.appNotRunning, kind: .notesAutomation, defaults: defaults),
            .lastChecked("Denied")
        )
    }

    @MainActor
    func testSettingsConfirmationIsInformationalAndReplacedByLiveCheck() {
        defaults.set("settings:allowed", forKey: "permissions.automation.notesAutomation")
        let confirmed = PermissionCenter.automationDisplayStatus(.appNotRunning, kind: .notesAutomation, defaults: defaults)
        XCTAssertEqual(confirmed, .settingsConfirmed(true))
        XCTAssertFalse(confirmed.isGranted)
        XCTAssertEqual(PermissionCenter.automationDisplayStatus(.denied, kind: .notesAutomation, defaults: defaults), .denied)
        XCTAssertEqual(PermissionCenter.automationDisplayStatus(.appNotRunning, kind: .notesAutomation, defaults: defaults), .lastChecked("Denied"))
    }
}
