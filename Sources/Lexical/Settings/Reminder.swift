import UserNotifications

/// The daily notification that says today's words are ready.
enum Reminder {
    private static let identifier = "daily-reminder"

    /// Asks for permission if it was never asked. Returns whether it is allowed.
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Replaces the reminder, or removes it if there is no minute.
    static func schedule(minute: Int?) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard let minute else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Today's words are ready")
        content.body = String(localized: "A few minutes now keeps them in your memory.")
        content.sound = .default
        let time = DateComponents(hour: minute / 60, minute: minute % 60)
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        // Without permission this fails, and the settings screen says so.
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }
}
