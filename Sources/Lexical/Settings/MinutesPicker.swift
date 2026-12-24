import LexicalCore
import SwiftUI

struct MinutesPicker: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    @State private var minutes = Limits.defaultMinutesPerDay

    var body: some View {
        Picker("Minutes per day", selection: $minutes) {
            ForEach(Limits.minutesPerDayChoices, id: \.self) { choice in
                Text(choice, format: .number)
            }
        }
        .onAppear { minutes = store.minutesPerDay }
        .onChange(of: minutes) {
            guard minutes != store.minutesPerDay else { return }
            if !saver.save({ try store.setMinutesPerDay(minutes) }) {
                minutes = store.minutesPerDay
            }
        }
    }
}
