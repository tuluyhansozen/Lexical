import LexicalCore
import SwiftUI

struct MinutesPicker: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver

    var body: some View {
        Picker("Minutes per day", selection: minutes) {
            ForEach(Limits.minutesPerDayChoices, id: \.self) { choice in
                Text(choice, format: .number)
            }
        }
    }

    private var minutes: Binding<Int> {
        Binding {
            store.minutesPerDay
        } set: { minutes in
            saver.save { try store.setMinutesPerDay(minutes) }
        }
    }
}
