import Foundation

public enum AppearancePreference: String, CaseIterable, Sendable {
    case system, light, dark

    public var title: String {
        switch self {
        case .system: return String(localized: "System", bundle: .lexicalCore)
        case .light: return String(localized: "Light", bundle: .lexicalCore)
        case .dark: return String(localized: "Dark", bundle: .lexicalCore)
        }
    }
}

/// Typed preferences shared with the widget through the app-group container.
/// One instance per process is enough; views bind through `AppStorage` on
/// `AppPreferences.sharedDefaults` with the same keys.
public final class AppPreferences: @unchecked Sendable {
    public static let appearanceKey = "lexical.appearance.v1"
    public static let dailyGoalKey = "dailyGoal"
    public static let legacyDarkModeKey = "darkModeEnabled"
    public static let migrationKey = "lexical.preferences.migrated.v1"
    public static let fallbackDailyGoal = 5
    public static let dailyGoalRange = 1...10

    public static let sharedDefaults: UserDefaults =
        UserDefaults(suiteName: Persistence.appGroupIdentifier) ?? .standard
    public static let shared = AppPreferences(shared: sharedDefaults, legacy: .standard)

    private let store: UserDefaults
    private let legacy: UserDefaults

    public init(shared: UserDefaults, legacy: UserDefaults) {
        self.store = shared
        self.legacy = legacy
    }

    public var appearance: AppearancePreference {
        get { store.string(forKey: Self.appearanceKey).flatMap(AppearancePreference.init(rawValue:)) ?? .system }
        set { store.set(newValue.rawValue, forKey: Self.appearanceKey) }
    }

    public var dailyGoal: Int {
        get {
            let stored = store.object(forKey: Self.dailyGoalKey) as? Int
            return Self.clampGoal(stored ?? Self.fallbackDailyGoal)
        }
        set { store.set(Self.clampGoal(newValue), forKey: Self.dailyGoalKey) }
    }

    public static func clampGoal(_ goal: Int) -> Int {
        min(dailyGoalRange.upperBound, max(dailyGoalRange.lowerBound, goal))
    }

    /// Moves the pre-app-group values over once. A later explicit choice is
    /// never overwritten by a stale legacy key.
    public func migrateLegacyValuesIfNeeded() {
        if let legacyDark = legacy.object(forKey: Self.legacyDarkModeKey) as? Bool {
            if store.object(forKey: Self.appearanceKey) == nil {
                appearance = legacyDark ? .dark : .light
            }
            legacy.removeObject(forKey: Self.legacyDarkModeKey)
        }
        if store.object(forKey: Self.dailyGoalKey) == nil,
           let legacyGoal = legacy.object(forKey: Self.dailyGoalKey) as? Int {
            dailyGoal = legacyGoal
        }
        store.set(true, forKey: Self.migrationKey)
    }
}
