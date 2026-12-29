// What undo restores, and that registering ends with a manager that can undo: `undo()` raises
// while more than one group is open, and App Intents leaves its own open.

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

    @Test("groups the system leaves open are closed, one undo step per registration")
    func closesGroupsLeftOpen() async throws {
        let items = [TodoItem(title: "one"), TodoItem(title: "two")]
        let ids = items.map(\.id)
        let (service, repo) = makeService(seed: items)
        let undoManager = UndoManager()

        for id in ids {
            undoManager.beginUndoGrouping()
            undoManager.beginUndoGrouping()
            let snapshot = try service.snapshot(todoId: id.uuidString)
            try service.delete(todoId: id.uuidString)
            TodoUndoRegistrar.registerRestore([snapshot], undoManager: undoManager, service: service)
            try #require(undoManager.groupingLevel == 1)
            try await waitForEventToEnd(undoManager)
        }

        undoManager.undo()
        #expect(try repo.fetchAll().map(\.id) == [ids[1]])

        undoManager.undo()
        let restoredIDs = try repo.fetchAll().map(\.id)
        #expect(Set(restoredIDs) == Set(ids))
    }

    @Test("deleting nothing still closes the groups the system leaves open")
    func closesGroupsWithoutSnapshots() {
        let (service, _) = makeService(seed: [])
        let undoManager = UndoManager()

        undoManager.beginUndoGrouping()
        TodoUndoRegistrar.registerRestore([], undoManager: undoManager, service: service)

        #expect(undoManager.groupingLevel == 1)
    }

    /// Suspends until the run loop has ended the group `groupsByEvent` opened. Running the loop
    /// from inside the test would return at once, without reaching the point that ends it.
    private func waitForEventToEnd(_ undoManager: UndoManager) async throws {
        for _ in 0..<100 where undoManager.groupingLevel > 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(undoManager.groupingLevel == 0)
    }
}
