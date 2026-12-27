import Foundation
import Testing
import TodoAppIntents
@testable import UI

@MainActor
@Suite("TodoListViewModel Tests")
struct TodoListViewModelTests {
    // MARK: - Helpers

    private func makeTodo(
        id: String = UUID().uuidString,
        title: String = "Test Todo",
        todoDescription: String? = nil,
        isCompleted: Bool = false,
        isFavorite: Bool = false,
        dueDate: Date? = nil,
        createdAt: Date = Date(),
        sortIndex: Int = 0,
        category: CategoryAppEntity? = nil,
        completionDate: Date? = nil
    ) -> TodoAppEntity {
        TodoAppEntity(
            id: id,
            title: title,
            todoDescription: todoDescription,
            isCompleted: isCompleted,
            isFavorite: isFavorite,
            dueDate: dueDate,
            createdAt: createdAt,
            sortIndex: sortIndex,
            category: category,
            completionDate: completionDate
        )
    }

    /// A snapshot carrying only the tag memberships a test cares about.
    private func snapshot(todoIDsByTag: [String: Set<String>]) -> TodoOrganizeSnapshot {
        TodoOrganizeSnapshot(
            lists: [],
            todoIDsByListID: [:],
            todoIDsByTag: todoIDsByTag,
            sectionCountByListID: [:]
        )
    }

    // MARK: - Initial State Tests

    @Test("Initial state has default values")
    func initialState() {
        let viewModel = TodoListViewModel()

        #expect(viewModel.filter == .incomplete)
        #expect(viewModel.sortOrder == .createdAtDescending)
        #expect(viewModel.searchText.isEmpty)
    }

    @Test("The filter a list opens with does not read as narrowed")
    func defaultFilterIsNotNarrowed() {
        let viewModel = TodoListViewModel()

        #expect(viewModel.isNarrowed == false)

        viewModel.filter = .completed
        #expect(viewModel.isNarrowed)
    }

    // MARK: - Filter Tests

    /// The donation for a picked filter carries `filterType`; a mismatch would teach Siri
    /// the wrong list.
    @Test("TodoFilter round-trips through the intent filter", arguments: TodoFilter.allCases)
    func filterTypeRoundTrips(filter: TodoFilter) {
        #expect(TodoFilter(filter.filterType) == filter)
    }

    @Test("Filter all shows all todos")
    func filterAll() {
        let viewModel = TodoListViewModel()
        viewModel.filter = .all

        let todos = [
            makeTodo(isCompleted: false),
            makeTodo(isCompleted: true),
            makeTodo(isFavorite: true),
        ]

        #expect(viewModel.filteredTodos(from: todos).count == 3)
    }

    @Test("Filter incomplete shows only incomplete todos")
    func filterIncomplete() {
        let viewModel = TodoListViewModel()
        viewModel.filter = .incomplete

        let todos = [
            makeTodo(title: "Incomplete", isCompleted: false),
            makeTodo(title: "Completed", isCompleted: true),
        ]

        let filtered = viewModel.filteredTodos(from: todos)
        #expect(filtered.count == 1)
        #expect(filtered.first?.title == "Incomplete")
    }

    @Test("Filter completed shows only completed todos")
    func filterCompleted() {
        let viewModel = TodoListViewModel()
        viewModel.filter = .completed

        let todos = [
            makeTodo(title: "Incomplete", isCompleted: false),
            makeTodo(title: "Completed", isCompleted: true),
        ]

        let filtered = viewModel.filteredTodos(from: todos)
        #expect(filtered.count == 1)
        #expect(filtered.first?.title == "Completed")
    }

    @Test("Filter favorites shows only favorite todos")
    func filterFavorites() {
        let viewModel = TodoListViewModel()
        viewModel.filter = .favorites

        let todos = [
            makeTodo(title: "Regular", isFavorite: false),
            makeTodo(title: "Favorite", isFavorite: true),
        ]

        let filtered = viewModel.filteredTodos(from: todos)
        #expect(filtered.count == 1)
        #expect(filtered.first?.title == "Favorite")
    }

