import Combine
import UserNotifications

@MainActor
protocol FoodLogReminderNotificationCenter {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestReminderAuthorization() async throws -> Bool
    func pendingNotificationRequests() async -> [UNNotificationRequest]
    func add(_ request: UNNotificationRequest) async throws
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
}

extension UNUserNotificationCenter: FoodLogReminderNotificationCenter {
    func authorizationStatus() async -> UNAuthorizationStatus {
        await notificationSettings().authorizationStatus
    }

    func requestReminderAuthorization() async throws -> Bool {
        try await requestAuthorization(options: [.alert, .sound])
    }
}

@MainActor
final class FoodLogReminder: ObservableObject {
    private static let requestID = "healthy-heroes.daily-food-log"
    private static let timeKey = "settings.foodLogReminderTime"
    private static let defaultTime = 19 * 60

    @Published private(set) var minutesAfterMidnight: Int
    @Published private(set) var isEnabled = false
    @Published private(set) var isBlocked = false
    @Published private(set) var isUpdating = false
    @Published private(set) var hasLoaded = false
    @Published private(set) var hasError = false

    private let center: any FoodLogReminderNotificationCenter
    private let defaults: UserDefaults

    init(center: any FoodLogReminderNotificationCenter, defaults: UserDefaults = .standard) {
        self.center = center
        self.defaults = defaults
        let savedTime = (defaults.object(forKey: Self.timeKey) as? Int) ?? Self.defaultTime
        minutesAfterMidnight = (0..<1_440).contains(savedTime) ? savedTime : Self.defaultTime
    }

    func refresh() async {
        guard !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }

        let status = await center.authorizationStatus()
        isBlocked = status == .denied
        if isBlocked {
            cancel()
        } else if let time = await scheduledTime() {
            saveTime(time)
            isEnabled = true
        } else {
            isEnabled = false
        }
        hasLoaded = true
    }

    func setEnabled(_ enabled: Bool) async {
        guard !isUpdating else { return }
        if enabled {
            await schedule(minutesAfterMidnight, requestingPermission: true)
        } else {
            hasError = false
            cancel()
        }
    }

    func setTime(minutesAfterMidnight: Int) async {
        guard isEnabled, (0..<1_440).contains(minutesAfterMidnight) else { return }
        await schedule(minutesAfterMidnight, requestingPermission: false)
    }

    private func schedule(_ time: Int, requestingPermission: Bool) async {
        guard !isUpdating else { return }
        isUpdating = true
        hasError = false
        defer { isUpdating = false }

        do {
            guard try await canSchedule(requestingPermission: requestingPermission) else {
                cancel()
                return
            }
            try await center.add(Self.request(at: time))
            saveTime(time)
            isEnabled = true
        } catch {
            hasError = true
        }
    }

    private func canSchedule(requestingPermission: Bool) async throws -> Bool {
        let status = await center.authorizationStatus()
        if status == .notDetermined, requestingPermission {
            let granted = try await center.requestReminderAuthorization()
            isBlocked = !granted
            return granted
        }
        isBlocked = status == .denied
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    private func cancel() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.requestID])
        isEnabled = false
    }

    private func scheduledTime() async -> Int? {
        let request = await center.pendingNotificationRequests().first { $0.identifier == Self.requestID }
        guard let trigger = request?.trigger as? UNCalendarNotificationTrigger,
              trigger.repeats,
              let hour = trigger.dateComponents.hour,
              let minute = trigger.dateComponents.minute else { return nil }
        return hour * 60 + minute
    }

    private func saveTime(_ time: Int) {
        guard minutesAfterMidnight != time else { return }
        minutesAfterMidnight = time
        defaults.set(time, forKey: Self.timeKey)
    }

    private static func request(at time: Int) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Healthy Heroes")
        content.body = String(localized: "Ready to add something to your Food Log?")
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: DateComponents(hour: time / 60, minute: time % 60),
            repeats: true
        )
        return UNNotificationRequest(identifier: requestID, content: content, trigger: trigger)
    }
}
