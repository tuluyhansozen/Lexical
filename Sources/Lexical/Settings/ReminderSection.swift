import LexicalCore
import SwiftUI

struct ReminderSection: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    @Environment(\.openURL) private var openURL
    @State private var isOn = false
    @State private var time = Date.now
    @State private var isPermissionMissing = false

    private static let defaultMinute = 19 * 60

    var body: some View {
        Section {
            Toggle("Daily reminder", isOn: $isOn)
            if isOn {
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
            }
            if isPermissionMissing {
                Button("Allow Notifications in Settings", action: openNotificationSettings)
            }
        } footer: {
            if isPermissionMissing {
                Text("Notifications are turned off for this app, so the reminder can't appear.")
                    .foregroundStyle(Color(.softInk))
            }
        }
        .onAppear(perform: showSavedReminder)
        .onChange(of: isOn) { Task { await update() } }
        .onChange(of: time) { Task { await update() } }
    }

    private var minute: Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private func showSavedReminder() {
        let saved = store.reminderMinute ?? Self.defaultMinute
        time = Calendar.current.date(bySettingHour: saved / 60, minute: saved % 60, second: 0, of: .now) ?? .now
        isOn = store.reminderMinute != nil
    }

    private func update() async {
        let chosen = isOn ? minute : nil
        guard chosen != store.reminderMinute else { return }
        if chosen != nil {
            isPermissionMissing = await !Reminder.requestPermission()
            if isPermissionMissing {
                isOn = false
                return
            }
        }
        if saver.save({ try store.setReminder(minute: chosen) }) {
            await Reminder.schedule(minute: chosen)
        }
    }

    private func openNotificationSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
    }
}
