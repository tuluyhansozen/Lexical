import SwiftUI
import LexicalCore

extension AppearancePreference {
    /// `nil` follows the system setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Where a Settings row leads inside the Profile tab's NavigationStack.
enum SettingsDestination: String, CaseIterable, Hashable {
    case interests, widgets, library, acknowledgements

    var title: String {
        switch self {
        case .interests: return String(localized: "Interests")
        case .widgets: return String(localized: "Widgets")
        case .library: return String(localized: "Acquired Words")
        case .acknowledgements: return String(localized: "Acknowledgements")
        }
    }

    var accessibilityIdentifier: String { "settings.destination.\(rawValue)" }
}

struct AppearancePicker: View {
    @Binding var selection: AppearancePreference

    var body: some View {
        Picker("Appearance", selection: $selection) {
            ForEach(AppearancePreference.allCases, id: \.self) { option in
                Text(option.title).tag(option)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("Appearance")
        .accessibilityValue(selection.title)
        .accessibilityIdentifier("settings.appearancePicker")
    }
}
