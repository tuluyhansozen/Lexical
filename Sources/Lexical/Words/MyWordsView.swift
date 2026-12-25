import LexicalCore
import SwiftUI

struct MyWordsView: View {
    @Environment(LearningStore.self) private var store
    @State private var status = WordStatus.learning
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty {
                    Section {
                        ForEach(store.words(with: status)) { MyWordRow(word: $0) }
                    } header: {
                        Picker("Show", selection: $status) {
                            ForEach(WordStatus.allCases, id: \.self) { status in
                                Text("\(status.title) (\(store.count(of: status)))")
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .textCase(nil)
                    }
                } else {
                    ForEach(store.words(matching: search)) { MyWordRow(word: $0, showsStatus: true) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(.paper))
            .overlay {
                if search.isEmpty, store.count(of: status) == 0 {
                    ContentUnavailableView(
                        "No Words Here Yet",
                        systemImage: "text.book.closed",
                        description: Text(status.explanation)
                    )
                } else if !search.isEmpty, store.words(matching: search).isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .navigationTitle("My Words")
            .navigationDestination(for: Word.self) { WordDetailView(word: $0) }
            .searchable(text: $search, prompt: "Search your words")
        }
    }
}
