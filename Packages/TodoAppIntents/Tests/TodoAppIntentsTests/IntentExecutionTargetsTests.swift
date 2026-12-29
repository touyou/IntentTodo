// Guards that every intent writing SwiftData pins execution to the app process.
//
// Dropping the declaration builds and tests clean; the only symptom is the widget extension
// writing to the same store while the app is not running.

import AppIntents
import Foundation
import Testing
@testable import TodoAppIntents

/// One expectation. The type name is a string so it can be a test parameter.
struct MutatingIntentCase: Sendable, CustomStringConvertible {
    let name: String
    let targets: IntentExecutionTargets

    var description: String { name }
}

@Suite("Intent execution targets")
struct IntentExecutionTargetsTests {
    /// Every intent that calls a mutating `TodoService` method. New ones belong here;
    /// `everyMutatingIntentIsListed` catches omissions.
    ///
    /// Assembled rather than written as one literal: `#if` cannot appear inside an array
    /// literal, and the list-management intents do not exist on watchOS.
    private static let mutatingIntents: [MutatingIntentCase] = {
        var cases: [MutatingIntentCase] = [
        .init(name: "AddTodoIntent", targets: AddTodoIntent.allowedExecutionTargets),
        .init(name: "UpdateTodoIntent", targets: UpdateTodoIntent.allowedExecutionTargets),
        .init(name: "DeleteTodoIntent", targets: DeleteTodoIntent.allowedExecutionTargets),
        .init(name: "DeleteTodoImmediatelyIntent", targets: DeleteTodoImmediatelyIntent.allowedExecutionTargets),
        .init(name: "DeleteTodosIntent", targets: DeleteTodosIntent.allowedExecutionTargets),
        .init(name: "CompleteTodosIntent", targets: CompleteTodosIntent.allowedExecutionTargets),
        .init(name: "ToggleTodoCompletionIntent", targets: ToggleTodoCompletionIntent.allowedExecutionTargets),
        .init(name: "SetTodoCompletionIntent", targets: SetTodoCompletionIntent.allowedExecutionTargets),
        .init(name: "ToggleFavoriteIntent", targets: ToggleFavoriteIntent.allowedExecutionTargets),
        .init(name: "ToggleUrgentTodoIntent", targets: ToggleUrgentTodoIntent.allowedExecutionTargets),
        .init(name: "SnoozeTodoIntent", targets: SnoozeTodoIntent.allowedExecutionTargets),
        .init(name: "QuickSnoozeTodoIntent", targets: QuickSnoozeTodoIntent.allowedExecutionTargets),
        .init(name: "ReorderTodosIntent", targets: ReorderTodosIntent.allowedExecutionTargets)
        ]
        // List and tag management. Excluded on watchOS along with the intents themselves.
        #if !os(watchOS)
        cases += [
            .init(name: "CreateSectionIntent", targets: CreateSectionIntent.allowedExecutionTargets),
            .init(name: "CreateListIntent", targets: CreateListIntent.allowedExecutionTargets),
            .init(name: "UpdateListIntent", targets: UpdateListIntent.allowedExecutionTargets),
            .init(name: "DeleteListIntent", targets: DeleteListIntent.allowedExecutionTargets),
            .init(name: "MergeListsIntent", targets: MergeListsIntent.allowedExecutionTargets),
            .init(name: "RenameTagIntent", targets: RenameTagIntent.allowedExecutionTargets),
            .init(name: "DeleteTagIntent", targets: DeleteTagIntent.allowedExecutionTargets)
        ]
        #endif
        return cases
    }()

