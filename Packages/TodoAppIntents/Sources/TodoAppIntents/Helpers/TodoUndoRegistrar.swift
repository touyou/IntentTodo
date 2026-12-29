// Undo registration for every `UndoableIntent`, in one place: there are three delete
// intents (confirming, non-confirming, bulk) and duplicating the registration invites
// fixing only one of them.

import AppIntents
import Domain
import Foundation

/// Registers undo handlers for todo mutations performed by `UndoableIntent`s.
///
/// `undoManager` is provided by the surface that ran the intent; callers that do not have
/// one (a widget `Button(intent:)`, for instance) leave it `nil` and every registration
/// becomes a no-op. That is expected, not a failure.
enum TodoUndoRegistrar {
    /// Registers undo for a delete. `snapshots` must have been taken *before* deleting.
    ///
    /// `UndoManager.registerUndo(withTarget:handler:)` isolates the handler to the main
    /// actor, so `TodoService` can be called directly without hopping through a task.
    @MainActor
    static func registerRestore(
        _ snapshots: [TodoItemSnapshot],
        undoManager given: @autoclosure () -> UndoManager?,
        service: TodoService
    ) {
        guard let undoManager = UndoTrace.manager(given()) else { return }
        closeGroupsOpenedByReading(undoManager)
        guard !snapshots.isEmpty else { return }
        undoManager.registerUndo(withTarget: service) { service in
            for snapshot in snapshots {
                // One failure must not stop the rest: throwing mid-undo would leave a
                // partially restored state with nothing to explain it.
                _ = try? service.restore(snapshot)
            }
        }
        undoManager.setActionName(
            String(localized: "Delete ^[\(snapshots.count) Todo](inflect: true)")
        )
        UndoTrace.log("registered restore", undoManager)
    }

    /// Registers undo for a completion change.
    ///
    /// Undo restores the *previous value* with `setCompletion` rather than toggling back:
    /// if anything else changed the state meanwhile (Siri, a widget, a CloudKit merge from
    /// another device), a toggle would land on the wrong value.
    @MainActor
    static func registerCompletionChange(
        todoId: String,
        previousValue: Bool,
        undoManager given: @autoclosure () -> UndoManager?,
        service: TodoService
    ) {
        guard let undoManager = UndoTrace.manager(given()) else { return }
        closeGroupsOpenedByReading(undoManager)
        undoManager.registerUndo(withTarget: service) { service in
            _ = try? service.setCompletion(todoId: todoId, isCompleted: previousValue)
        }
        undoManager.setActionName(
            previousValue
                ? String(localized: "Mark Todo Incomplete")
                : String(localized: "Complete Todo")
        )
        UndoTrace.log("registered completion", undoManager)
    }

    /// Each read of `UndoableIntent.undoManager` opens an undo group that App Intents never ends
    /// (measured on iOS 27.3), and `UndoManager.undo()` raises while more than one is open.
    ///
    /// The outermost group stays: it is the one `groupsByEvent` opens, and the run loop raises
    /// if it is already gone. If an OS starts ending its own group, this has to go.
    @MainActor
    private static func closeGroupsOpenedByReading(_ undoManager: UndoManager) {
        switch UndoTrace.form {
        case "none", "window":
            break
        case "after":
            Task { @MainActor in
                UndoTrace.log("closing later", undoManager)
                while undoManager.groupingLevel > 0 {
                    undoManager.endUndoGrouping()
                }
            }
        default:
            while undoManager.groupingLevel > 1 {
                undoManager.endUndoGrouping()
            }
        }
    }
}
