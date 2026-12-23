import Foundation
import LexicalCore

enum OnboardingStorageKeys {
    static let completed = "lexical.onboarding.completed.v1"
    static let currentStep = "lexical.onboarding.current_step.v1"
    static let notificationPrompted = "lexical.onboarding.notification_prompted.v1"
    static let exploreGraphHintSeen = "lexical.explore.graph_hint_seen.v1"
    static let articleStylePreference = "lexical.onboarding.article_style.v1"
    static let calibrationRank = "lexical.onboarding.calibration_rank.v1"
    static let calibrationConfidence = "lexical.onboarding.calibration_confidence.v1"
    static let calibrationAnswers = "lexical.onboarding.calibration_answers.v1"
    static let calibrationQuestionIndex = "lexical.onboarding.calibration_question_index.v1"
    static let flowVersion = "lexical.onboarding.flow_version.v1"
}

/// Round-trips mid-quiz calibration answers so progress survives relaunch.
enum CalibrationProgressStore {
    static func encode(_ answers: [String: OnboardingCalibrationAnswer]) -> Data? {
        try? JSONEncoder().encode(answers)
    }

    /// Decodes stored answers, dropping any whose question ID is not in the
    /// rebuilt question set (stale IDs from an older seed catalog).
    static func decode(_ data: Data?, validIDs: Set<String>) -> [String: OnboardingCalibrationAnswer] {
        guard let data,
              let stored = try? JSONDecoder().decode([String: OnboardingCalibrationAnswer].self, from: data)
        else { return [:] }
        return stored.filter { validIDs.contains($0.key) }
    }
}
