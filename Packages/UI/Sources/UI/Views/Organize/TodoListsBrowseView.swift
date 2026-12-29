// Browsing by list: a screen pushed from the todo list, or the Mac's sidebar.
//
// Deliberately separate from `ListManagementView`: **this picks what you are looking at,
// that one edits what exists.** Renaming a list is a settings-shaped job you do rarely;
// switching to a list is part of reading your todos. Folding both into one screen made the
// destructive actions sit in the path of ordinary browsing.

#if os(iOS) || os(visionOS) || os(macOS)
import SwiftData
import SwiftUI
import TodoAppIntents

#if os(macOS)
/// The Mac's leading column: the lists, always in view next to the todos of the picked one.
struct TodoListsSidebar: View {
    @Binding var selection: TodoListFilter
    @Binding var columnVisibility: NavigationSplitViewVisibility
    let snapshot: TodoOrganizeSnapshot?

    /// Whether the picked list still has a row. `true` until the first read.
    private var selectionHasRow: Bool {
        guard let snapshot else { return true }
        switch selection {
        case .all: return true
        case .uncategorized: return snapshot.offersUncategorized
        case .list(let id): return snapshot.lists.contains { $0.id == id }
        }
    }

    var body: some View {
        List(selection: $selection) {
            ListDestinationSections(snapshot: snapshot) { destination in
                ListSidebarRow(destination: destination)
                    .tag(destination.filter)
            }
            if let snapshot, snapshot.lists.isEmpty {
                Text(.copy("Create a list in Settings, then file todos under it."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .selectionDisabled()
            }
        }
        // A list deleted or merged elsewhere would leave an empty todo list with nothing
        // picked in the sidebar to explain it.
        .onChange(of: selectionHasRow) { _, hasRow in
            if !hasRow { selection = .all }
        }
        .accessibilityIdentifier("listsSidebar")
        // The system's own toggle sits at the *trailing* edge of the sidebar's toolbar
        // section, so it jumps across the window every time the sidebar collapses. Ours is
        // the section's first item, right after the window controls, and stays put.
        // (`.navigation` would land it in the next section, which does move.)
        .toolbar(removing: .sidebarToggle)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    let isHidden = columnVisibility == .doubleColumn || columnVisibility == .detailOnly
                    columnVisibility = isHidden ? .all : .doubleColumn
                } label: {
                    Image(systemName: "sidebar.leading")
                }
                .help(.copy("Show or hide the sidebar"))
                .accessibilityIdentifier("sidebarToggleButton")
                .accessibilityLabel(.copy("Show or hide the sidebar"))
            }
        }
    }
}

private struct ListSidebarRow: View {
    let destination: ListDestination

    var body: some View {
        Label {
            destination.title
        } icon: {
            ListSidebarIcon(systemImage: destination.systemImage, tint: destination.tint)
        }
        .badge(destination.count)
        // The whole row takes the drop, not only the icon and the name.
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        // A dragged todo held over the row is waiting to be dropped, not picking the list.
        .springLoadingBehavior(.disabled)
        .modifier(TodoDropTarget(destination: destination))
    }
}

/// Its own view so that `backgroundProminence` is read inside the row, where it reports the
/// row's own background.
private struct ListSidebarIcon: View {
    let systemImage: String
    let tint: Color
    @Environment(\.backgroundProminence) private var backgroundProminence

    var body: some View {
        // A strongly filled selection would swallow the tint.
        Image(systemName: systemImage)
            .foregroundStyle(backgroundProminence == .increased ? .white : tint)
    }
}
#else
/// Picks the list the todo list is narrowed to, and takes todos dropped on a list.
struct TodoListsBrowseView: View {
    @Binding var selection: TodoListFilter

    var body: some View {
        OrganizeSnapshotReader { snapshot in
            TodoListsBrowseContent(selection: $selection, snapshot: snapshot)
        }
    }
}

// MARK: - Content

private struct TodoListsBrowseContent: View {
    @Binding var selection: TodoListFilter
    let snapshot: TodoOrganizeSnapshot?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ListDestinationSections(snapshot: snapshot) { destination in
                ListDestinationRow(
                    destination: destination,
                    isSelected: selection == destination.filter,
                    onPick: pick
                )
            }
        }
        .accessibilityIdentifier("listsBrowseView")
        .navigationTitle(.copy("Lists"))
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if snapshot?.lists.isEmpty ?? true {
                ContentUnavailableView {
                    Label(.copy("No Lists"), systemImage: "folder")
                } description: {
                    Text(.copy("Create a list in Settings, then file todos under it."))
                }
                // Behind the two fixed rows there is still a usable screen, so the empty
                // state only covers the area the lists would have filled.
                .background(.background)
            }
        }
    }

    /// Picking a destination narrows the list and returns, so the result is visible
    /// immediately rather than behind a Done button.
    private func pick(_ filter: TodoListFilter) {
        selection = filter
        dismiss()
    }
}

// MARK: - Row

/// One destination: tapping browses it, dropping a todo files the todo under it.
private struct ListDestinationRow: View {
    let destination: ListDestination
    let isSelected: Bool
    let onPick: (TodoListFilter) -> Void

