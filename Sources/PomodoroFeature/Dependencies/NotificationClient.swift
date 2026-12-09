import ComposableArchitecture
import Foundation
#if canImport(UserNotifications)
    import UserNotifications
#endif

/// Tells the user a session ended while the app wasn't in front.
@DependencyClient
public struct NotificationClient: Sendable {
    public var schedule: @Sendable (_ title: String, _ body: String, _ date: Date) async -> Void
    public var cancel: @Sendable () async -> Void
}

extension NotificationClient: DependencyKey {
    static let identifier = "session-end"

    public static var liveValue: Self {
        #if canImport(UserNotifications)
            // A bare executable (the CLI) has no bundle, and UNUserNotificationCenter traps without one.
            guard Bundle.main.bundleIdentifier != nil else { return noop }
            return Self(
                schedule: { title, body, date in
                    let center = UNUserNotificationCenter.current()
                    guard await (try? center.requestAuthorization(options: [.alert, .sound])) == true else { return }
                    let content = UNMutableNotificationContent()
                    content.title = title
                    content.body = body
                    content.sound = .default
                    let interval = max(1, date.timeIntervalSinceNow)
                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
                    let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
                    try? await center.add(request)
                },
                cancel: {
                    UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
                }
            )
        #else
            return noop
        #endif
    }

    public static let noop = Self(schedule: { _, _, _ in }, cancel: {})
    public static let testValue = Self()
    public static let previewValue = noop
}

public extension DependencyValues {
    var notifications: NotificationClient {
        get { self[NotificationClient.self] }
        set { self[NotificationClient.self] = newValue }
    }
}
