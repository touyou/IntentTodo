// UI Tests for IntentTodo app.
// Tests core functionality: add, complete, favorite, delete todos.

import XCTest

final class IntentTodoUITest: XCTestCase {
    // MARK: - Properties

    // XCTest fixture, built in `setUpWithError()` and torn down again. Making it an optional
    // to unwrap per test would add noise without catching anything more.
    // swiftlint:disable:next implicitly_unwrapped_optional
    var app: XCUIApplication!

    // MARK: - Setup / Teardown

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // The language is pinned because some elements are matched by accessibility label:
        // the simulator otherwise inherits the host's preferred language and the English
        // labels stop resolving.
        //
        // The store is emptied per launch. It outlives the process, so otherwise todos
        // accumulate across tests — no test can assume an empty list, and the growing list
        // slows redraws until waits time out.
        app.launchArguments = [
            "-uitest-ephemeral-store",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
            // Outlives the store: left on, the add sheet stays open after saving.
            "-navigation.keepsAddingTodos", "NO"
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Helper Methods

    /// Adds a todo with the given title.
    /// - Parameter title: The title for the new todo.
    private func addTodo(title: String, favorite: Bool = false) {
        let addButton = app.buttons["addTodoButton"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5), "Add button should exist")
        addButton.tap()

        let titleField = app.textFields["todoTitleField"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5), "Title field should exist")

        titleField.tap()
        titleField.typeText(title)

        // Set favorite if needed. The caller asked for it, so a missing toggle is a failure —
        // skipping it silently left `testAddTodoWithFavorite` asserting only that some todo
        // was added, with the favorite half never exercised.
        if favorite {
            let favoriteToggle = app.switches["favoriteToggle"]
            XCTAssertTrue(favoriteToggle.waitForExistence(timeout: 5), "Favorite toggle should exist")
            favoriteToggle.tap()
        }

        let confirmButton = app.buttons["addButton"]
        XCTAssertTrue(confirmButton.exists, "Add button should exist")
        confirmButton.tap()

