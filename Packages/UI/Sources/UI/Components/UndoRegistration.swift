// Connects the window's undo manager to the service the intents run through.

import SwiftUI
import TodoAppIntents

extension View {
    /// Registers undo for what intents change in the window this view fills. Apply it to the
    /// root view of each window.
    public func registersUndo(with service: TodoService) -> some View {
        modifier(UndoRegistration(service: service))
    }
}

private struct UndoRegistration: ViewModifier {
    let service: TodoService

    @Environment(\.undoManager) private var undoManager
    // Only macOS tells the key window apart with `appearsActive`; elsewhere it is always true.
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.scenePhase) private var scenePhase

    private var undoManagerInFront: UndoManager? {
        appearsActive && scenePhase != .background ? undoManager : nil
    }

    func body(content: Content) -> some View {
        content.onChange(of: undoManagerInFront.map(ObjectIdentifier.init), initial: true) {
            guard let undoManagerInFront else { return }
            service.undoManager = undoManagerInFront
        }
    }
}
