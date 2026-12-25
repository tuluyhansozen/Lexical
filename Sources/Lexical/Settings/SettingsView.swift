import LexicalCore
import SwiftUI

struct SettingsView: View {
    var body: some View {
        Form {
            Group {
                PremiumSection()
                Section {
                    NewWordsRow()
                    MinutesPicker()
                } footer: {
                    Text("New words pause on days when reviews already fill this time.")
                        .foregroundStyle(Color(.softInk))
                }
                ReminderSection()
                Section {
                    NavigationLink("Check My Level Again") {
                        LevelRecheck()
                    }
                } footer: {
                    Text("Changes which new words you're offered. Your own words stay as they are.")
                        .foregroundStyle(Color(.softInk))
                }
                Section {
                    NavigationLink("Interests") { InterestsChoice() }
                } footer: {
                    Text("What your articles are about.")
                        .foregroundStyle(Color(.softInk))
                }
                Section {
                    NavigationLink("Credits") { CreditsView() }
                }
                AccountSection()
                DeleteDataSection()
            }
            .listRowBackground(Color(.card))
        }
        .paperListBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}
