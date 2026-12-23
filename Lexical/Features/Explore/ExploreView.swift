import SwiftUI
import SwiftData
import LexicalCore

/// Explore renders a fixed-topology daily matrix with accessibility-aware fallbacks.
struct ExploreView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @Query private var roots: [MorphologicalRoot]
    @Query private var lexemes: [LexemeDefinition]
    @Query private var userStates: [UserWordState]

    @State private var nodes: [ExploreMatrixNode] = []
    @State private var selectedNodeID: String?
    @State private var rootMeaning: String = ""
    @State private var nodeStatusByID: [String: UserWordStatus] = [:]
    @State private var infoData: WordDetailData?
    @State private var actionMessage: ExploreActionMessage?

    private let dailyRootResolver = DailyRootResolver()
    private let visualSpec = ExploreVisualSpec()
    private let triageService = NotificationTriageService()

    private var profile: UserProfile {
        UserProfile.resolveActiveProfile(modelContext: modelContext)
    }

    private var accessibilityMode: ExploreAccessibilityMode {
        ExploreAccessibilityMode.resolve(
            reduceMotion: reduceMotion,
            dynamicTypeSize: dynamicTypeSize
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let layoutWidth = geometry.size.width
            ZStack {
                matrixBackground(in: geometry.size).ignoresSafeArea()

                VStack(spacing: 0) {
                    headerView(layoutWidth: layoutWidth)

                    if accessibilityMode == .graph {
                        graphStage(in: geometry.size)
                    } else {
                        fallbackListView
                    }
                }
            }
        }
        .safeAreaPadding(.bottom, 78)
        .onAppear(perform: buildMatrix)
        .onChange(of: roots.count) { buildMatrix() }
        .onChange(of: lexemes.count) { buildMatrix() }
        .onChange(of: userStatesRevisionKey) { buildMatrix() }
        .sheet(item: $infoData) { detail in
            WordDetailSheet(
                data: detail,
                onAddToDeck: {
                    addToDeck(lemma: detail.lemma, definition: detail.definition)
                }
            )
            .presentationDetents([.medium, .large])
        }
        .alert(item: $actionMessage) { message in
            Alert(
                title: Text(message.title),
                message: Text(message.body),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    private func headerView(layoutWidth: CGFloat) -> some View {
        let scale = headerScale(for: layoutWidth)
        let titleColor = colorScheme == .dark
            ? Color(hex: visualSpec.titleDarkHex)
            : Color(hex: visualSpec.titleLightHex)
        let subtitleColor = colorScheme == .dark
            ? Color(hex: visualSpec.subtitleDarkHex)
            : Color(hex: visualSpec.subtitleLightHex)

        return VStack(alignment: .leading, spacing: 6 * scale) {
            Text(visualSpec.titleText)
                .font(.display(size: visualSpec.titleFontSize * scale, weight: .bold))
                .kerning(visualSpec.titleKerning * scale)
                .foregroundStyle(titleColor)
                .minimumScaleFactor(0.82)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("explore.headerTitle")

            Text(visualSpec.subtitleText)
                .font(.display(size: visualSpec.subtitleFontSize * scale, weight: .regular))
                .foregroundStyle(subtitleColor)
                .minimumScaleFactor(0.85)
                .lineLimit(1)
                .accessibilityIdentifier("explore.subtitle")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 16 * scale)
        .padding(.horizontal, 24 * scale)
        .padding(.bottom, 16 * scale)
    }

    private func graphStage(in size: CGSize) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)
            matrixView
                .frame(height: min(max(size.height * 0.62, 420), 640))
            Spacer(minLength: 10)
        }
    }

    private var matrixView: some View {
        GeometryReader { geometry in
            let scale = matrixScale(for: geometry.size)
            ZStack {
                edgeLayer(in: geometry.size)

                ForEach(nodes) { node in
                    nodeButton(for: node, scale: scale, size: geometry.size)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private func nodeButton(for node: ExploreMatrixNode, scale: CGFloat, size: CGSize) -> some View {
        let role = glassNodeRole(for: node)

        Button {
            openDetail(for: node)
        } label: {
            nodeLabel(for: node, scale: scale)
                .frame(width: node.diameter * scale, height: node.diameter * scale)
                .glassNodeStyle(role)
        }
        .buttonStyle(.plain)
        .scaleEffect(selectedNodeID == node.id ? 1.05 : 1)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: selectedNodeID)
        .position(position(for: node, in: size))
        .accessibilityIdentifier(node.accessibilityID)
        .accessibilityLabel(ExploreNodeLabelPolicy.accessibilityLabel(for: node.label))
        .accessibilityHint(node.role == .root ? rootMeaning : "Double tap for details")
        .accessibilityValue(node.role == .leaf ? statusSummary(for: node) : "Root")
    }

    @ViewBuilder
    private func nodeLabel(for node: ExploreMatrixNode, scale: CGFloat) -> some View {
        if node.role == .root {
            VStack(spacing: 2 * scale) {
                Text(node.label.lowercased())
                    .font(.display(size: visualSpec.rootPrimaryFontSize * scale, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("ROOT")
                    .font(.display(size: visualSpec.rootSecondaryFontSize * scale, weight: .medium))
                    .tracking(1.4)
                    .lineLimit(1)
            }
        } else {
            Text(
                ExploreNodeLabelPolicy.renderedLabel(
                    for: node.label,
                    dynamicTypeSize: dynamicTypeSize
                )
            )
            .font(.display(size: visualSpec.leafFontSize * scale, weight: .semibold))
            .tracking(0.15)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.65)
            .padding(.horizontal, 6)
        }
    }

    private var fallbackListView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Accessible list mode")
                    .font(.display(.caption, weight: .semibold))
                    .foregroundStyle(Color.adaptiveTextSecondary)
                    .padding(.top, 4)

                ForEach(nodes) { node in
                    fallbackListRow(for: node)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("explore.fallbackList")
    }

    private func fallbackListRow(for node: ExploreMatrixNode) -> some View {
        Button {
            openDetail(for: node)
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(glassNodeRole(for: node).accentColor)
                    .frame(width: 12, height: 12)

                VStack(alignment: .leading, spacing: 2) {
                    Text(ExploreNodeLabelPolicy.accessibilityLabel(for: node.label))
                        .font(.display(.body, weight: .semibold))
                        .foregroundStyle(Color.adaptiveText)

                    Text(node.role == .root ? rootMeaning : statusSummary(for: node))
                        .font(.display(.caption, weight: .regular))
                        .foregroundStyle(Color.adaptiveTextSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.adaptiveTextSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.adaptiveSurfaceElevated.opacity(0.9))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.adaptiveBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(node.accessibilityID)
    }

    private func statusSummary(for node: ExploreMatrixNode) -> String {
        guard let status = nodeStatusByID[node.id] else { return "New" }
        switch status {
        case .known: return "Known"
        case .learning: return "Learning"
        case .new: return "New"
        case .ignored: return "Unknown"
        }
    }

    private func openDetail(for node: ExploreMatrixNode) {
        let card = reviewCard(for: node)
        selectedNodeID = node.id
        infoData = WordDetailDataBuilder.build(for: card, modelContext: modelContext)
    }

    private func glassNodeRole(for node: ExploreMatrixNode) -> GlassNodeRole {
        guard node.role != .root else { return .root }
        return ExploreVisualSpec.glassRole(for: nodeStatusByID[node.id])
    }

    private func edgeLayer(in size: CGSize) -> some View {
        Canvas { context, _ in
            guard let root = nodes.first(where: { $0.role == .root }) else { return }
            let rootPos = position(for: root, in: size)

            for leaf in nodes where leaf.role == .leaf {
                let leafPos = position(for: leaf, in: size)
                var path = Path()
                path.move(to: rootPos)
                path.addLine(to: leafPos)

                let leafRole = glassNodeRole(for: leaf)
                let lineOpacity = colorScheme == .dark
                    ? visualSpec.connectorOpacityDark
                    : visualSpec.connectorOpacityLight

                let gradient = Gradient(colors: [
                    GlassNodeRole.root.accentColor.opacity(lineOpacity),
                    leafRole.accentColor.opacity(lineOpacity * 0.82)
                ])

                context.stroke(
                    path,
                    with: .linearGradient(
                        gradient,
                        startPoint: rootPos,
                        endPoint: leafPos
                    ),
                    style: StrokeStyle(
                        lineWidth: visualSpec.connectorLineWidth,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            }
        }
        .accessibilityHidden(true)
    }

    private func position(for node: ExploreMatrixNode, in size: CGSize) -> CGPoint {
        let width = max(1, size.width - (visualSpec.matrixHorizontalInset * 2))
        let height = max(1, size.height - visualSpec.matrixTopInset - visualSpec.matrixBottomInset)

        return CGPoint(
            x: visualSpec.matrixHorizontalInset + (node.position.x * width),
            y: visualSpec.matrixTopInset + (node.position.y * height)
        )
    }

    private func headerScale(for layoutWidth: CGFloat) -> CGFloat {
        let scale = layoutWidth / 393.0
        return scale.clamped(to: 0.88...1.22)
    }

    private func matrixScale(for size: CGSize) -> CGFloat {
        let scale = size.width / 393.0
        return scale.clamped(to: 0.9...1.22)
    }

    @ViewBuilder
    private func matrixBackground(in size: CGSize) -> some View {
        let base = colorScheme == .dark
            ? Color(hex: visualSpec.darkBackgroundHex)
            : Color(hex: visualSpec.lightBackgroundHex)

        if reduceTransparency {
            base
        } else {
            ZStack {
                base
                RadialGradient(
                    colors: [
                        GlassNodeRole.root.accentColor.opacity(colorScheme == .dark ? 0.12 : 0.08),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 26,
                    endRadius: min(size.width, size.height) * 0.68
                )
            }
        }
    }

    private var userStatesRevisionKey: Int {
        var hasher = Hasher()
        for state in userStates {
            hasher.combine(state.userLemmaKey)
            hasher.combine(state.statusRawValue)
            hasher.combine(state.reviewCount)
            hasher.combine(state.stateUpdatedAt.timeIntervalSinceReferenceDate)
            hasher.combine(state.nextReviewDate?.timeIntervalSinceReferenceDate ?? -1)
        }
        return hasher.finalize()
    }

    private func buildMatrix() {
        guard let resolution = dailyRootResolver.resolve(
            roots: roots,
            lexemes: lexemes,
            userStates: userStates,
            profile: profile,
            highlightedLemma: nil
        ) else {
            renderFallbackMatrix()
            return
        }

        let rootID = "root:\(resolution.centerLemma.lowercased())"
        var matrixNodes: [ExploreMatrixNode] = [
            ExploreMatrixNode(
                id: rootID,
                accessibilityID: "explore.node.root",
                label: resolution.centerLemma.lowercased(),
                role: .root,
                position: visualSpec.rootPosition,
                diameter: visualSpec.rootDiameter
            )
        ]

        var statusMap: [String: UserWordStatus] = [:]
        let satellites = Array(resolution.satellites.prefix(visualSpec.leafSlots.count))

        for (index, slot) in visualSpec.leafSlots.enumerated() {
            let satellite = satellites[safe: index]
            let title = satellite.map { displayLabel($0.lemma) } ?? slot.label
            let nodeID = "leaf:\(title.lowercased()):\(index)"

            matrixNodes.append(
                ExploreMatrixNode(
                    id: nodeID,
                    accessibilityID: "explore.node.leaf.\(index)",
                    label: title,
                    role: .leaf,
                    position: slot.position,
                    diameter: slot.diameter
                )
            )

            if let status = satellite?.status {
                statusMap[nodeID] = status
            }
        }

        nodes = matrixNodes
        selectedNodeID = selectedNodeID.flatMap { previous in
            matrixNodes.contains(where: { $0.id == previous }) ? previous : nil
        } ?? rootID
        rootMeaning = resolution.rootMeaning.isEmpty ? visualSpec.rootMeaning : resolution.rootMeaning
        nodeStatusByID = statusMap
    }

    private func renderFallbackMatrix() {
        let rootID = "root:\(visualSpec.rootLabel)"
        var matrixNodes: [ExploreMatrixNode] = [
            ExploreMatrixNode(
                id: rootID,
                accessibilityID: "explore.node.root",
                label: visualSpec.rootLabel,
                role: .root,
                position: visualSpec.rootPosition,
                diameter: visualSpec.rootDiameter
            )
        ]

        for (index, leaf) in visualSpec.leafSlots.enumerated() {
            matrixNodes.append(
                ExploreMatrixNode(
                    id: "leaf:\(leaf.label.lowercased()):\(index)",
                    accessibilityID: "explore.node.leaf.\(index)",
                    label: leaf.label,
                    role: .leaf,
                    position: leaf.position,
                    diameter: leaf.diameter
                )
            )
        }

        nodes = matrixNodes
        selectedNodeID = rootID
        rootMeaning = visualSpec.rootMeaning
        nodeStatusByID = [:]
    }

    private func displayLabel(_ lemma: String) -> String {
        let cleaned = lemma.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = cleaned.first else { return lemma }
        return first.uppercased() + cleaned.dropFirst()
    }

    private func reviewCard(for node: ExploreMatrixNode) -> ReviewCard {
        let normalizedLemma = node.label
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        let lexeme = lexemes.first { $0.lemma == normalizedLemma }
        let state = userStates.first {
            $0.userId == profile.userId && $0.lemma == normalizedLemma
        }

        return ReviewCard(
            lemma: normalizedLemma,
            originalWord: node.label,
            contextSentence: lexeme?.sampleSentence ?? "Use '\(normalizedLemma)' in a sentence.",
            definition: lexeme?.basicMeaning,
            stability: state?.stability ?? 0.2,
            difficulty: state?.difficulty ?? 0.3,
            retrievability: state?.retrievability ?? 0.25,
            nextReviewDate: state?.nextReviewDate,
            lastReviewDate: state?.lastReviewDate,
            reviewCount: state?.reviewCount ?? 0,
            createdAt: state?.createdAt ?? Date(),
            status: state?.status ?? .new
        )
    }

    @MainActor
    private func addToDeck(lemma: String, definition: String?) {
        let normalizedLemma = lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedLemma.isEmpty else { return }

        do {
            _ = try triageService.addToDeck(
                NotificationTriagePayload(
                    lemma: normalizedLemma,
                    definition: definition,
                    rank: nil
                ),
                modelContext: modelContext
            )
            buildMatrix()
            infoData = nil
            actionMessage = ExploreActionMessage(
                title: "Added to Deck",
                body: "\(displayLabel(normalizedLemma)) is ready for review."
            )
        } catch {
            actionMessage = ExploreActionMessage(
                title: "Couldn’t Add",
                body: "Try again in a moment."
            )
        }
    }
}

private struct ExploreMatrixNode: Identifiable {
    enum Role {
        case root
        case leaf
    }

    let id: String
    let accessibilityID: String
    let label: String
    let role: Role
    let position: CGPoint
    let diameter: CGFloat
}

private struct ExploreActionMessage: Identifiable {
    let id = UUID()
    let title: String
    let body: String
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        guard indices.contains(index) else { return nil }
        return self[index]
    }
}

private extension Comparable {
    func clamped(to limits: ClosedRange<Self>) -> Self {
        min(max(self, limits.lowerBound), limits.upperBound)
    }
}

@MainActor
private func explorePreviewContainer() -> ModelContainer {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: MorphologicalRoot.self,
        LexemeDefinition.self,
        UserWordState.self,
        UserProfile.self,
        configurations: config
    )

    let root = MorphologicalRoot(
        rootId: 1,
        root: "spec",
        basicMeaning: "A morphological root tied to seeing, looking, and observation."
    )
    container.mainContext.insert(root)

    let lexemes = [
        LexemeDefinition(lemma: "spectator", basicMeaning: "A person who watches at a show, game, or other event."),
        LexemeDefinition(lemma: "retrospect", basicMeaning: "A survey or review of a past course of events or period of time."),
        LexemeDefinition(lemma: "spectacle", basicMeaning: "A visually striking performance or display.")
    ]
    for l in lexemes { container.mainContext.insert(l) }

    container.mainContext.insert(UserProfile(userId: UserProfile.fallbackLocalUserID, lexicalRank: 100))

    return container
}

#Preview {
    ExploreView()
        .modelContainer(explorePreviewContainer())
}
