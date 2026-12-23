import Foundation

#if DEBUG
    /// Simulation provider for tests and previews only. This type does not
    /// compile into Release, so production can never construct a mock.
    public final class MockLLMProvider: ArticleLLMProvider {
        public init() {}

        public func generateContent(prompt: String) async throws -> String {
            try await Task.sleep(nanoseconds: 700_000_000)

            let topic = Self.extractTopic(from: prompt)
            let targets = Self.extractWordList(marker: "Include these words explicitly:", from: prompt)
            let reinforcement = Self.extractWordList(marker: "Reinforcement words (must be present):", from: prompt)
            let stretch = Self.extractWordList(marker: "Stretch words (must be present):", from: prompt)
            let focusWords = Self.uniqueOrderedWords(from: targets + reinforcement + stretch)

            let body = Self.buildLongFormBody(
                topic: topic,
                focusWords: focusWords,
                targetWordCount: 400
            )
            let title = "Deep Dive: \(topic)"
            let payload: [String: Any] = [
                "title": title,
                "body_text": body,
                "used_reinforcement_words": reinforcement,
                "used_stretch_words": stretch,
                "target_words": targets,
                "glossary": []
            ]

            if let data = try? JSONSerialization.data(withJSONObject: payload),
               let json = String(data: data, encoding: .utf8) {
                return json
            }

            return """
            TITLE: \(title)

            \(body)
            """
        }

        private static func extractTopic(from prompt: String) -> String {
            let lines = prompt.components(separatedBy: .newlines)
            if let topicLine = lines.first(where: { $0.localizedCaseInsensitiveContains("Topic focus:") }) {
                let value = topicLine
                    .replacingOccurrences(of: "Topic focus:", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { return value }
            }

            for line in lines {
                guard let aboutRange = line.range(of: "about ", options: .caseInsensitive) else { continue }
                let candidate = line[aboutRange.upperBound...]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:"))
                if !candidate.isEmpty {
                    return candidate
                }
            }

            return "Technology"
        }

        private static func extractWordList(marker: String, from prompt: String) -> [String] {
            let lines = prompt.components(separatedBy: .newlines)
            guard let line = lines.first(where: { $0.localizedCaseInsensitiveContains(marker) }) else {
                return []
            }

            guard let markerRange = line.range(of: marker, options: .caseInsensitive) else {
                return []
            }

            let remainder = line[markerRange.upperBound...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: ":"))
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if remainder.lowercased() == "none" {
                return []
            }

            return remainder
                .components(separatedBy: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty && $0 != "none" }
        }

        private static func uniqueOrderedWords(from words: [String]) -> [String] {
            var seen = Set<String>()
            var ordered: [String] = []
            for word in words {
                let normalized = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !normalized.isEmpty, seen.insert(normalized).inserted else { continue }
                ordered.append(normalized)
            }
            return ordered
        }

        private static func buildLongFormBody(
            topic: String,
            focusWords: [String],
            targetWordCount: Int
        ) -> String {
            let usableFocusWords = focusWords
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { $0.range(of: "^[a-z][a-z-]*$", options: .regularExpression) != nil }
            let focusDrills = usableFocusWords.prefix(6).map { lemma in
                "Notice how \(lemma) appears in a practical sentence so meaning stays attached to context."
            }.joined(separator: " ")
            let focusSentence = usableFocusWords.isEmpty
                ? "As you read, track how ideas connect across examples and summaries."
                : "Key learning words in this article are \(usableFocusWords.joined(separator: ", ")). \(focusDrills)"

            let intro = """
            Improving fluency in \(
                topic
            ) works best when reading and retrieval reinforce each other. Instead of jumping across disconnected snippets, \
            stay with one coherent argument and test your understanding as you go. \(
                focusSentence
            ) By the end of this article, you should be able to explain the main claim, name one trade-off, and reuse the \
            new vocabulary in your own sentence.
            """

            let reusableParagraphs = [
                """
                A practical reading routine starts with one question. Ask what problem is being solved and which assumptions \
                matter most. This sharpens attention, because each paragraph is judged for relevance instead of treated as \
                random information. Relevance-first reading improves retention and reduces cognitive noise.
                """,
                """
                Comprehension improves when examples are concrete and comparisons are explicit. A reliable pattern is simple: \
                define a concept, show one realistic example, then compare it with a near miss. This reveals boundaries, and \
                boundaries are what make vocabulary usable in speech and writing.
                """,
                """
                Retrieval is the multiplier. After each section, pause and summarize in one sentence without looking back. If \
                the summary is vague, revisit only the unclear lines. This keeps sessions efficient and turns passive exposure \
                into active reconstruction, which is slower now but more durable later.
                """,
                """
                Vocabulary grows faster when words reappear across functions: description, comparison, and decision-making. \
                Repetition with variation builds flexibility. A word should not only be recognized; it should be used to \
                explain a choice, challenge an idea, or propose a better next step.
                """,
                """
                For intermediate learners, speed should not replace reasoning depth. A better metric is decision quality after \
                reading: can you identify the strongest argument, one hidden assumption, and one alternative interpretation? \
                Actionable understanding is easier to retain than isolated facts.
                """,
                """
                Finish with short production: one summary sentence, one critique sentence, and one transfer sentence about how \
                you would apply the idea this week. This closes the loop from input to expression and makes later review \
                sessions faster and more stable.
                """
            ]

            var paragraphs: [String] = [intro]
            var nextIndex = 0
            while wordCount(in: paragraphs.joined(separator: " ")) < max(260, targetWordCount - 110) {
                paragraphs.append(reusableParagraphs[nextIndex % reusableParagraphs.count])
                nextIndex += 1
            }

            let closing = """
            In short, reading improves when structure, retrieval, and application stay connected. Keep articles cohesive, \
            reflect after each section, and end with a concrete weekly action. Repeating this cycle turns vocabulary into \
            usable fluency.
            """
            paragraphs.append(closing)
            let draft = paragraphs.joined(separator: "\n\n")
            return trimToWordLimit(
                draft,
                maxWords: max(320, targetWordCount + 30)
            )
        }

        private static func wordCount(in text: String) -> Int {
            text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
        }

        private static func trimToWordLimit(_ text: String, maxWords: Int) -> String {
            let tokens = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
            guard tokens.count > maxWords else {
                return text.trimmingCharacters(in: .whitespacesAndNewlines)
            }

            let clipped = tokens.prefix(maxWords).joined(separator: " ")
            if let punctuationIndex = clipped.lastIndex(where: { ".!?".contains($0) }) {
                let sentenceAligned = String(clipped[...punctuationIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !sentenceAligned.isEmpty {
                    return sentenceAligned
                }
            }
            return clipped.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
#endif