        // Waits for the title field to disappear rather than for a fixed interval, which
        // every test would otherwise pay for.
        XCTAssertTrue(titleField.waitForNonExistence(timeout: 5), "Add sheet should dismiss")
    }

    /// Finds a todo cell by its title.
    /// - Parameter title: The title to search for.
    /// - Returns: The cell element if found.
    private func findTodoCell(title: String) -> XCUIElement {
        app.staticTexts[title].firstMatch
    }

    // MARK: - Test: App Launch

    @MainActor
    func testAppLaunches() throws {
        let navTitle = app.navigationBars["Todos"]
        XCTAssertTrue(navTitle.waitForExistence(timeout: 5), "Navigation title should be 'Todos'")
    }

    @MainActor
    func testAddButtonExists() throws {
        let addButton = app.buttons["addTodoButton"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5), "Add button should exist")
    }

    // MARK: - Test: Add Todo

    @MainActor
    func testAddTodo() throws {
        let todoTitle = "Test Todo \(Date().timeIntervalSince1970)"

        addTodo(title: todoTitle)

        let todoCell = findTodoCell(title: todoTitle)
        XCTAssertTrue(todoCell.waitForExistence(timeout: 5), "Added todo should appear in the list")
    }

    @MainActor
    func testAddTodoWithFavorite() throws {
        let todoTitle = "Favorite Todo \(Date().timeIntervalSince1970)"

        // Add a favorite todo
        addTodo(title: todoTitle, favorite: true)

        let todoCell = findTodoCell(title: todoTitle)
        XCTAssertTrue(todoCell.waitForExistence(timeout: 5), "Added favorite todo should appear in the list")
    }

    @MainActor
    func testCancelAddTodo() throws {
        let addButton = app.buttons["addTodoButton"]
        addButton.tap()

        let titleField = app.textFields["todoTitleField"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5), "Title field should exist")

        let cancelButton = app.buttons["cancelButton"]
        XCTAssertTrue(cancelButton.exists, "Cancel button should exist")
        cancelButton.tap()

        // Verify sheet is dismissed (title field no longer exists)
        XCTAssertFalse(titleField.waitForExistence(timeout: 2), "Sheet should be dismissed")
    }

    @MainActor
    func testAddButtonDisabledWithEmptyTitle() throws {
        let addButton = app.buttons["addTodoButton"]
        addButton.tap()

        let titleField = app.textFields["todoTitleField"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5), "Title field should exist")

        let confirmButton = app.buttons["addButton"]
        XCTAssertTrue(confirmButton.exists, "Add button should exist")
        XCTAssertFalse(confirmButton.isEnabled, "Add button should be disabled with empty title")

        titleField.tap()
        titleField.typeText("Test")

        XCTAssertTrue(confirmButton.isEnabled, "Add button should be enabled with title")
    }

    #if os(macOS)
    /// Return has to save what the field shows, not what it held when Add became available.
    @MainActor
    func testReturnSavesWholeTitle() throws {
        let todoTitle = "Return Todo \(Date().timeIntervalSince1970)"
        app.buttons["addTodoButton"].tap()

        let titleField = app.textFields["todoTitleField"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5), "Title field should exist")
        titleField.tap()
        titleField.typeText(todoTitle)
        app.typeKey(.return, modifierFlags: [])

        XCTAssertTrue(titleField.waitForNonExistence(timeout: 5), "Return should save and close the sheet")
        XCTAssertTrue(
            findTodoCell(title: todoTitle).waitForExistence(timeout: 5),
            "The whole title should be saved"
        )
    }
    #endif

    // MARK: - Test: Toggle Completion

    @MainActor
    func testToggleTodoCompletion() throws {
        let todoTitle = "Toggle Test \(Date().timeIntervalSince1970)"

        addTodo(title: todoTitle)

        let todoCell = findTodoCell(title: todoTitle)
        XCTAssertTrue(todoCell.waitForExistence(timeout: 5), "Todo should exist")

        // Find and tap the checkbox (using accessibility label)
        //
        // **Never wrap assertions in `if element.waitForExistence(...)`**: a missing element
        // then verifies nothing and the test passes. That is exactly what happened when the
        // app started launching in another language and the English labels stopped matching.
        let checkbox = app.buttons["Mark as complete"].firstMatch
        XCTAssertTrue(checkbox.waitForExistence(timeout: 3), "Incomplete todo should show a complete checkbox")
        checkbox.tap()

        let completedCheckbox = app.buttons["Mark as incomplete"].firstMatch
        XCTAssertTrue(completedCheckbox.waitForExistence(timeout: 5), "Todo should be marked as complete")
    }

    // MARK: - Test: Toggle Favorite

    @MainActor
    func testToggleFavorite() throws {
        let todoTitle = "Favorite Test \(Date().timeIntervalSince1970)"

        addTodo(title: todoTitle)

        let todoCell = findTodoCell(title: todoTitle)
        XCTAssertTrue(todoCell.waitForExistence(timeout: 5), "Todo should exist")

        //
        // Unconditional for the same reason as `testToggleTodoCompletion` above.
        let favoriteButton = app.buttons["Add to favorites"].firstMatch
        XCTAssertTrue(favoriteButton.waitForExistence(timeout: 3), "Todo row should show a favorite button")
        favoriteButton.tap()

        let unfavoriteButton = app.buttons["Remove from favorites"].firstMatch
        XCTAssertTrue(unfavoriteButton.waitForExistence(timeout: 5), "Todo should be marked as favorite")
    }

    // MARK: - Test: Delete Todo

    @MainActor
    func testDeleteTodo() throws {
        let todoTitle = "Delete Test \(Date().timeIntervalSince1970)"

        addTodo(title: todoTitle)

        let todoCell = findTodoCell(title: todoTitle)
        XCTAssertTrue(todoCell.waitForExistence(timeout: 5), "Todo should exist")

        // Swiping has to happen on the row's cell: a `StaticText` does not open the swipe
        // actions.
        let row = app.cells.containing(.staticText, identifier: todoTitle).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Row cell should exist")
        row.swipeLeft()

        //
        // Unconditional, as above. The label matches `DeleteButton`'s accessibility label —
        // "Delete todo", not "Delete".
        let deleteButton = app.buttons["Delete todo"].firstMatch
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5), "Swipe should reveal a Delete action")
        deleteButton.tap()

        XCTAssertTrue(
            todoCell.waitForNonExistence(timeout: 5),
            "Todo should be deleted"
        )
    }

    // MARK: - Test: Delete Todo from the detail screen

    /// Deleting from the detail view confirms first. While this called the confirming intent
    /// directly it failed with `LNPerformActionErrorCodeUnsupportedValueType` and **nothing
    /// happened at all**.
    @MainActor
    func testDeleteTodoFromDetailView() throws {
        let todoTitle = "Detail Delete Test \(Date().timeIntervalSince1970)"
        addTodo(title: todoTitle)

        let todoCell = findTodoCell(title: todoTitle)
        XCTAssertTrue(todoCell.waitForExistence(timeout: 5), "Todo should exist")
        todoCell.tap()

        let moreMenu = app.toolbarMenu(.detailMore)
        XCTAssertTrue(moreMenu.waitForExistence(timeout: 5), "Detail view should offer the More menu")
        moreMenu.tap()

        let deleteButton = app.toolbarMenuRow("deleteTodoButton", symbol: "trash")
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5), "Detail view should offer Delete Todo")
        deleteButton.tap()

        let confirmButton = app.buttons["confirmDeleteTodoButton"].firstMatch
        XCTAssertTrue(confirmButton.waitForExistence(timeout: 5), "A confirmation dialog should appear")
        confirmButton.tap()

        XCTAssertTrue(
            findTodoCell(title: todoTitle).waitForNonExistence(timeout: 5),
            "Confirming should actually delete the todo"
        )
    }

    // MARK: - Test: Undo

    // Unit tests cannot reach this: undo works only if intents register on the undo manager
    // the window itself uses.
    #if os(iOS)
    @MainActor
    func testUndoRestoresDeletedTodosOneAtATime() throws {
        let titles = ["First", "Second"].map { "\($0) Undo Test \(Date().timeIntervalSince1970)" }
        titles.forEach { addTodo(title: $0) }

        for title in titles {
            let row = app.cells.containing(.staticText, identifier: title).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "Row cell should exist")
            row.swipeLeft()

            let deleteButton = app.buttons["Delete todo"].firstMatch
            XCTAssertTrue(deleteButton.waitForExistence(timeout: 5), "Swipe should reveal a Delete action")
            deleteButton.tap()
            XCTAssertTrue(findTodoCell(title: title).waitForNonExistence(timeout: 5), "Todo should be deleted")
        }

        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(findTodoCell(title: titles[1]).waitForExistence(timeout: 5), "Undo should restore the last one")
        XCTAssertFalse(findTodoCell(title: titles[0]).exists, "One undo should bring back only one todo")

        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(findTodoCell(title: titles[0]).waitForExistence(timeout: 5), "Second undo restores the other")
        XCTAssertEqual(app.state, .runningForeground, "Undo should not take the app down")
    }

    @MainActor
    func testUndoRestoresCompletionOneStepAtATime() throws {
        addTodo(title: "Undo Toggle Test")
        let incomplete = app.buttons["Mark as complete"].firstMatch
        let completed = app.buttons["Mark as incomplete"].firstMatch

        XCTAssertTrue(incomplete.waitForExistence(timeout: 5), "New todo should be incomplete")
        incomplete.tap()
        XCTAssertTrue(completed.waitForExistence(timeout: 5), "Todo should be completed")
        completed.tap()
        XCTAssertTrue(incomplete.waitForExistence(timeout: 5), "Todo should be incomplete again")

        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(completed.waitForExistence(timeout: 5), "Undo should bring the completion back")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(incomplete.waitForExistence(timeout: 5), "A second undo should make it incomplete")
    }
    #endif

    // MARK: - Test: Search

    @MainActor
    func testSearchTodos() throws {
        let todoTitle1 = "Apple Task \(Date().timeIntervalSince1970)"
        let todoTitle2 = "Banana Task \(Date().timeIntervalSince1970)"

        // Add two todos
        addTodo(title: todoTitle1)
        addTodo(title: todoTitle2)

        // Pull down to reveal search
        let list = app.collectionViews.firstMatch
        if list.exists {
            list.swipeDown()
        }

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5), "Search field should appear")
        searchField.tap()
        searchField.typeText("Apple")

        // Waits for the non-matching row to disappear: a fixed delay would move on even if
        // filtering never happened.
        XCTAssertTrue(
            findTodoCell(title: todoTitle2).waitForNonExistence(timeout: 5),
            "Non-matching todo should be hidden"
        )
        XCTAssertTrue(findTodoCell(title: todoTitle1).exists, "Matching todo should be visible")
    }

    // MARK: - Test: Filter

    @MainActor
    func testFilterMenu() throws {
        let filterMenu = app.toolbarMenu(.listOptions)
        XCTAssertTrue(filterMenu.waitForExistence(timeout: 5), "Filter menu should exist")
        filterMenu.tap()

        // Every case of `TodoFilter`, plus the sort submenu, has to be on screen. The
        // language is pinned in `setUpWithError`, so these labels resolve.
        // Don't fall back to counting buttons: that holds whenever the app is running, so a
        // menu that failed to open would still pass.
        for label in ["All", "Incomplete", "Completed", "Favorites", "Sort"] {
            XCTAssertTrue(
                menuItem(label).waitForExistence(timeout: 5),
                "Filter menu should offer '\(label)'"
            )
        }

        // Dismiss the menu so the next test starts from the list.
        let navBar = app.navigationBars.firstMatch
        XCTAssertTrue(navBar.waitForExistence(timeout: 5), "Navigation bar should exist")
        navBar.tap()
    }

    /// A row of the filter / sort menu.
    ///
    /// Which element type a `Picker` inside a `Menu` lands in has moved between iOS
    /// releases, so this matches either rather than pinning one and re-breaking later.
    /// It still resolves to a single element, so callers can assert on it directly.
    @MainActor
    private func menuItem(_ label: String) -> XCUIElement {
        let predicate = NSPredicate(format: "elementType == %d OR elementType == %d",
                                    XCUIElement.ElementType.button.rawValue,
                                    XCUIElement.ElementType.staticText.rawValue)
        return app.descendants(matching: .any)
            .matching(predicate)
            .matching(NSPredicate(format: "label == %@", label))
            .firstMatch
    }

    // MARK: - Test: Empty State

    @MainActor
    func testEmptyStateShowsAddButton() throws {
        // The store is empty per launch, so the empty state can be expected unconditionally.
        let emptyStateButton = app.buttons["Add Todo"]
        XCTAssertTrue(
            emptyStateButton.waitForExistence(timeout: 5),
            "Empty state should offer an Add Todo button"
        )
        XCTAssertTrue(emptyStateButton.isHittable, "Empty state Add Todo button should be tappable")
    }

    // MARK: - Test: Navigation to Detail

    @MainActor
    func testNavigateToTodoDetail() throws {
        let todoTitle = "Detail Test \(Date().timeIntervalSince1970)"

        addTodo(title: todoTitle)

        let todoCell = findTodoCell(title: todoTitle)
        XCTAssertTrue(todoCell.waitForExistence(timeout: 5), "Todo should exist")
        todoCell.tap()

        // The wait for the back button below doubles as the wait for navigation.

        let backButton = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(backButton.waitForExistence(timeout: 3), "Back button should exist on detail view")
    }

    /// In manual order the rows are also draggable, which must not cost them their tap.
    @MainActor
    func testNavigateToTodoDetailInManualOrder() throws {
        let todoTitle = "Manual Order Test \(Date().timeIntervalSince1970)"
        addTodo(title: todoTitle)

        app.toolbarMenu(.listOptions).tap()
        for label in ["Sort", "Manual"] {
            let item = menuItem(label)
            XCTAssertTrue(item.waitForExistence(timeout: 5), "Menu should offer '\(label)'")
            item.tap()
        }

        let todoCell = findTodoCell(title: todoTitle)
        XCTAssertTrue(todoCell.waitForExistence(timeout: 5), "Todo should exist")
        todoCell.tap()

        XCTAssertTrue(
            app.buttons["toggleFavoriteButton"].waitForExistence(timeout: 5),
            "Tapping a row should open the detail screen in manual order too"
        )
    }

    /// Completing the open todo takes its row off the list a few seconds later. The row is the
    /// selected one, so the detail must not go with it.
    @MainActor
    func testDetailStaysOpenAfterCompletedRowLeavesList() throws {
        let todoTitle = "Stay Open Test \(Date().timeIntervalSince1970)"
        addTodo(title: todoTitle)

        let todoCell = findTodoCell(title: todoTitle)
        XCTAssertTrue(todoCell.waitForExistence(timeout: 5), "Todo should exist")
        todoCell.tap()

        let favoriteButton = app.buttons["toggleFavoriteButton"]
        XCTAssertTrue(favoriteButton.waitForExistence(timeout: 5), "Detail should open")

        app.buttons["Mark as complete"].firstMatch.tap()
        XCTAssertTrue(
            app.buttons["Mark as incomplete"].firstMatch.waitForExistence(timeout: 5),
            "Todo should be marked as complete"
        )
        // Longer than the grace period the row stays listed for.
        XCTAssertFalse(
            favoriteButton.waitForNonExistence(timeout: 8),
            "Detail should stay open after the row leaves the list"
        )
    }

    // MARK: - Test: Editing Attributes

    /// Adding a tag from the detail view's edit sheet.
    ///
    /// This needs a UI test for two reasons: running an intent from an in-app button shows no
    /// error when it fails — an unregistered dependency or an interactive API fails silently,
    /// and AppIntentsTesting goes through the Shortcuts-equivalent path instead — and the
    /// sheet closing is the only visible evidence that `perform()` ran to completion.
    @MainActor
    func testAddTagFromDetailView() throws {
        let todoTitle = "Tag Test \(Date().timeIntervalSince1970)"
        addTodo(title: todoTitle)

        let todoCell = findTodoCell(title: todoTitle)
        XCTAssertTrue(todoCell.waitForExistence(timeout: 5), "Todo should exist")
        todoCell.tap()

        let moreMenu = app.toolbarMenu(.detailMore)
        XCTAssertTrue(moreMenu.waitForExistence(timeout: 5), "Detail view should offer the More menu")
        moreMenu.tap()

        let editButton = app.toolbarMenuRow("editDetailsButton", symbol: "pencil")
        XCTAssertTrue(editButton.waitForExistence(timeout: 5), "Edit Details button should exist on detail view")
        editButton.tap()

        let tagField = app.textFields["tagField"]
        XCTAssertTrue(tagField.waitForExistence(timeout: 5), "Tag field should exist in the editor")
        tagField.tap()
        tagField.typeText("errand")

        let addTagButton = app.buttons["addTagButton"]
        XCTAssertTrue(addTagButton.waitForExistence(timeout: 3), "Add tag button should exist")
        addTagButton.tap()

        let saveButton = app.buttons["saveAttributesButton"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 3), "Save button should exist")
        saveButton.tap()

        // The sheet closing means the intent succeeded; asserting without it would pass
        // while nothing was saved.
        XCTAssertTrue(tagField.waitForNonExistence(timeout: 5), "Editor sheet should dismiss after saving")

        // Present in the detail view's tag section, i.e. the save reached the model.
        XCTAssertTrue(
            app.staticTexts["errand"].waitForExistence(timeout: 5),
            "Saved tag should appear in the detail view"
        )
    }

    // MARK: - Test: Settings

    /// Reaching `ShortcutsLink` from the settings screen.
    ///
    /// It is a system-provided view, so moving or losing it breaks nothing visible inside the
    /// app — only its reachability can be checked.
    @MainActor
    func testSettingsShowsShortcutsLink() throws {
        // Settings is a row of the list's options menu, not a bar button: the list
        // column's bar is too narrow for a separate control.
        let optionsMenu = app.toolbarMenu(.listOptions)
        XCTAssertTrue(optionsMenu.waitForExistence(timeout: 5), "Options menu should exist")
        optionsMenu.tap()

        let settingsButton = app.toolbarMenuRow("settingsButton", symbol: "gearshape")
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "Settings row should exist")
        settingsButton.tap()

        let shortcutsLink = app.descendants(matching: .any)["shortcutsLink"]
        XCTAssertTrue(shortcutsLink.waitForExistence(timeout: 5), "ShortcutsLink should exist in settings")

        let doneButton = app.buttons["settingsDoneButton"]
        XCTAssertTrue(doneButton.exists, "Done button should exist")
        doneButton.tap()

        XCTAssertTrue(
            app.buttons["addTodoButton"].waitForExistence(timeout: 5),
            "Dismissing settings should return to the list"
        )
    }

    // MARK: - Test: Launch Performance

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
