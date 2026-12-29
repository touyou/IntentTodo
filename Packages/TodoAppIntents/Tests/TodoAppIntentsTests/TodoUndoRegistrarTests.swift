// What undo restores, and that it is registered on the service's undo manager.

import Domain
import Foundation
import Repository
import Testing
@testable import TodoAppIntents

@Suite("TodoUndoRegistrar")
@MainActor
struct TodoUndoRegistrarTests {
    private func makeService(seed: [TodoItem]) -> (TodoService, MockTodoRepository) {
        let repo = MockTodoRepository(initialTodos: seed)
        return (TodoService(repository: repo), repo)
    }

    @Test("undo after a delete brings the todos back under the same ids")
    func undoRestoresDeletedTodos() throws {
        let items = [TodoItem(title: "one"), TodoItem(title: "two")]
        let (service, repo) = makeService(seed: items)
        let undoManager = UndoManager()
        service.undoManager = undoManager

        let ids = items.map(\.id.uuidString)
        let snapshots = try ids.map { try service.snapshot(todoId: $0) }
        for id in ids {
            try service.delete(todoId: id)
        }
        TodoUndoRegistrar.registerRestore(snapshots, service: service)
        #expect(try repo.fetchAll().isEmpty)
        #expect(!undoManager.undoActionName.isEmpty)

        undoManager.undo()

        let restoredIDs = try repo.fetchAll().map(\.id)
        #expect(Set(restoredIDs) == Set(ids.compactMap(UUID.init(uuidString:))))
        #expect(!undoManager.canUndo)
    }

    @Test("undo after completing a todo restores the previous value")
    func undoRestoresCompletion() throws {
        let item = TodoItem(title: "task")
        let (service, repo) = makeService(seed: [item])
        let undoManager = UndoManager()
        service.undoManager = undoManager

        _ = try service.setCompletion(todoId: item.id.uuidString, isCompleted: true)
        TodoUndoRegistrar.registerCompletionChange(
            todoId: item.id.uuidString,
            previousValue: false,
            service: service
        )

        undoManager.undo()

        #expect(try repo.fetch(by: item.id)?.isCompleted == false)
    }

    @Test("deleting nothing leaves nothing to undo")
    func registersNothingWithoutSnapshots() {
        let (service, _) = makeService(seed: [])
        let undoManager = UndoManager()
        service.undoManager = undoManager

        TodoUndoRegistrar.registerRestore([], service: service)

        #expect(!undoManager.canUndo)
    }
}
