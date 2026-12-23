import SwiftUI
import SwiftData
import LexicalCore

/// Explore renders a fixed-topology daily matrix with accessibility-aware fallbacks.
struct ExploreView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query private var roots: [MorphologicalRoot]
    @Query private var lexemes: [LexemeDefinition]
    @Query private var userStates: [UserWordState]

    @State private var nodes: [ExploreMatrixNode] = []
    @State private var selectedNodeID: String?
    @State private var rootMeaning: String = ""
    @State private var nodeStatusByID: [String: UserWordStatus] = [:]
    @State private var infoData: WordDetailData?
    @State private var infoCard: ReviewCard?
    @State private var actionMessage: ExploreActionMessage?
    @State private var showGraphHint = false
    @State private var graphTransform = ExploreGraphTransform()
    @GestureState private var pinchScale: CGFloat = 1
    @GestureState private var dragTranslation: CGSize = .zero
    @AppStorage(OnboardingStorageKeys.exploreGraphHintSeen) private var hasSeenGraphHint = false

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
                    headerView(layoutWidth: min(layoutWidth, AdaptiveLayout.readableWidth))
                        .adaptiveWidth()

                    if nodes.isEmpty {
                        emptyState
                    } else if accessibilityMode == .graph {
                        graphStage(in: geometry.size)
                    } else {
                        fallbackListView
                    }
                }

                if showGraphHint && accessibilityMode == .graph && !nodes.isEmpty {
                    graphHintOverlay
                        .padding(.horizontal, LayoutTokens.spacing16)
                        .adaptiveWidth()
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
        .safeAreaPadding(.bottom, 78)
        .onAppear {
            buildMatrix()
            if !hasSeenGraphHint {
                withAnimation(MotionTokens.animation(reduceMotion: reduceMotion)) {
                    showGraphHint = true
                }
            }
        }
        .onChange(of: roots.count) { buildMatrix() }
        .onChange(of: lexemes.count) { buildMatrix() }
        .onChange(of: userStatesRevisionKey) { buildMatrix() }
        .task {
            SeedLexemeIndex.prewarm()
        }
        .sheet(item: $infoData, onDismiss: {
            infoCard = nil
        }) { detail in
            // The policy travels on the item: sheet content can read stale @State.
            WordDetailSheet(
                data: detail,
                onAddToDeck: detail.allowsAddToDeck ? { addToDeck(lemma: detail.lemma, definition: detail.definition) } : nil
            )
            .presentationDetents(
                WordInfoSheetPresentation.detents(for: detail, includesPrimaryAction: detail.allowsAddToDeck)
            )
            .presentationContentInteraction(.scrolls)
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
        let titleColor = visualSpec.titleColor
        let subtitleColor = visualSpec.subtitleColor

        return VStack(alignment: .leading, spacing: 6 * scale) {
            Text(visualSpec.titleText)
                .scaledSystemFont(size: visualSpec.titleFontSize * scale, weight: .bold, design: .default)
                .kerning(visualSpec.titleKerning * scale)
                .tracking(0.4)
                .foregroundStyle(titleColor)
                .minimumScaleFactor(0.82)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("explore.headerTitle")

            Text(visualSpec.subtitleText)
                .scaledSystemFont(size: visualSpec.subtitleFontSize * scale, weight: .medium, design: .default)
                .kerning(visualSpec.subtitleKerning * scale)
                .foregroundStyle(subtitleColor)
                .minimumScaleFactor(0.85)
                .lineLimit(1)
                .accessibilityIdentifier("explore.subtitle")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 17 * scale)
        .padding(.horizontal, 24 * scale)
        .padding(.bottom, 10 * scale)
    }

    private func graphStage(in _: CGSize) -> some View {
        GeometryReader { proxy in
            let canvasSize = fittedCanvasSize(for: proxy.size)
            let scale = canvasSize.width / visualSpec.designCanvasSize.width
            // Live gesture values apply on top of the committed transform and
            // are clamped so the graph can never be pushed off screen.
            let live = ExploreGraphTransform.clamped(
                scale: graphTransform.scale * pinchScale,
                offset: CGSize(
                    width: graphTransform.offset.width + dragTranslation.width,
                    height: graphTransform.offset.height + dragTranslation.height
                ),
                canvas: canvasSize
            )

            matrixView(canvasSize: canvasSize, scale: scale)
                .scaleEffect(live.scale)
                .offset(live.offset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .contentShape(Rectangle())
                .gesture(graphGestures(canvas: canvasSize))
                .onTapGesture(count: 2) { resetGraphTransform() }
                .animation(MotionTokens.animation(reduceMotion: reduceMotion), value: graphTransform)
                // No identifier on the stage: SwiftUI would push it onto every node.
                .accessibilityAction(named: "Reset graph position") { resetGraphTransform() }
        }
    }

    private func graphGestures(canvas: CGSize) -> some Gesture {
        let magnify = MagnifyGesture()
            .updating($pinchScale) { value, state, _ in state = value.magnification }
            .onEnded { value in
                graphTransform = ExploreGraphTransform.clamped(
                    scale: graphTransform.scale * value.magnification,
                    offset: graphTransform.offset,
                    canvas: canvas
                )
            }
        let drag = DragGesture(minimumDistance: 8)
            .updating($dragTranslation) { value, state, _ in state = value.translation }
            .onEnded { value in
                graphTransform = ExploreGraphTransform.clamped(
                    scale: graphTransform.scale,
                    offset: CGSize(
                        width: graphTransform.offset.width + value.translation.width,
                        height: graphTransform.offset.height + value.translation.height
                    ),
                    canvas: canvas
                )
            }
        return magnify.simultaneously(with: drag)
    }

    private func resetGraphTransform() {
        graphTransform = ExploreGraphTransform()
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No word family today", systemImage: "circle.hexagongrid")
        } description: {
            Text("Word families appear once your vocabulary has finished loading.")
        }
        .accessibilityIdentifier("explore.emptyState")
    }

    private func matrixView(canvasSize: CGSize, scale: CGFloat) -> some View {
        ZStack {
            edgeLayer(in: canvasSize)

            ForEach(nodes) { node in
                nodeButton(for: node, scale: scale, size: canvasSize)
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
    }

    @ViewBuilder
    private func nodeButton(for node: ExploreMatrixNode, scale: CGFloat, size: CGSize) -> some View {
        Button {
            openDetail(for: node)
        } label: {
            nodeLabel(for: node, scale: scale)
                .frame(width: node.diameter * scale, height: node.diameter * scale)
                .modifier(
                    ExploreNodeSurface(
                        role: node.role,
                        visualSpec: visualSpec,
                        isSelected: selectedNodeID == node.id
                    )
                )
        }
        .buttonStyle(.plain)
        .scaleEffect(selectedNodeID == node.id && !reduceMotion ? 1.08 : 1.0)
        .position(position(for: node, in: size))
        .accessibilityIdentifier(node.accessibilityID)
        .accessibilityLabel(ExploreNodeLabelPolicy.accessibilityLabel(for: node.label))
        .accessibilityHint(node.role == .root ? rootMeaning : "Double tap for details")
        .accessibilityValue(node.role == .leaf ? statusSummary(for: node) : "Root")
        .animation(MotionTokens.animation(reduceMotion: reduceMotion), value: selectedNodeID)
    }

    @ViewBuilder
    private func nodeLabel(for node: ExploreMatrixNode, scale: CGFloat) -> some View {
        if node.role == .root {
            VStack(spacing: 2 * scale) {
                Text(node.label.lowercased())
                    .scaledSystemFont(size: visualSpec.rootPrimaryFontSize * scale, weight: .bold, design: .serif)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("root")
                    .scaledSystemFont(size: visualSpec.rootSecondaryFontSize * scale, weight: .regular, design: .default)
                    .foregroundStyle(visualSpec.rootSubtitleColor)
                    .lineLimit(1)
            }
        } else {
            Text(
                ExploreNodeLabelPolicy.renderedLabel(
                    for: node.label,
                    dynamicTypeSize: dynamicTypeSize
                )
            )
            .scaledSystemFont(size: visualSpec.leafFontSize * scale, weight: .regular, design: .default)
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
                    .foregroundStyle(Color.uiTextSecondary)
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
        // At accessibility sizes the row stacks vertically so the full word,
        // status, and action stay visible without clipping.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return Button {
            openDetail(for: node)
        } label: {
            layout {
                Circle()
                    .fill(node.role == .root ? rootListColor : leafListColor)
                    .frame(width: 12, height: 12)

                VStack(alignment: .leading, spacing: 2) {
                    Text(ExploreNodeLabelPolicy.accessibilityLabel(for: node.label))
                        .font(.display(.body, weight: .semibold))
                        .foregroundStyle(Color.uiTextPrimary)

                    Text(node.role == .root ? rootMeaning : statusSummary(for: node))
                        .font(.display(.caption, weight: .regular))
                        .foregroundStyle(Color.uiTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .scaledSystemFont(size: 12, weight: .semibold)
                    .foregroundStyle(Color.uiTextSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.uiSurfaceElevated.opacity(0.9))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.uiSeparator, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(node.accessibilityID)
    }

    private func statusSummary(for node: ExploreMatrixNode) -> String {
        guard let status = nodeStatusByID[node.id] else { return String(localized: "New") }
        switch status {
        case .known: return String(localized: "Known")
        case .learning: return String(localized: "Learning")
        case .new: return String(localized: "New")
        case .ignored: return String(localized: "Unknown")
        }
    }

    private func openDetail(for node: ExploreMatrixNode) {
        selectedNodeID = node.id
        guard node.role == .leaf else {
            infoCard = nil
            infoData = ExploreNodeDetail.rootDetail(root: node.label.lowercased(), meaning: rootMeaning)
            return
        }

        let card = reviewCard(for: node)
        let lemma = card.lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        infoCard = card
        infoData = WordDetailDataBuilder.build(for: card, modelContext: modelContext)

        Task { @MainActor in
            let hydrated = await WordDetailDataBuilder.buildEnsuringSeedData(
                for: card,
                modelContext: modelContext
            )
            guard infoData?.lemma == lemma else { return }
            infoData = hydrated
        }
    }

    private var leafListColor: Color {
        visualSpec.leafFillColor
    }

    private var rootListColor: Color {
        visualSpec.rootFillColor
    }

    private func edgeLayer(in size: CGSize) -> some View {
        Canvas { context, _ in
            guard let root = nodes.first(where: { $0.role == .root }) else { return }
            let rootPos = position(for: root, in: size)
            let lineColor = visualSpec.connectorColor
            let lineOpacity = visualSpec.connectorOpacity

            for leaf in nodes where leaf.role == .leaf {
                let leafPos = position(for: leaf, in: size)
                let isSelectedEdge: Bool = {
                    guard let selectedNodeID else { return false }
                    if selectedNodeID == root.id { return true }
                    return selectedNodeID == leaf.id
                }()
                let edgeOpacity = isSelectedEdge ? 1.0 : 0.54
                let edgeWidth = isSelectedEdge ? visualSpec.connectorLineWidth + 0.9 : visualSpec.connectorLineWidth

                var path = Path()
                path.move(to: rootPos)
                path.addLine(to: leafPos)

                context.stroke(
                    path,
                    with: .color(lineColor.opacity(lineOpacity * edgeOpacity)),
                    style: StrokeStyle(
                        lineWidth: edgeWidth,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            }
        }
        .accessibilityHidden(true)
    }

    private func position(for node: ExploreMatrixNode, in size: CGSize) -> CGPoint {
        return CGPoint(
            x: node.position.x * max(1, size.width),
            y: node.position.y * max(1, size.height)
        )
    }

    private func headerScale(for layoutWidth: CGFloat) -> CGFloat {
        let scale = layoutWidth / 393.0
        return scale.clamped(to: 0.88...1.22)
    }

    private func fittedCanvasSize(for availableSize: CGSize) -> CGSize {
        let designSize = visualSpec.designCanvasSize
        let widthScale = max(0.001, availableSize.width / designSize.width)
        let heightScale = max(0.001, availableSize.height / designSize.height)
        let scale = min(widthScale, heightScale).clamped(to: 0.74...1.28)

        return CGSize(
            width: designSize.width * scale,
            height: designSize.height * scale
        )
    }

    private func matrixBackground(in _: CGSize) -> some View {
        visualSpec.backgroundColor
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
            // No seeded roots yet: show a non-actionable empty state rather
            // than the Figma sample words as tappable buttons.
            nodes = []
            selectedNodeID = nil
            rootMeaning = ""
            nodeStatusByID = [:]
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
        // Slots without a real family member stay empty.
        for (index, satellite) in zip(visualSpec.leafSlots.indices, resolution.satellites) {
            let slot = visualSpec.leafSlots[index]
            let title = displayLabel(satellite.lemma)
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

            if let status = satellite.status {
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
            contextSentence: lexeme?.sampleSentence ?? ReviewCard.placeholderPrompt(for: normalizedLemma),
            definition: lexeme?.basicMeaning,
            stability: state?.stability ?? 0.2,
            difficulty: state?.difficulty ?? 0.3,
            lastReviewDate: state?.lastReviewDate,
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
                title: String(localized: "Added to Deck"),
                body: String(localized: "\(displayLabel(normalizedLemma)) is ready for review.")
            )
        } catch {
            actionMessage = ExploreActionMessage(
                title: String(localized: "Couldn’t Add"),
                body: String(localized: "Try again in a moment.")
            )
        }
    }
}

private extension ExploreView {
    var graphHintOverlay: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.spacing8) {
            Text("Graph tips")
                .font(.display(.subheadline, weight: .semibold))
                .foregroundStyle(Color.uiTextPrimary)

            Text("Tap a node for details. Drag to move the map, pinch to zoom, and double-tap to reset.")
                .scaledSystemFont(size: 13, weight: .regular)
                .foregroundStyle(Color.uiTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button("Got it") {
                hasSeenGraphHint = true
                withAnimation(MotionTokens.animation(reduceMotion: reduceMotion)) {
                    showGraphHint = false
                }
            }
            .buttonStyle(.appSecondaryOutline)
        }
        .padding(LayoutTokens.spacing16)
        .appCardSurface()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, LayoutTokens.spacing32)
    }
}

private struct ExploreActionMessage: Identifiable {
    let id = UUID()
    let title: String
    let body: String
}

private struct ExploreNodeSurface: ViewModifier {
    let role: ExploreMatrixNode.Role
    let visualSpec: ExploreVisualSpec
    let isSelected: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var isRoot: Bool {
        role == .root
    }

    private var fillColor: Color {
        if isRoot {
            return visualSpec.rootFillColor
        }
        return visualSpec.leafFillColor
    }

    private var borderWidth: CGFloat {
        isRoot ? visualSpec.rootBorderWidth : visualSpec.leafBorderWidth
    }

    private var borderColor: Color {
        isRoot ? visualSpec.rootBorderColor : visualSpec.leafBorderColor
    }

    private var textColor: Color {
        isRoot ? visualSpec.rootTextColor : visualSpec.leafTextColor
    }

    func body(content: Content) -> some View {
        content
            .foregroundStyle(textColor)
            .background(surface)
            .overlay(
                Circle()
                    .stroke(isSelected ? Color.uiAccentPrimary.opacity(0.92) : borderColor, lineWidth: isSelected ? 2.6 : borderWidth)
            )
            .overlay {
                if isSelected {
                    Circle()
                        .stroke(Color.white.opacity(0.84), lineWidth: 1.1)
                        .padding(2)
                }
            }
            .overlay {
                // A stroked emboss only; a filled Circle here would paint its
                // default foreground over the label.
                if !isRoot {
                    Circle()
                        .strokeBorder(Color.nodeEmboss, lineWidth: visualSpec.leafEmbossLineWidth)
                        .blur(radius: 1.2)
                }
            }
            .clipShape(Circle())
            .shadow(
                color: isRoot
                    ? visualSpec.rootShadowColor
                    : (isSelected ? Color.uiAccentPrimary.opacity(0.22) : Color.black.opacity(0.12)),
                radius: isRoot ? visualSpec.rootShadowRadius : (isSelected ? 7 : 4),
                x: 0,
                y: 2
            )
            .shadow(
                color: Color.white.opacity(colorScheme == .dark ? 0.06 : 0.28),
                radius: 1.4,
                x: -0.5,
                y: -0.5
            )
    }

    @ViewBuilder
    private var surface: some View {
        if reduceTransparency {
            Circle().fill(fillColor)
        } else {
            ZStack {
                Circle()
                    .fill(fillColor)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.18),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottom
                        )
                    )

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.clear,
                                Color.black.opacity(0.18)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.white.opacity(0.28),
                                Color.clear
                            ],
                            center: .topTrailing,
                            startRadius: 0,
                            endRadius: 45
                        )
                    )
            }
        }
    }
}

// Comparable.clamped(to:) is provided by LexicalCore (MotionService.swift).

@MainActor
private func explorePreviewContainer() -> ModelContainer {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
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