    // MARK: - Completion Grace Period Tests

    @Test("A just-completed todo stays in the incomplete list for its grace period")
    func justCompletedTodoLingers() {
        let viewModel = TodoListViewModel()
        let now = Date()
        let todos = [
            makeTodo(title: "Open", isCompleted: false),
            makeTodo(
                title: "Just ticked off",
                isCompleted: true,
                completionDate: now.addingTimeInterval(-1)
            ),
        ]

        let titles = viewModel.filteredTodos(from: todos, now: now).map(\.title)
        #expect(titles.contains("Just ticked off"))
    }

    @Test("A todo completed before the grace period drops out")
    func oldCompletedTodoIsHidden() {
        let viewModel = TodoListViewModel()
        let now = Date()
        let expired = now.addingTimeInterval(-TodoListViewModel.completionGracePeriod - 1)
        let todos = [
            makeTodo(title: "Open", isCompleted: false),
            makeTodo(title: "Done earlier", isCompleted: true, completionDate: expired),
        ]

        let filtered = viewModel.filteredTodos(from: todos, now: now)
        #expect(filtered.map(\.title) == ["Open"])
    }

    @Test("A completed todo with no completion date counts as long done")
    func completedWithoutDateIsHidden() {
        let viewModel = TodoListViewModel()
        let todos = [makeTodo(title: "Done", isCompleted: true, completionDate: nil)]

        #expect(viewModel.filteredTodos(from: todos).isEmpty)
    }

    @Test("The grace period expires at the earliest deadline still pending")
    func graceExpiryIsTheEarliestDeadline() {
        let viewModel = TodoListViewModel()
        let now = Date()
        let first = now.addingTimeInterval(-2)
        let todos = [
            makeTodo(title: "Older", isCompleted: true, completionDate: first),
            makeTodo(title: "Newer", isCompleted: true, completionDate: now),
        ]

        let expiry = viewModel.nextCompletionGraceExpiry(
            in: viewModel.filteredTodos(from: todos, now: now),
            now: now
        )
        #expect(expiry == first.addingTimeInterval(TodoListViewModel.completionGracePeriod))
    }

    @Test("Nothing is scheduled when no todo is inside a grace period")
    func graceExpiryIsNilWithoutPendingRows() {
        let viewModel = TodoListViewModel()
        let todos = [makeTodo(title: "Open", isCompleted: false)]

        #expect(viewModel.nextCompletionGraceExpiry(in: todos) == nil)
    }

    @Test("The completed filter does not schedule a grace-period wake-up")
    func graceExpiryIsNilOutsideTheIncompleteFilter() {
        let viewModel = TodoListViewModel()
        viewModel.filter = .completed
        let todos = [makeTodo(title: "Done", isCompleted: true, completionDate: Date())]

        #expect(viewModel.nextCompletionGraceExpiry(in: todos) == nil)
    }

    // MARK: - Manual Order Tests

    @Test("A drag in a narrowed list leaves the hidden todos where they were")
    func manualOrderKeepsHiddenTodosInPlace() {
        let viewModel = TodoListViewModel()
        let all = [
            makeTodo(id: "a", sortIndex: 0),
            makeTodo(id: "hidden", sortIndex: 1),
            makeTodo(id: "b", sortIndex: 2),
            makeTodo(id: "c", sortIndex: 3),
        ]

        // The list was showing a, b, c; the person dragged c to the front.
        let order = viewModel.manualOrder(applying: ["c", "a", "b"], to: all)

        // "hidden" keeps slot 1; the visible slots take the dragged order.
        #expect(order == ["c", "hidden", "a", "b"])
    }

    @Test("A drag over the whole list is persisted as-is")
    func manualOrderPassesAFullDragThrough() {
        let viewModel = TodoListViewModel()
        let all = [
            makeTodo(id: "a", sortIndex: 0),
            makeTodo(id: "b", sortIndex: 1),
            makeTodo(id: "c", sortIndex: 2),
        ]

        #expect(viewModel.manualOrder(applying: ["c", "b", "a"], to: all) == ["c", "b", "a"])
    }

