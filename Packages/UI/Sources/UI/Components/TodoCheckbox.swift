import SwiftUI
import AppIntents
import TodoAppIntents

/// A checkbox component that toggles todo completion via App Intent.
///
/// Usage:
/// ```swift
/// TodoCheckbox(todo: entity)
/// ```
public struct TodoCheckbox: View {
    // MARK: - Properties

    private let todo: TodoAppEntity

    // MARK: - Initialization

    /// Creates a checkbox for the given todo.
    /// - Parameter todo: The todo entity to display and toggle.
    public init(todo: TodoAppEntity) {
        self.todo = todo
    }

    // MARK: - Body

    public var body: some View {
        Button(intent: ToggleTodoCompletionIntent(todo: todo)) {
            Image(systemName: todo.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(todo.isCompleted ? .green : .secondary)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        // Keyed by id as well: the detail column reuses this view when another todo is
        // selected, and switching to a completed todo is not a completion.
        .sensoryFeedback(trigger: CompletionState(id: todo.id, isCompleted: todo.isCompleted)) { old, new in
            old.id == new.id && !old.isCompleted && new.isCompleted ? .success : nil
        }
        .accessibilityIdentifier("checkbox_\(todo.id)")
        .accessibilityLabel(todo.isCompleted ? .copy("Mark as incomplete") : .copy("Mark as complete"))
    }
}

private struct CompletionState: Equatable {
    let id: String
    let isCompleted: Bool
}

// MARK: - Preview

#Preview("Incomplete") {
    TodoCheckbox(
        todo: TodoAppEntity(
            id: UUID().uuidString,
            title: "Test Todo",
            isCompleted: false
        )
    )
}

#Preview("Completed") {
    TodoCheckbox(
        todo: TodoAppEntity(
            id: UUID().uuidString,
            title: "Test Todo",
            isCompleted: true
        )
    )
}
