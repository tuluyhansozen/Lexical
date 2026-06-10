import XCTest
import LexicalCore
@testable import Lexical

final class CalibrationProgressStoreTests: XCTestCase {
    func testRoundTripPreservesAnswersForValidQuestionIDs() throws {
        let answers: [String: OnboardingCalibrationAnswer] = [
            "real.spectacle.1200": .know,
            "real.prospect.2400": .unsure,
            "distractor.flornak.0": .dontKnow
        ]

        let data = try XCTUnwrap(CalibrationProgressStore.encode(answers))
        let restored = CalibrationProgressStore.decode(data, validIDs: Set(answers.keys))

        XCTAssertEqual(restored, answers)
    }

    func testDecodeDropsStaleQuestionIDs() throws {
        let answers: [String: OnboardingCalibrationAnswer] = [
            "real.spectacle.1200": .know,
            "real.obsolete.9999": .unsure
        ]

        let data = try XCTUnwrap(CalibrationProgressStore.encode(answers))
        let restored = CalibrationProgressStore.decode(data, validIDs: ["real.spectacle.1200"])

        XCTAssertEqual(restored, ["real.spectacle.1200": .know])
    }

    func testDecodeReturnsEmptyForGarbageData() {
        let restored = CalibrationProgressStore.decode(
            Data("not json".utf8),
            validIDs: ["real.spectacle.1200"]
        )
        XCTAssertTrue(restored.isEmpty)
        XCTAssertTrue(CalibrationProgressStore.decode(nil, validIDs: []).isEmpty)
    }
}

final class OnboardingProgressGateTests: XCTestCase {
    private let calibrationStep = 2
    private let completionStep = 8

    func testNormalizeSelectedStepPinsToCalibrationWhenNotCompleted() {
        let normalized = OnboardingProgressGate.normalizeSelectedStep(
            6,
            completionStep: completionStep,
            calibrationStep: calibrationStep,
            hasCompletedCalibration: false
        )

        XCTAssertEqual(normalized, calibrationStep)
    }

    func testNormalizeSelectedStepPreservesProgressWhenCompleted() {
        let normalized = OnboardingProgressGate.normalizeSelectedStep(
            6,
            completionStep: completionStep,
            calibrationStep: calibrationStep,
            hasCompletedCalibration: true
        )

        XCTAssertEqual(normalized, 6)
    }

    func testCanSkipRequiresCalibrationCompletion() {
        XCTAssertFalse(
            OnboardingProgressGate.canSkip(
                selectedStep: 1,
                completionStep: completionStep,
                calibrationStep: calibrationStep,
                hasCompletedCalibration: false
            )
        )
        XCTAssertTrue(
            OnboardingProgressGate.canSkip(
                selectedStep: 1,
                completionStep: completionStep,
                calibrationStep: calibrationStep,
                hasCompletedCalibration: true
            )
        )
    }
}