    var body: some View {
        Button {
            onPick(destination.filter)
        } label: {
            LabeledContent {
                HStack(spacing: 8) {
                    Text(destination.count, format: .number)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.footnote.bold())
                            .foregroundStyle(.tint)
                    }
                }
            } label: {
                Label {
                    destination.title
                } icon: {
                    Image(systemName: destination.systemImage)
                        .foregroundStyle(destination.tint)
                }
            }
        }
        .buttonStyle(.plain)
        // A dragged todo held over the row is waiting to be dropped, not picking the list.
        .springLoadingBehavior(.disabled)
        .modifier(TodoDropTarget(destination: destination))
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        TodoListsBrowseView(selection: .constant(.all))
    }
}
#endif

// MARK: - Destinations

/// One thing the todo list can be narrowed to.
private struct ListDestination {
    let filter: TodoListFilter
    let title: Text
    let systemImage: String
    let tint: Color
    let count: Int
}

private extension TodoOrganizeSnapshot {
    /// The unfiled row stays at zero while there are lists, because dropping a todo on it is
    /// how a drag takes one out of its list.
    var offersUncategorized: Bool {
        todoCount(inList: CategoryAppEntity.uncategorizedID) > 0 || !lists.isEmpty
    }
}

/// All todos, the unfiled ones, then the person's own lists.
private struct ListDestinationSections<Row: View>: View {
    let snapshot: TodoOrganizeSnapshot?
    @ViewBuilder let row: (ListDestination) -> Row

    private var lists: [CategoryAppEntity] { snapshot?.lists ?? [] }

    private var totalCount: Int {
        snapshot?.todoIDsByListID.values.reduce(0) { $0 + $1.count } ?? 0
    }

    var body: some View {
        Section {
            row(ListDestination(
                filter: .all,
                title: Text(.copy("All Todos")),
                systemImage: "tray.full",
                tint: .accentColor,
                count: totalCount
            ))
            if let snapshot, snapshot.offersUncategorized {
                row(ListDestination(
                    filter: .uncategorized,
                    title: Text(.copy("Uncategorized")),
                    systemImage: "tray",
                    tint: .gray,
                    count: snapshot.todoCount(inList: CategoryAppEntity.uncategorizedID)
                ))
            }
        }

        if !lists.isEmpty {
            Section {
                ForEach(lists, id: \.id) { list in
                    row(ListDestination(
                        filter: .list(id: list.id),
                        title: Text(list.name),
                        systemImage: "folder.fill",
                        tint: list.colorHex.flatMap(Color.init(hex:)) ?? .gray,
                        count: snapshot?.todoCount(inList: list.id) ?? 0
                    ))
                }
            } header: {
                Text(.copy("My Lists"))
            }
        }
    }
}

// MARK: - Dropping

/// Files the todos dropped on a destination's row under its list.
private struct TodoDropTarget: ViewModifier {
    let destination: ListDestination

    @Environment(\.modelContext) private var modelContext
    @State private var isDropTargeted = false
    /// The todos last dragged over this row.
    ///
    /// Remembered because the session only offers the ids of the *ongoing* drag, which can be
    /// over by the time the drop's action runs.
    @State private var draggedTodoIDs: [TodoAppEntity.ID] = []

    func body(content: Content) -> some View {
        content
        // `String` only because the todo offers its title as text. Which todo it is comes
        // from the session, which knows it for drags that started in this app.
        .dropDestination(for: String.self, isEnabled: destination.filter.filingListID != nil) { _, _ in
            file(todoIDs: draggedTodoIDs)
            draggedTodoIDs = []
        }
        // Text dragged in from another app carries no todo id, so it is turned away. A todo is
        // taken as a copy, the one operation every drag allows: UIKit turns a move the drag
        // does not allow into a cancel, and the row it came from has nothing to remove.
        .dropConfiguration { session in
            DropConfiguration(operation: session.localSession == nil ? .forbidden : .copy)
        }
        .onDropSessionUpdated { session in
            switch session.phase {
            case .entering:
                draggedTodoIDs = todoIDs(in: session)
                isDropTargeted = !draggedTodoIDs.isEmpty
            case .active:
                // Written only when it changes, so holding still does not redraw the row.
                let ids = todoIDs(in: session)
                if !ids.isEmpty, ids != draggedTodoIDs { draggedTodoIDs = ids }
                if isDropTargeted == draggedTodoIDs.isEmpty { isDropTargeted.toggle() }
            case .exiting:
                draggedTodoIDs = []
                isDropTargeted = false
            default:
                // The ids stay: the action may still be waiting for the transfer.
                isDropTargeted = false
            }
        }
        .listRowBackground(isDropTargeted ? destination.tint.opacity(0.2) : nil)
    }

    private func todoIDs(in session: DropSession) -> [TodoAppEntity.ID] {
        guard destination.filter.filingListID != nil else { return [] }
        return session.localSession?.draggedItemIDs(for: TodoAppEntity.ID.self) ?? []
    }

    /// A drop can't be a `Button(intent:)`, so it calls the `TodoService` the intents run
    /// and donates the equivalent intent.
    private func file(todoIDs: [TodoAppEntity.ID]) {
        guard let listID = destination.filter.filingListID else { return }
        let service = TodoService.swiftDataBacked(container: modelContext.container)
        // One at a time, so a todo that fails to save does not hide the ones already moved.
        for id in todoIDs {
            let moved = (try? service.move(todoIDs: [id], toListID: listID)) ?? []
            moved.forEach(UIActionDonation.fileTodo)
        }
    }
}
#endif