    @Test("Manual order covers every todo in the store")
    func manualOrderIsTotal() {
        let viewModel = TodoListViewModel()
        let all = (0..<5).map { makeTodo(id: "id-\($0)", sortIndex: $0) }

        let order = viewModel.manualOrder(applying: ["id-3", "id-1"], to: all)

        #expect(Set(order) == Set(all.map(\.id)))
        #expect(order.count == all.count)
    }

    // MARK: - List & Tag Filter Tests

    @Test("List filter keeps only the chosen list")
    func listFilterNarrowsToOneList() {
        let work = CategoryAppEntity(id: "work-id", name: "Work")
        let viewModel = TodoListViewModel()
        viewModel.listFilter = .list(id: work.id)

        let todos = [
            makeTodo(title: "write the deck", category: work),
            makeTodo(title: "buy milk")
        ]

        let filtered = viewModel.filteredTodos(from: todos)
        #expect(filtered.map(\.title) == ["write the deck"])
    }

    @Test("「すべて」には移せず、未分類とリストには移せる")
    func filingListIDOfEachDestination() {
        #expect(TodoListFilter.all.filingListID == nil)
        #expect(TodoListFilter.uncategorized.filingListID == CategoryAppEntity.uncategorizedID)
        #expect(TodoListFilter.list(id: "work").filingListID == "work")
    }

    @Test("Uncategorized keeps only the todos with no list")
    func listFilterFindsUnfiledTodos() {
        let work = CategoryAppEntity(id: "work-id", name: "Work")
        let viewModel = TodoListViewModel()
        viewModel.listFilter = .uncategorized

        let todos = [
            makeTodo(title: "write the deck", category: work),
            makeTodo(title: "buy milk")
        ]

        #expect(viewModel.filteredTodos(from: todos).map(\.title) == ["buy milk"])
    }

    /// Tags live in the snapshot, not on the entity, so a tag filter with nothing to read
    /// has to leave the list alone. Filtering everything out would look like "the tag
    /// matches no todos" when in fact the snapshot simply hadn't loaded yet.
    @Test("A tag filter without a snapshot does not hide anything")
    func tagFilterWithoutSnapshotIsIgnored() {
        let viewModel = TodoListViewModel()
        viewModel.tagFilter = "urgent"

        let todos = [makeTodo(title: "a"), makeTodo(title: "b")]

        #expect(viewModel.filteredTodos(from: todos).count == 2)
    }

    @Test("A tag filter keeps the todos the snapshot says carry it")
    func tagFilterUsesSnapshot() {
        let tagged = makeTodo(title: "write the deck")
        let other = makeTodo(title: "buy milk")
        let viewModel = TodoListViewModel()
        viewModel.tagFilter = "urgent"

        let filtered = viewModel.filteredTodos(
            from: [tagged, other],
            organize: snapshot(todoIDsByTag: ["urgent": [tagged.id]])
        )

        #expect(filtered.map(\.title) == ["write the deck"])
    }

    @Test("isNarrowedByListOrTag reports only the list and tag axes")
    func narrowingFlags() {
        let viewModel = TodoListViewModel()
        #expect(!viewModel.isNarrowedByListOrTag)
        #expect(!viewModel.isNarrowed)

        viewModel.filter = .completed
        #expect(!viewModel.isNarrowedByListOrTag)
        #expect(viewModel.isNarrowed)

        viewModel.tagFilter = "urgent"
        #expect(viewModel.isNarrowedByListOrTag)
    }

    // MARK: - Search Tests

    @Test("Search also matches the description, the list name and the tags")
    func searchSpansEverythingOnTheTodo() {
        let work = CategoryAppEntity(id: "work-id", name: "Work")
        let byDescription = makeTodo(title: "a", todoDescription: "about the keynote")
        let byList = makeTodo(title: "b", category: work)
        let byTag = makeTodo(title: "c")
        let noMatch = makeTodo(title: "d")
        let viewModel = TodoListViewModel()

        viewModel.searchText = "keynote"
        #expect(
            viewModel.filteredTodos(from: [byDescription, noMatch]).map(\.title) == ["a"]
        )

