import Domain
import Foundation
import SwiftData

/// A SwiftData implementation of TodoRepositoryProtocol.
///
/// This implementation persists todo items using SwiftData and supports
/// CloudKit synchronization when configured appropriately.
@MainActor
public final class SwiftDataTodoRepository: TodoRepositoryProtocol {
    // MARK: - Properties

    private let modelContext: ModelContext

    /// Replaced in tests, because SwiftData offers no way to make a save fail on demand.
    var writeChanges: (ModelContext) throws -> Void = { try $0.save() }

    // MARK: - Initialization

    /// Creates a new SwiftData repository with the given model context.
    /// - Parameter modelContext: The SwiftData model context to use for persistence.
    public init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    // MARK: - Save

    /// Saves, or drops the change that could not be saved.
    ///
    /// A failed save leaves its changes pending, so the next save — autosave included — would
    /// write something the person was told had failed. `rollback()` discards everything
    /// pending in the context, which is only this write: callers mutate and save in one
    /// synchronous main-actor call.
    private func save() throws {
        do {
            try writeChanges(modelContext)
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    // MARK: - Create

    public func create(_ todo: TodoItem) throws {
        modelContext.insert(todo)
        try save()
    }

    public func createSection(_ section: TodoSection, in category: Domain.Category) throws {
        modelContext.insert(section)
        section.category = category
        try save()
    }

    public func create(_ category: Domain.Category) throws {
        modelContext.insert(category)
        try save()
    }

    // MARK: - Read

    public func fetchAll() throws -> [TodoItem] {
        let descriptor = FetchDescriptor<TodoItem>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return try modelContext.fetch(descriptor)
    }

    public func fetch(by id: UUID) throws -> TodoItem? {
        let predicate = #Predicate<TodoItem> { todo in
            todo.id == id
        }
        let descriptor = FetchDescriptor<TodoItem>(predicate: predicate)
        return try modelContext.fetch(descriptor).first
    }

    public func fetchMostUrgentIncomplete() throws -> TodoItem? {
        var descriptor = FetchDescriptor<TodoItem>(
            predicate: #Predicate { !$0.isCompleted && $0.dueDate != nil },
            sortBy: [SortDescriptor(\TodoItem.dueDate, order: .forward)]
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    public func fetchCategory(by id: UUID) throws -> Domain.Category? {
        let predicate = #Predicate<Domain.Category> { category in
            category.id == id
        }
        var descriptor = FetchDescriptor<Domain.Category>(predicate: predicate)
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    public func fetchCategories() throws -> [Domain.Category] {
        let descriptor = FetchDescriptor<Domain.Category>(
            sortBy: [SortDescriptor(\.name, order: .forward)]
        )
        return try modelContext.fetch(descriptor)
    }

    public func fetchSection(by id: UUID) throws -> TodoSection? {
        let predicate = #Predicate<TodoSection> { section in
            section.id == id
        }
        var descriptor = FetchDescriptor<TodoSection>(predicate: predicate)
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    public func fetchSections() throws -> [TodoSection] {
        // Sorting by the related category's name inside the fetch would need a
        // to-one key path through an optional relationship, which SwiftData rejects
        // in a SortDescriptor — so the store sorts by position and the grouping is
        // applied in memory.
        let descriptor = FetchDescriptor<TodoSection>(
            sortBy: [SortDescriptor(\.sortIndex, order: .forward)]
        )
        return try modelContext.fetch(descriptor)
            .sorted { ($0.category?.name ?? "", $0.sortIndex) < ($1.category?.name ?? "", $1.sortIndex) }
    }

    public func incompleteCount() throws -> Int {
        // fetchCount counts at the store level without materializing TodoItem
        // instances into memory (Apple: "without the overhead of fetching the
        // models themselves").
        let descriptor = FetchDescriptor<TodoItem>(
            predicate: #Predicate { !$0.isCompleted }
        )
        return try modelContext.fetchCount(descriptor)
    }

    // MARK: - Update

    public func update(_ todo: TodoItem) throws {
        // SwiftData automatically tracks changes to managed objects.
        // We just need to ensure the object is in the context and save.
        guard modelContext.model(for: todo.persistentModelID) is TodoItem else {
            throw RepositoryError.notFound(id: todo.id)
        }
        try save()
    }

    public func update(_ category: Domain.Category) throws {
        guard modelContext.model(for: category.persistentModelID) is Domain.Category else {
            throw RepositoryError.notFound(id: category.id)
        }
        try save()
    }

    // MARK: - Delete

    public func deleteAttachments(_ attachments: [TodoAttachment]) throws {
        for attachment in attachments {
            modelContext.delete(attachment)
        }
        try save()
    }

    // Both deletes remove the cascaded rows by hand first: rolling back a delete that
    // cascaded traps inside SwiftData. [Apple: forums/thread/820173]

    public func delete(_ todo: TodoItem) throws {
        for attachment in todo.attachments ?? [] {
            modelContext.delete(attachment)
        }
        for subTask in todo.subTasks ?? [] {
            modelContext.delete(subTask)
        }
        modelContext.delete(todo)
        try save()
    }

    public func delete(_ category: Domain.Category) throws {
        for section in category.sections ?? [] {
            modelContext.delete(section)
        }
        modelContext.delete(category)
        try save()
    }

    public func delete(by id: UUID) throws {
        guard let todo = try fetch(by: id) else {
            throw RepositoryError.notFound(id: id)
        }
        try delete(todo)
    }

    // MARK: - Optimized Convenience Methods

    public func fetchIncomplete() throws -> [TodoItem] {
        let predicate = #Predicate<TodoItem> { todo in
            !todo.isCompleted
        }
        let descriptor = FetchDescriptor<TodoItem>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return try modelContext.fetch(descriptor)
    }

    public func fetchCompleted() throws -> [TodoItem] {
        let predicate = #Predicate<TodoItem> { todo in
            todo.isCompleted
        }
        let descriptor = FetchDescriptor<TodoItem>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return try modelContext.fetch(descriptor)
    }

    public func fetchFavorites() throws -> [TodoItem] {
        let predicate = #Predicate<TodoItem> { todo in
            todo.isFavorite
        }
        let descriptor = FetchDescriptor<TodoItem>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return try modelContext.fetch(descriptor)
    }
}
