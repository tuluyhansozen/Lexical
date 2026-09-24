import SwiftUI
import SwiftData
import LexicalCore
import Foundation

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppPreferences.appearanceKey, store: AppPreferences.sharedDefaults)
    private var appearanceRaw: String = AppearancePreference.system.rawValue
    @State private var router = AppRouter()
#if DEBUG
    @State private var didAutoCycle = false
    @Query private var debugLexemeItems: [LexemeDefinition]
#endif

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.selectedTab) {
            HomeFeedView(onOpenArticle: { router.navigate(to: .article(id: $0)) })
                .tag(0)
            ExploreView().tag(1)
            ReviewSessionView(
                startSignal: router.reviewStartSignal,
                onNavigateToReading: { router.navigate(to: .readingTab) }
            )
            .tag(2)
            StatsView().tag(3)
            NavigationStack { SettingsView() }.tag(4)
        }
        #if os(iOS)
        .tabViewStyle(.page(indexDisplayMode: .never))
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) {
            CustomTabBar(selectedTab: $router.selectedTab)
        }
        .preferredColorScheme((AppearancePreference(rawValue: appearanceRaw) ?? .system).colorScheme)
        #if os(iOS)
        .fullScreenCover(item: $router.presentation, content: destination)
        #else
        .sheet(item: $router.presentation, content: destination)
        #endif
        .alert("Link unavailable", isPresented: Binding(
            get: { router.routeError != nil }, set: { if !$0 { router.routeError = nil } }
        )) {
            Button("Return to Reading") { router.navigate(to: .readingTab) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(router.routeError ?? "")
        }
#if DEBUG
        .overlay(alignment: .topTrailing) {
            if ProcessInfo.processInfo.arguments.contains("--lexical-debug-seed-overlay") {
                DebugSeedOverlay(wordCount: debugLexemeItems.count)
                    .padding(.top, 12)
                    .padding(.trailing, 12)
            }
        }
#endif
        .onOpenURL { router.handle(url: $0) }
        // Cold launch (onAppear), warm resume (.active), and in-process staging
        // (notification tapped while foregrounded) all drain the same queue.
        .onAppear { router.consumePendingRoutes() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { router.consumePendingRoutes() }
        }
        .onReceive(NotificationCenter.default.publisher(for: PendingRouteStore.stagedNotification).receive(on: RunLoop.main)) { _ in
            router.consumePendingRoutes()
        }
        .environment(router)
#if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("--lexical-debug-open-explore") {
                router.selectedTab = 1
            } else if ProcessInfo.processInfo.arguments.contains("--lexical-debug-open-review") {
                router.selectedTab = 2
            } else if ProcessInfo.processInfo.arguments.contains("--lexical-debug-open-stats") {
                router.selectedTab = 3
            } else if ProcessInfo.processInfo.arguments.contains("--lexical-debug-open-profile") {
                router.selectedTab = 4
            }
            guard !didAutoCycle, ProcessInfo.processInfo.arguments.contains("--lexical-debug-autocycle") else { return }
            didAutoCycle = true
            Task { @MainActor in
                for tab in [0, 1, 2, 3, 4] {
                    router.selectedTab = tab
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                }
            }
        }
#endif
    }

    @ViewBuilder
    private func destination(_ presentation: AppPresentation) -> some View {
        NavigationStack {
            switch presentation {
            case .article(let id):
                ArticleDestinationView(articleID: id).id(id)
            case .prompt(let lemma, let definition):
                SingleCardPromptView(lemma: lemma, presetDefinition: definition)
                    .toolbar {
                        ToolbarItem {
                            Button("Close") { router.presentation = nil }
                                .accessibilityIdentifier("prompt.closeButton")
                        }
                    }
            }
        }
    }

}

#if DEBUG
private struct DebugSeedOverlay: View {
    let wordCount: Int

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text("Seed Count")
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(.white)
            Text("\(wordCount) words")
                .font(.caption2)
                .foregroundStyle(.white)
        }
        .padding(8)
        .background(Color.black.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
#endif
