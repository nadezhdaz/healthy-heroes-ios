import UserNotifications
import XCTest
@testable import HealthyHeroes

@MainActor
final class FoodLogReminderTests: XCTestCase {
    func testEnableRequestsPermissionAndSchedulesOneDailyReminder() async throws {
        let center = NotificationCenterStub()
        let reminder = FoodLogReminder(center: center, defaults: isolatedDefaults())
        await reminder.refresh()
        XCTAssertFalse(reminder.isEnabled)
        XCTAssertEqual(center.permissionRequests, 0)

        await reminder.setEnabled(true)
        XCTAssertTrue(reminder.isEnabled)
        XCTAssertEqual(center.permissionRequests, 1)
        let request = try XCTUnwrap(center.requests.values.first)
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertTrue(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.hour, 19)
        XCTAssertEqual(trigger.dateComponents.minute, 0)
        XCTAssertNil(trigger.dateComponents.timeZone)
    }

    func testDeniedPermissionRequiresSettingsAndDoesNotSchedule() async {
        let center = NotificationCenterStub()
        center.grantsPermission = false
        let reminder = FoodLogReminder(center: center, defaults: isolatedDefaults())

        await reminder.setEnabled(true)
        XCTAssertTrue(reminder.isBlocked)
        XCTAssertFalse(reminder.isEnabled)
        XCTAssertTrue(center.requests.isEmpty)
        await reminder.setEnabled(true)
        XCTAssertEqual(center.permissionRequests, 1)

        center.status = .authorized
        await reminder.refresh()
        XCTAssertFalse(reminder.isBlocked)
        XCTAssertFalse(reminder.isEnabled)
    }

    func testChangeReplacesRequestAndDisablePreservesPreferredTime() async throws {
        let defaults = isolatedDefaults()
        let center = NotificationCenterStub()
        center.status = .authorized
        let reminder = FoodLogReminder(center: center, defaults: defaults)
        await reminder.setEnabled(true)
        let initialID = try XCTUnwrap(center.requests.keys.first)
        await reminder.setTime(minutesAfterMidnight: 8 * 60 + 35)
        XCTAssertEqual(Set(center.requests.keys), [initialID])
        let trigger = try XCTUnwrap(center.requests[initialID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.hour, 8)
        XCTAssertEqual(trigger.dateComponents.minute, 35)

        let reopened = FoodLogReminder(center: center, defaults: defaults)
        await reopened.refresh()
        XCTAssertTrue(reopened.isEnabled)
        await reopened.setEnabled(false)
        XCTAssertTrue(center.requests.isEmpty)

        let disabled = FoodLogReminder(center: center, defaults: defaults)
        await disabled.refresh()
        XCTAssertFalse(disabled.isEnabled)
        XCTAssertEqual(disabled.minutesAfterMidnight, 8 * 60 + 35)
    }

    func testScheduleFailureKeepsLastConfirmedTime() async {
        let center = NotificationCenterStub()
        center.status = .authorized
        let reminder = FoodLogReminder(center: center, defaults: isolatedDefaults())
        center.failScheduling = true
        await reminder.setEnabled(true)
        XCTAssertFalse(reminder.isEnabled)
        XCTAssertTrue(reminder.hasError)
        XCTAssertTrue(center.requests.isEmpty)

        center.failScheduling = false
        await reminder.setEnabled(true)
        center.failScheduling = true
        await reminder.setTime(minutesAfterMidnight: 8 * 60)
        XCTAssertTrue(reminder.hasError)
        XCTAssertTrue(reminder.isEnabled)
        XCTAssertEqual(reminder.minutesAfterMidnight, 19 * 60)
        XCTAssertEqual(center.requests.count, 1)
    }

    func testRevokedPermissionRemovesThePendingReminder() async {
        let center = NotificationCenterStub()
        let reminder = FoodLogReminder(center: center, defaults: isolatedDefaults())
        await reminder.setEnabled(true)
        center.status = .denied
        await reminder.refresh()
        XCTAssertTrue(reminder.isBlocked)
        XCTAssertFalse(reminder.isEnabled)
        XCTAssertTrue(center.requests.isEmpty)
    }

    private func isolatedDefaults() -> UserDefaults {
        let suite = "FoodLogReminderTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }
}

@MainActor
private final class NotificationCenterStub: FoodLogReminderNotificationCenter {
    var status = UNAuthorizationStatus.notDetermined
    var grantsPermission = true
    var failScheduling = false
    private(set) var permissionRequests = 0
    private(set) var requests: [String: UNNotificationRequest] = [:]

    func authorizationStatus() async -> UNAuthorizationStatus { status }

    func requestReminderAuthorization() async throws -> Bool {
        permissionRequests += 1
        status = grantsPermission ? .authorized : .denied
        return grantsPermission
    }

    func pendingNotificationRequests() async -> [UNNotificationRequest] { Array(requests.values) }

    func add(_ request: UNNotificationRequest) async throws {
        if failScheduling { throw CocoaError(.fileWriteUnknown) }
        requests[request.identifier] = request
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        for id in identifiers { requests.removeValue(forKey: id) }
    }
}
