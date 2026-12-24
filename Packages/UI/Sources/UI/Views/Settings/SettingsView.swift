// Organising, system integration, the About screen, and the diagnostics.

#if os(iOS) || os(visionOS) || os(macOS)
import AppIntents
import Domain
import SwiftData
import SwiftUI
import TodoAppIntents
#endif

#if os(iOS) || os(visionOS)

/// The app's settings.
///
/// Five things, in the order they are likely to be wanted:
///
/// 1. **Manage** — the lists and tags a todo can be filed under. Editing them lives here
///    and *browsing* them lives in the todo list (`TodoListsBrowseView`): renaming a list is
///    a rare, settings-shaped job, while switching to a list is part of reading your todos.
///    Putting both on one screen left the destructive actions in the path of ordinary
///    browsing.
/// 2. **Siri & Shortcuts** — `ShortcutsLink` is for *exploring* the App Shortcuts, "great
///    if your app has a lot of App Shortcuts and you want to let users explore all of them"
///    [Apple: wwdc2022-10170 20:19], which is a settings-shaped job.
/// 3. **Your Todos** — the counts, which describe the user's data rather than the app.
/// 4. **About** — a pushed screen (`AboutView`) with the build, feedback and the legal links.
/// 5. **Diagnostics** — debug and TestFlight builds only. See `DiagnosticsAvailability`.
///
/// macOS shows the same sections as tabs instead (`MacSettingsView`), without the Shortcuts
/// one: `ShortcutsLink` does not exist in the macOS SDK.
public struct SettingsView: View {
    public init() {}

    public var body: some View {
        OrganizeSnapshotReader { snapshot in
            SettingsForm(organize: snapshot)
        }
    }
}

// MARK: - Form

private struct SettingsForm: View {
    let organize: TodoOrganizeSnapshot?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            ManageSection(organize: organize)

            Section {
                ShortcutsLink()
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityIdentifier("shortcutsLink")
            } header: {
                Text(.copy("Siri & Shortcuts"))
            }

            StatisticsSection(organize: organize)

            Section {
                NavigationLink {
                    AboutView()
                } label: {
                    Label(.copy("About"), systemImage: "info.circle")
                }
                .accessibilityIdentifier("aboutLink")
            }

            if DiagnosticsAvailability.isEnabled {
                DiagnosticsSection()
            }
        }
        .navigationTitle(.copy("Settings"))
        .toolbar {
            // Nothing here is confirmed — settings apply as they change — so this is the
            // close seat, not the confirming one.
            ToolbarItem(placement: .cancellationAction) {
                // The standard close symbol rather than the word "Done": the HIG asks for
                // symbols in toolbars, and names Back and Close as the two that have to be
                // the standard ones.
                Button(role: .close) {
                    dismiss()
                } label: {
                    Label(.copy("Done"), systemImage: "xmark")
                        .labelStyle(.iconOnly)
                }
                .accessibilityIdentifier("settingsDoneButton")
            }
        }
    }
}
#endif

#if os(iOS) || os(visionOS) || os(macOS)

// MARK: - Manage

struct ManageSection: View {
    let organize: TodoOrganizeSnapshot?
    @Environment(\.settingsSectionShowsHeader) private var showsHeader

    var body: some View {
        Section {
            SettingsSubscreenLink(sheetMinHeight: 360) {
                ListManagementView()
            } label: {
                LabeledContent {
                    Text(verbatim: organize.map { "\($0.lists.count)" } ?? "")
                } label: {
                    Label(.copy("Lists"), systemImage: "folder")
                }
            }
            .accessibilityIdentifier("manageListsLink")

            SettingsSubscreenLink(sheetMinHeight: 360) {
                TagManagementView()
            } label: {
                LabeledContent {
                    Text(verbatim: organize.map { "\($0.tags.count)" } ?? "")
                } label: {
                    Label(.copy("Tags"), systemImage: "number")
                }
            }
            .accessibilityIdentifier("manageTagsLink")
        } header: {
            if showsHeader { Text(.copy("Manage")) }
        }
    }
}

// MARK: - Statistics