    @Test("書き込み系 Intent はアプリ本体プロセスに固定されている", arguments: mutatingIntents)
    func mutatingIntentPinsExecutionToMainApp(intentCase: MutatingIntentCase) {
        #expect(
            intentCase.targets == [.main],
            """
            \(intentCase.name) は allowedExecutionTargets = [.main] を宣言していること。
            未指定だとシステムのヒューリスティクスで Widget Extension が
            SwiftData の書き手になり得る (WWDC 2026 #345 16:30)。
            """
        )
    }

    /// Read-only intents outside App Shortcuts stay `.default`: answering from an extension
    /// without waking the app is faster. Registered ones are covered by the next test.
    @Test("App Shortcut に登録していない読み取り専用 Intent は実行先を固定しない")
    func readOnlyIntentsStayUnpinned() {
        #expect(GetTodoSummaryIntent.allowedExecutionTargets == .default)
        #expect(SearchEverythingIntent.allowedExecutionTargets == .default)
    }

    /// An App Shortcut phrase is looked up in `AppShortcutsProvider`, which lives in the app
    /// target only. Unpinned, a phrase spoken while the app is not running is sent to the
    /// widget extension, which answers "Couldn't find AppShortcutsProvider" and Siri says
    /// "something went wrong".
    ///
    /// Reads `IntentTodo/TodoAppShortcuts.swift` for the registered intents, since the
    /// provider is outside this package.
    @Test("App Shortcut に登録した Intent はアプリ本体に固定されている")
    func appShortcutIntentsPinExecutionToMainApp() throws {
        let provider = try Self.shortcutsProviderSource()
        let registered = provider
            .matches(of: /intent:\s*(\w+)\(/)
            .map { String($0.output.1) }
        #expect(!registered.isEmpty, "TodoAppShortcuts.swift から登録 Intent を読めていない")

        let targets: [String: IntentExecutionTargets] = [
            "AddTodoIntent": AddTodoIntent.allowedExecutionTargets,
            "ShowTodosIntent": ShowTodosIntent.allowedExecutionTargets,
            "OpenTodoIntent": OpenTodoIntent.allowedExecutionTargets,
            "ToggleTodoCompletionIntent": ToggleTodoCompletionIntent.allowedExecutionTargets,
            "ToggleFavoriteIntent": ToggleFavoriteIntent.allowedExecutionTargets,
            "DeleteTodoIntent": DeleteTodoIntent.allowedExecutionTargets,
            "SnoozeTodoIntent": SnoozeTodoIntent.allowedExecutionTargets,
            "ToggleUrgentTodoIntent": ToggleUrgentTodoIntent.allowedExecutionTargets,
            "ShowTodoCountIntent": ShowTodoCountIntent.allowedExecutionTargets
        ]
        for name in registered {
            let pinned = try #require(targets[name], "\(name) を targets に足すこと")
            #expect(pinned == [.main], "\(name) は App Shortcut に登録されているので [.main] にすること")
        }
    }

    /// Spotlight lists the shortcuts that take a todo under the todo's own name. Without one
    /// that opens it, tapping a search result snoozes or stars the todo instead.
    @Test("todo を取る App Shortcut は、開くものを先頭に置く")
    func openingComesFirstAmongShortcutsThatTakeATodo() throws {
        let takingATodo = try Self.shortcutsProviderSource()
            .components(separatedBy: "AppShortcut(")
            .dropFirst()   // The file's header, whose example phrase also has a parameter
            .filter { $0.contains(#"\(\.$todo)"#) || $0.contains(#"\(\.$target)"#) }
        let first = try #require(takingATodo.first)
        #expect(first.contains("intent: OpenTodoIntent()"))
    }

    /// The provider lives in the app target, which this package cannot import.
    private static func shortcutsProviderSource() throws -> String {
        let repositoryRoot = URL(filePath: #filePath)
            .deletingLastPathComponent()   // TodoAppIntentsTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // TodoAppIntents
            .deletingLastPathComponent()   // Packages
            .deletingLastPathComponent()
        return try String(
            contentsOf: repositoryRoot.appending(path: "IntentTodo/TodoAppShortcuts.swift"),
            encoding: .utf8
        )
    }

    /// Catches intents missing from the list above.
    ///
    /// Reads the sources under `Intents/` and checks that any file calling a mutating
    /// `todoService` method also declares `allowedExecutionTargets`. There is no way to
    /// enumerate the types at runtime, so the source is the reference.
    @Test("TodoService を変更する Intent はすべて実行先を宣言している")
    func everyMutatingIntentDeclaresExecutionTargets() throws {
        let mutatingCalls = [
            "todoService.create(",
            "todoService.update(",
            "todoService.delete(",
            "todoService.toggleCompletion(",
            "todoService.setCompletion(",
            "todoService.markCompleted(",
            "todoService.toggleFavorite(",
            "todoService.toggleMostUrgentTodo(",
            "todoService.snooze(",
            "todoService.reorderTodos(",
            "todoService.createSection(",
            "todoService.createList(",
            "todoService.updateList(",
            "todoService.deleteList(",
            "todoService.mergeLists(",
            "todoService.renameTag(",
            "todoService.deleteTag("
        ]

        let intentsDirectory = URL(filePath: #filePath)
            .deletingLastPathComponent()   // TodoAppIntentsTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // TodoAppIntents (package root)
            .appending(path: "Sources/TodoAppIntents/Intents")

        let files = try FileManager.default
            .contentsOfDirectory(at: intentsDirectory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty, "Intents ディレクトリを解決できていない: \(intentsDirectory.path)")

        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            let mutates = mutatingCalls.contains { source.contains($0) }
            guard mutates else { continue }

            #expect(
                source.contains("allowedExecutionTargets"),
                """
                \(file.lastPathComponent) は TodoService を変更するのに
                allowedExecutionTargets を宣言していない。[.main] を足し、
                mutatingIntents リストにも追加すること。
                """
            )
        }
    }
}
