// A write whose save failed was reported as failed, so it must neither reach the store with
// the next save nor stay visible on the model. The store is read through a second context:
// the repository's own context would also show changes that were never written.

import Domain
import Foundation
import SwiftData
import Testing
@testable import Repository

@Suite("SwiftDataTodoRepository after a failed save")
@MainActor
struct FailedSaveTests {
    private struct SaveFailure: Error {}

    private let container: ModelContainer
    private let repository: SwiftDataTodoRepository

    /// Held for the whole test: a model does not keep its context alive, and reading a
    /// relationship after the context is gone traps.
    private let reader: ModelContext

    init() throws {
        container = try SharedModelContainer.createInMemoryContainer()
        reader = ModelContext(container)
        repository = SwiftDataTodoRepository(modelContext: ModelContext(container))
    }

    /// Runs `write` with a save that fails, then lets a later, unrelated save succeed.
    ///
    /// The stand-in processes pending changes before throwing, so that a delete has cascaded
    /// by then, which is the state `rollback()` has trouble with.
    private func failSave(of write: () throws -> Void) throws {
        repository.writeChanges = { context in
            context.processPendingChanges()
            throw SaveFailure()
        }
        #expect(throws: SaveFailure.self) { try write() }

        repository.writeChanges = { try $0.save() }
        try repository.create(TodoItem(title: "next"))
    }

    private func storedTodos() throws -> [TodoItem] {
        try reader.fetch(FetchDescriptor<TodoItem>(sortBy: [SortDescriptor(\.title)]))
    }

    @Test("a todo that failed to be created is not written by the next save")
    func createIsDropped() throws {
        try failSave { try repository.create(TodoItem(title: "failed")) }

        #expect(try storedTodos().map(\.title) == ["next"])
    }

    /// The model has to revert too: `setCompletion` skips a value the todo already holds, so
    /// a leftover change would turn the retry into a no-op that reports success.
    @Test("an edit that failed to save is reverted and not written by the next save")
    func updateIsReverted() throws {
        let todo = TodoItem(title: "before")
        try repository.create(todo)

        try failSave {
            todo.title = "failed"
            todo.isCompleted = true
            try repository.update(todo)
        }

        #expect(todo.title == "before")
        #expect(!todo.isCompleted)
        #expect(try storedTodos().map(\.title) == ["before", "next"])
        #expect(try storedTodos().allSatisfy { !$0.isCompleted })
    }

    @Test("a todo that failed to be deleted stays, with its attachments and sub-tasks")
    func todoDeleteIsReverted() throws {
        let todo = TodoItem(title: "kept")
        todo.attachments = [TodoAttachment(filename: "photo.png", data: Data([1]))]
        todo.subTasks = [SubTask(title: "step")]
        try repository.create(todo)

        try failSave { try repository.delete(todo) }

        #expect(try repository.fetch(by: todo.id)?.subTasks?.map(\.title) == ["step"])
        let stored = try #require(try storedTodos().first)
        #expect(stored.title == "kept")
        #expect(stored.attachments?.map(\.filename) == ["photo.png"])
        #expect(stored.subTasks?.map(\.title) == ["step"])
    }

    @Test("a list that failed to be deleted stays, with its sections and todos")
    func categoryDeleteIsReverted() throws {
        let category = Domain.Category(name: "Work")
        try repository.create(category)
        let section = TodoSection(name: "Today")
        try repository.createSection(section, in: category)
        let todo = TodoItem(title: "filed")
        todo.category = category
        todo.section = section
        try repository.create(todo)

        try failSave { try repository.delete(category) }

        #expect(todo.category?.name == "Work")
        let stored = try #require(try storedTodos().first)
        #expect(stored.title == "filed")
        #expect(stored.category?.name == "Work")
        #expect(stored.section?.name == "Today")
    }

    @Test("deleting still removes the attachments, sub-tasks and sections below")
    func deletesStillCascade() throws {
        let category = Domain.Category(name: "Work")
        try repository.create(category)
        try repository.createSection(TodoSection(name: "Today"), in: category)
        let todo = TodoItem(title: "done with")
        todo.attachments = [TodoAttachment(filename: "photo.png", data: Data([1]))]
        todo.subTasks = [SubTask(title: "step")]
        try repository.create(todo)

        try repository.delete(todo)
        try repository.delete(category)

        #expect(try reader.fetchCount(FetchDescriptor<TodoItem>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<TodoAttachment>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<SubTask>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<Domain.Category>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<TodoSection>()) == 0)
    }
}