struct StatisticsSection: View {
    let organize: TodoOrganizeSnapshot?

    /// Statistics are read straight off the query: every field below is a scalar, which
    /// stays readable even for the deleted object a `@Query` result can hold for one frame.
    @Query private var todos: [TodoItem]
    @Environment(\.settingsSectionShowsHeader) private var showsHeader

    private var completed: Int { todos.count { $0.isCompleted } }
    private var favorites: Int { todos.count { $0.isFavorite } }

    var body: some View {
        Section {
            // Incomplete leads: it is the number that changes what you do next.
            StatisticFigures(
                incomplete: todos.count - completed,
                completed: completed,
                favorites: favorites
            )
            LabeledContent(.copy("Total")) { Text(todos.count, format: .number) }
            if let organize {
                LabeledContent(.copy("Uncategorized")) {
                    Text(organize.todoCount(inList: CategoryAppEntity.uncategorizedID), format: .number)
                }
            }
        } header: {
            if showsHeader { Text(.copy("Your Todos")) }
        }
    }
}

private struct StatisticFigures: View {
    let incomplete: Int
    let completed: Int
    let favorites: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes three columns wrap the labels mid-word, so stack them.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            StatisticFigure(value: incomplete, label: .copy("Incomplete"))
            StatisticFigure(value: completed, label: .copy("Completed"))
            StatisticFigure(value: favorites, label: .copy("Favorites"))
        }
    }
}

private struct StatisticFigure: View {
    let value: Int
    let label: LocalizedStringResource

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value, format: .number)
                .font(.largeTitle.weight(.semibold).monospacedDigit())
                .contentTransition(.numericText(value: Double(value)))
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Diagnostics

/// Developer-facing, so the copy is `Text(verbatim:)` throughout.
///
/// The audience is whoever is debugging this build, and `DiagnosticsAvailability` keeps the
/// section out of App Store builds entirely — putting it through the string catalogs would
/// be work with no reader.
struct DiagnosticsSection: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.settingsSectionShowsHeader) private var showsHeader

    /// The last action's outcome, so a tap that did something is distinguishable from one
    /// that silently didn't.
    @State private var lastAction: String?

    private var appGroupPath: String {
        SharedModelContainer.sharedContainerURL?.path(percentEncoded: false) ?? "unavailable"
    }

    private var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "—"
    }

    private var footer: String {
        lastAction ?? "Shown in debug and TestFlight builds only."
    }

    var body: some View {
        Section {
            SettingsSubscreenLink {
                QueryCallLogView()
            } label: {
                Text(verbatim: "Query Calls")
            }
            .accessibilityIdentifier("queryCallLogLink")

            Button {
                WidgetReloader.reloadAllWidgets()
                lastAction = "Asked WidgetKit and Control Center to reload"
            } label: {
                Text(verbatim: "Reload Widgets and Controls")
            }
            .settingsRowButtonStyle()

            Button {
                AppShortcutParameterUpdater.notifyEntitiesChanged()
                lastAction = "Asked the system to refetch App Shortcut parameters"
            } label: {
                Text(verbatim: "Refresh App Shortcut Parameters")
            }
            .settingsRowButtonStyle()

            Button {
                let service = TodoService.swiftDataBacked(container: modelContext.container)
                Task {
                    await service.indexAllForSpotlight()
                    lastAction = "Spotlight reindex finished — it skips when nothing changed"
                }
            } label: {
                Text(verbatim: "Reindex Spotlight")
            }
            .settingsRowButtonStyle()

            LabeledContent {
                Text(verbatim: bundleIdentifier)
                    .textSelection(.enabled)
            } label: {
                Text(verbatim: "Bundle ID")
            }

            LabeledContent {
                Text(verbatim: appGroupPath)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            } label: {
                Text(verbatim: "App Group")
            }
        } header: {
            if showsHeader { Text(verbatim: "Diagnostics") }
        } footer: {
            Text(verbatim: footer)
        }
    }
}

// MARK: - Preview

#if !os(macOS)
#Preview {
    NavigationStack {
        SettingsView()
    }
}
#endif
#endif
