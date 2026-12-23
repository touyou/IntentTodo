#if os(macOS)
import AppKit
import SwiftUI
import TodoAppIntents

/// The macOS settings window: one toolbar tab per category, sized to the selected pane.
public struct MacSettingsView: View {
    @AppStorage("macSettingsSelectedCategory") private var storedCategory = MacSettingsCategory.manage.rawValue

    public init() {}

    public var body: some View {
        TabView(selection: selection) {
            ForEach(MacSettingsCategory.available) { category in
                Tab(value: category) {
                    MacSettingsPane(category: category)
                } label: {
                    Label {
                        category.title
                    } icon: {
                        Image(systemName: category.symbol)
                    }
                }
            }
        }
    }

    /// Falls back to the first tab when the stored one is not in this build (Diagnostics).
    private var selection: Binding<MacSettingsCategory> {
        Binding {
            MacSettingsCategory.available.first { $0.rawValue == storedCategory } ?? .manage
        } set: {
            storedCategory = $0.rawValue
        }
    }
}

private enum MacSettingsCategory: String, CaseIterable, Identifiable {
    case manage
    case statistics
    case about
    case diagnostics

    static var available: [MacSettingsCategory] {
        allCases.filter { $0 != .diagnostics || DiagnosticsAvailability.isEnabled }
    }

    var id: String { rawValue }

    var title: Text {
        switch self {
        case .manage: Text(.copy("Manage"))
        case .statistics: Text(.copy("Your Todos"))
        case .about: Text(.copy("About"))
        case .diagnostics: Text(verbatim: "Diagnostics")
        }
    }

    var symbol: String {
        switch self {
        case .manage: "folder"
        case .statistics: "checklist"
        case .about: "info.circle"
        case .diagnostics: "stethoscope"
        }
    }
}

private struct MacSettingsPane: View {
    let category: MacSettingsCategory

    var body: some View {
        switch category {
        case .manage:
            OrganizeSnapshotReader { snapshot in
                SettingsPane { ManageSection(organize: snapshot) }
            }
        case .statistics:
            OrganizeSnapshotReader { snapshot in
                SettingsPane { StatisticsSection(organize: snapshot) }
            }
        case .about:
            SettingsPane { AboutSections() }
        case .diagnostics:
            SettingsPane { DiagnosticsSection() }
        }
    }
}

/// Every pane has the same width and is as tall as its content, up to the screen.
private struct SettingsPane<Content: View>: View {
    @ViewBuilder let content: () -> Content

    @ScaledMetric private var width: CGFloat = 560

    var body: some View {
        Form {
            content()
        }
        .formStyle(.grouped)
        .environment(\.settingsSectionShowsHeader, false)
        // The cap has to come before `fixedSize`: the other way round the ideal height wins
        // and a tall pane runs off the screen.
        .frame(maxHeight: Self.screenCap)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: width)
    }

    /// The window cannot be resized, so whatever is taller than the screen has to scroll.
    /// 140 pt covers the menu bar, the title bar and the tabs.
    private static var screenCap: CGFloat {
        max(320, (NSScreen.main?.visibleFrame.height ?? 900) - 140)
    }
}
#endif
