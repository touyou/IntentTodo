// Browsing by list, from the todo list itself.
//
// Deliberately separate from `ListManagementView`: **this screen picks what you are looking
// at, that one edits what exists.** Renaming a list is a settings-shaped job you do rarely;
// switching to a list is part of reading your todos. Folding both into one screen made the
// destructive actions sit in the path of ordinary browsing.

#if os(iOS) || os(visionOS) || os(macOS)
import os.log
import SwiftData
import SwiftUI
import TodoAppIntents

private let logger = Logger(subsystem: "dev.touyou.IntentTodo", category: "ListDrop")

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

    private var lists: [CategoryAppEntity] { snapshot?.lists ?? [] }

    /// Todos in no list at all. The row stays at zero while there are lists, because dropping
    /// a todo on it is how a drag takes one out of its list.
    private var uncategorizedCount: Int {
        snapshot?.todoCount(inList: CategoryAppEntity.uncategorizedID) ?? 0
    }

    private var totalCount: Int {
        snapshot?.todoIDsByListID.values.reduce(0) { $0 + $1.count } ?? 0
    }

    var body: some View {
        List {
            Section {
                ListDestinationRow(
                    filter: .all,
                    title: Text(.copy("All Todos")),
                    systemImage: "tray.full",
                    tint: .accentColor,
                    count: totalCount,
                    isSelected: selection == .all,
                    onPick: pick
                )
                if uncategorizedCount > 0 || !lists.isEmpty {
                    ListDestinationRow(
                        filter: .uncategorized,
                        title: Text(.copy("Uncategorized")),
                        systemImage: "tray",
                        tint: .gray,
                        count: uncategorizedCount,
                        isSelected: selection == .uncategorized,
                        onPick: pick
                    )
                }
            }

            if !lists.isEmpty {
                Section {
                    ForEach(lists, id: \.id) { list in
                        ListDestinationRow(
                            filter: .list(id: list.id),
                            title: Text(list.name),
                            systemImage: "folder.fill",
                            tint: list.colorHex.flatMap(Color.init(hex:)) ?? .gray,
                            count: snapshot?.todoCount(inList: list.id) ?? 0,
                            isSelected: selection == .list(id: list.id),
                            onPick: pick
                        )
                    }
                } header: {
                    Text(.copy("My Lists"))
                }
            }
        }
        .accessibilityIdentifier("listsBrowseView")
        .navigationTitle(.copy("Lists"))
        #if os(iOS) || os(visionOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .overlay {
            if lists.isEmpty {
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
    let filter: TodoListFilter
    let title: Text
    let systemImage: String
    let tint: Color
    let count: Int
    let isSelected: Bool
    let onPick: (TodoListFilter) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var isDropTargeted = false
    /// The todos last dragged over this row.
    ///
    /// Remembered because the session only offers the ids of the *ongoing* drag, which can be
    /// over by the time the drop's action runs.
    @State private var draggedTodoIDs: [TodoAppEntity.ID] = []

    var body: some View {
        Button {
            onPick(filter)
        } label: {
            LabeledContent {
                HStack(spacing: 8) {
                    Text(count, format: .number)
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
                    title
                } icon: {
                    Image(systemName: systemImage)
                        .foregroundStyle(tint)
                }
            }
        }
        .buttonStyle(.plain)
        // A dragged todo held over the row is waiting to be dropped, not picking the list.
        .springLoadingBehavior(.disabled)
        // `String` only because the todo offers its title as text. Which todo it is comes
        // from the session, which knows it for drags that started in this app.
        .dropDestination(for: String.self, isEnabled: filter.filingListID != nil) { texts, _ in
            logger.debug("Drop on a list: \(draggedTodoIDs.count) todo(s), \(texts.count) text(s)")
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
                let operations = session.suggestedOperations
                logger.debug("""
                Drag entered a list: \(draggedTodoIDs.count) todo(s), \(session.itemsCount) item(s), \
                local \(session.localSession != nil), \
                copy \(operations.contains(.copy)), move \(operations.contains(.move))
                """)
            case .active:
                // Written only when it changes, so holding still does not redraw the row.
                let ids = todoIDs(in: session)
                if !ids.isEmpty, ids != draggedTodoIDs { draggedTodoIDs = ids }
                if isDropTargeted == draggedTodoIDs.isEmpty { isDropTargeted.toggle() }
            case .exiting:
                draggedTodoIDs = []
                isDropTargeted = false
            case .ended(let operation):
                // The ids stay: the action may still be waiting for the transfer.
                logger.debug("""
                Drag ended on a list: \(String(describing: operation), privacy: .public), \
                \(draggedTodoIDs.count) todo(s), local \(session.localSession != nil)
                """)
                isDropTargeted = false
            default:
                isDropTargeted = false
            }
        }
        .listRowBackground(isDropTargeted ? tint.opacity(0.2) : nil)
    }

    private func todoIDs(in session: DropSession) -> [TodoAppEntity.ID] {
        guard filter.filingListID != nil else { return [] }
        return session.localSession?.draggedItemIDs(for: TodoAppEntity.ID.self) ?? []
    }

    /// A drop can't be a `Button(intent:)`, so it calls the `TodoService` the intents run
    /// and donates the equivalent intent.
    private func file(todoIDs: [TodoAppEntity.ID]) {
        guard let listID = filter.filingListID else { return }
        let service = TodoService.swiftDataBacked(container: modelContext.container)
        // One at a time, so a todo that fails to save does not hide the ones already moved.
        for id in todoIDs {
            let moved = (try? service.move(todoIDs: [id], toListID: listID)) ?? []
            moved.forEach(UIActionDonation.fileTodo)
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        TodoListsBrowseView(selection: .constant(.all))
    }
}
#endif