        viewModel.searchText = "work"
        #expect(viewModel.filteredTodos(from: [byList, noMatch]).map(\.title) == ["b"])

        viewModel.searchText = "urgent"
        let filtered = viewModel.filteredTodos(
            from: [byTag, noMatch],
            organize: snapshot(todoIDsByTag: ["urgent": [byTag.id]])
        )
        #expect(filtered.map(\.title) == ["c"])
    }

    @Test("Search filters todos by title")
    func searchByTitle() {
        let viewModel = TodoListViewModel()
        viewModel.searchText = "Buy"

        let todos = [
            makeTodo(title: "Buy groceries"),
            makeTodo(title: "Call mom"),
            makeTodo(title: "Buy milk"),
        ]

        #expect(viewModel.filteredTodos(from: todos).count == 2)
    }

    @Test("Search is case insensitive")
    func searchCaseInsensitive() {
        let viewModel = TodoListViewModel()
        viewModel.searchText = "groceries"

        let todos = [
            makeTodo(title: "Buy GROCERIES"),
            makeTodo(title: "Call mom"),
        ]

        let filtered = viewModel.filteredTodos(from: todos)
        #expect(filtered.count == 1)
        #expect(filtered.first?.title == "Buy GROCERIES")
    }

    @Test("Search combined with filter")
    func searchWithFilter() {
        let viewModel = TodoListViewModel()
        viewModel.searchText = "Buy"
        viewModel.filter = .incomplete

        let todos = [
            makeTodo(title: "Buy groceries", isCompleted: false),
            makeTodo(title: "Buy milk", isCompleted: true),
            makeTodo(title: "Call mom", isCompleted: false),
        ]

        let filtered = viewModel.filteredTodos(from: todos)
        #expect(filtered.count == 1)
        #expect(filtered.first?.title == "Buy groceries")
    }

    @Test("Empty search shows all todos for current filter")
    func emptySearch() {
        let viewModel = TodoListViewModel()
        viewModel.searchText = ""

        let todos = [
            makeTodo(title: "Todo 1"),
            makeTodo(title: "Todo 2"),
        ]

        #expect(viewModel.filteredTodos(from: todos).count == 2)
    }

    // MARK: - Sort Tests

    @Test("Sort by created date descending")
    func sortCreatedAtDescending() {
        let viewModel = TodoListViewModel()
        viewModel.sortOrder = .createdAtDescending

        let date1 = Date().addingTimeInterval(-3600)
        let date2 = Date().addingTimeInterval(-1800)
        let date3 = Date()

        let todos = [
            makeTodo(title: "Old", createdAt: date1),
            makeTodo(title: "Newest", createdAt: date3),
            makeTodo(title: "Middle", createdAt: date2),
        ]

        let sorted = viewModel.filteredTodos(from: todos)
        #expect(sorted[0].title == "Newest")
        #expect(sorted[1].title == "Middle")
        #expect(sorted[2].title == "Old")
    }

    @Test("Sort by created date ascending")
    func sortCreatedAtAscending() {
        let viewModel = TodoListViewModel()
        viewModel.sortOrder = .createdAtAscending

        let date1 = Date().addingTimeInterval(-3600)
        let date2 = Date().addingTimeInterval(-1800)
        let date3 = Date()

        let todos = [
            makeTodo(title: "Old", createdAt: date1),
            makeTodo(title: "Newest", createdAt: date3),
            makeTodo(title: "Middle", createdAt: date2),
        ]

        let sorted = viewModel.filteredTodos(from: todos)
        #expect(sorted[0].title == "Old")
        #expect(sorted[1].title == "Middle")
        #expect(sorted[2].title == "Newest")
    }

    @Test("Sort by title ascending")
    func sortTitleAscending() {
        let viewModel = TodoListViewModel()
        viewModel.sortOrder = .titleAscending

        let todos = [
            makeTodo(title: "Zebra"),
            makeTodo(title: "Apple"),
            makeTodo(title: "Mango"),
        ]

        let sorted = viewModel.filteredTodos(from: todos)
        #expect(sorted[0].title == "Apple")
        #expect(sorted[1].title == "Mango")
        #expect(sorted[2].title == "Zebra")
    }

    @Test("Sort by title descending")
    func sortTitleDescending() {
        let viewModel = TodoListViewModel()
        viewModel.sortOrder = .titleDescending

        let todos = [
            makeTodo(title: "Zebra"),
            makeTodo(title: "Apple"),
            makeTodo(title: "Mango"),
        ]

        let sorted = viewModel.filteredTodos(from: todos)
        #expect(sorted[0].title == "Zebra")
        #expect(sorted[1].title == "Mango")
        #expect(sorted[2].title == "Apple")
    }

    @Test("Sort by due date ascending with nil dates at end")
    func sortDueDateAscending() {
        let viewModel = TodoListViewModel()
        viewModel.sortOrder = .dueDateAscending

        let tomorrow = Date().addingTimeInterval(86400)
        let nextWeek = Date().addingTimeInterval(604800)

        let todos = [
            makeTodo(title: "No date", dueDate: nil),
            makeTodo(title: "Next week", dueDate: nextWeek),
            makeTodo(title: "Tomorrow", dueDate: tomorrow),
        ]

        let sorted = viewModel.filteredTodos(from: todos)
        #expect(sorted[0].title == "Tomorrow")
        #expect(sorted[1].title == "Next week")
        #expect(sorted[2].title == "No date")
    }

    @Test("Sort by due date descending with nil dates at end")
    func sortDueDateDescending() {
        let viewModel = TodoListViewModel()
        viewModel.sortOrder = .dueDateDescending

        let tomorrow = Date().addingTimeInterval(86400)
        let nextWeek = Date().addingTimeInterval(604800)

        let todos = [
            makeTodo(title: "No date", dueDate: nil),
            makeTodo(title: "Next week", dueDate: nextWeek),
            makeTodo(title: "Tomorrow", dueDate: tomorrow),
        ]

        let sorted = viewModel.filteredTodos(from: todos)
        #expect(sorted[0].title == "Next week")
        #expect(sorted[1].title == "Tomorrow")
        #expect(sorted[2].title == "No date")
    }

    @Test("Manual sort orders by sortIndex ascending (drag-to-reorder)")
    func sortManualBySortIndex() {
        let viewModel = TodoListViewModel()
        viewModel.sortOrder = .manual

        let todos = [
            makeTodo(title: "Third", sortIndex: 2),
            makeTodo(title: "First", sortIndex: 0),
            makeTodo(title: "Second", sortIndex: 1),
        ]

        let sorted = viewModel.filteredTodos(from: todos)
        #expect(sorted.map(\.title) == ["First", "Second", "Third"])
    }

    @Test("Manual sort breaks sortIndex ties by newest first")
    func sortManualTieBreaksByCreatedAt() {
        let viewModel = TodoListViewModel()
        viewModel.sortOrder = .manual

        let older = Date().addingTimeInterval(-1000)
        let newer = Date()

        // Both brand-new todos share the default sortIndex 0.
        let todos = [
            makeTodo(title: "Older", createdAt: older, sortIndex: 0),
            makeTodo(title: "Newer", createdAt: newer, sortIndex: 0),
        ]

        let sorted = viewModel.filteredTodos(from: todos)
        #expect(sorted.map(\.title) == ["Newer", "Older"])
    }

    // MARK: - Statistics Tests

    @Test("incompleteCount returns count of incomplete todos")
    func incompleteCount() {
        let viewModel = TodoListViewModel()

        let todos = [
            makeTodo(isCompleted: false),
            makeTodo(isCompleted: true),
            makeTodo(isCompleted: false),
        ]

        #expect(viewModel.incompleteCount(from: todos) == 2)
    }

    @Test("incompleteCount returns 0 when all completed")
    func incompleteCountAllCompleted() {
        let viewModel = TodoListViewModel()

        let todos = [
            makeTodo(isCompleted: true),
            makeTodo(isCompleted: true),
        ]

        #expect(viewModel.incompleteCount(from: todos) == 0)
    }

    @Test("favoriteCount returns count of favorite todos")
    func favoriteCount() {
        let viewModel = TodoListViewModel()

        let todos = [
            makeTodo(isFavorite: true),
            makeTodo(isFavorite: false),
            makeTodo(isFavorite: true),
        ]

        #expect(viewModel.favoriteCount(from: todos) == 2)
    }

    @Test("favoriteCount returns 0 when no favorites")
    func favoriteCountNone() {
        let viewModel = TodoListViewModel()

        let todos = [
            makeTodo(isFavorite: false),
            makeTodo(isFavorite: false),
        ]

        #expect(viewModel.favoriteCount(from: todos) == 0)
    }

    @Test("Empty todos returns empty filtered result")
    func emptyTodos() {
        let viewModel = TodoListViewModel()

        #expect(viewModel.filteredTodos(from: []).isEmpty)
        #expect(viewModel.incompleteCount(from: []) == 0)
        #expect(viewModel.favoriteCount(from: []) == 0)
    }
}

