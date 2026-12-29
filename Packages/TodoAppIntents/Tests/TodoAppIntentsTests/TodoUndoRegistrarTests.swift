// `UndoManager.undo()` raises when more than one group is open, so the registrar must leave
// the manager exactly as nested as it found it and the registered step must be reachable.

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

        let ids = items.map(\.id.uuidString)
        let snapshots = try ids.map { try service.snapshot(todoId: $0) }
        for id in ids {
            try service.delete(todoId: id)
        }
        TodoUndoRegistrar.registerRestore(snapshots, undoManager: undoManager, service: service)
        #expect(try repo.fetchAll().isEmpty)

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

        _ = try service.setCompletion(todoId: item.id.uuidString, isCompleted: true)
        TodoUndoRegistrar.registerCompletionChange(
            todoId: item.id.uuidString,
            previousValue: false,
            undoManager: undoManager,
            service: service
        )

        undoManager.undo()

        #expect(try repo.fetch(by: item.id)?.isCompleted == false)
    }

    @Test("registering inside a group the caller opened leaves that group for the caller to close")
    func registrationKeepsNestingLevel() throws {
        let item = TodoItem(title: "task")
        let (service, repo) = makeService(seed: [item])
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false

        let id = item.id
        let snapshot = try service.snapshot(todoId: id.uuidString)
        try service.delete(todoId: id.uuidString)
        undoManager.beginUndoGrouping()
        TodoUndoRegistrar.registerRestore([snapshot], undoManager: undoManager, service: service)
        #expect(undoManager.groupingLevel == 1)
        undoManager.endUndoGrouping()

        undoManager.undo()

        #expect(try repo.fetchAll().map(\.id) == [id])
    }
}