// MARK: - Localization Helpers

/// Resolves a `LocalizedStringResource` in the source language. Without pinning it, the
/// host's preferred language wins and the test fails only when run from Xcode.
private func englishCopy(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = Locale(identifier: "en")
    return String(localized: resource)
}

// MARK: - TodoFilter Tests

@Suite("TodoFilter Tests")
struct TodoFilterTests {
    @Test("All cases are iterable")
    func allCases() {
        #expect(TodoFilter.allCases.count == 4)
    }

    // `displayName` resolves against the package's own catalog, pinned to the source
    // language for comparison.
    @Test("Each filter has a display name")
    func displayNames() {
        #expect(englishCopy(TodoFilter.all.displayName) == "All")
        #expect(englishCopy(TodoFilter.incomplete.displayName) == "Incomplete")
        #expect(englishCopy(TodoFilter.completed.displayName) == "Completed")
        #expect(englishCopy(TodoFilter.favorites.displayName) == "Favorites")
    }

    @Test("Each filter has a system image")
    func systemImages() {
        #expect(TodoFilter.all.systemImage == "list.bullet")
        #expect(TodoFilter.incomplete.systemImage == "circle")
        #expect(TodoFilter.completed.systemImage == "checkmark.circle")
        #expect(TodoFilter.favorites.systemImage == "star")
    }

    @Test("Each filter has unique id based on rawValue")
    func identifiable() {
        let ids = TodoFilter.allCases.map(\.id)
        let uniqueIds = Set(ids)
        #expect(ids.count == uniqueIds.count)
    }
}

// MARK: - TodoSortOrder Tests

@Suite("TodoSortOrder Tests")
struct TodoSortOrderTests {
    @Test("All cases are iterable")
    func allCases() {
        #expect(TodoSortOrder.allCases.count == 7)
    }

    @Test("Each sort order has a display name")
    func displayNames() {
        #expect(englishCopy(TodoSortOrder.createdAtDescending.displayName) == "Newest First")
        #expect(englishCopy(TodoSortOrder.createdAtAscending.displayName) == "Oldest First")
        #expect(englishCopy(TodoSortOrder.titleAscending.displayName) == "Title A-Z")
        #expect(englishCopy(TodoSortOrder.titleDescending.displayName) == "Title Z-A")
        #expect(englishCopy(TodoSortOrder.dueDateAscending.displayName) == "Due Date (Earliest)")
        #expect(englishCopy(TodoSortOrder.dueDateDescending.displayName) == "Due Date (Latest)")
        #expect(englishCopy(TodoSortOrder.manual.displayName) == "Manual")
    }

    @Test("Each sort order has unique id based on rawValue")
    func identifiable() {
        let ids = TodoSortOrder.allCases.map(\.id)
        let uniqueIds = Set(ids)
        #expect(ids.count == uniqueIds.count)
    }
}
