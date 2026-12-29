import AppIntents
import Foundation
import Testing
@testable import TodoAppIntents

@Suite("IntentError Tests")
struct IntentErrorTests {
    // MARK: - Error Description Tests

    @Test("Validation error has correct description")
    func validationError() {
        let error = IntentError.validation("Title cannot be empty")

        #expect(error.errorDescription == "Validation error: Title cannot be empty")
    }

    @Test("NotFound error has correct description")
    func notFoundError() {
        let error = IntentError.notFound("Todo with ID 123")

        #expect(error.errorDescription == "Not found: Todo with ID 123")
    }

    @Test("General error has correct description")
    func generalError() {
        let error = IntentError.general("Something went wrong")

        #expect(error.errorDescription == "Something went wrong")
    }

    // MARK: - Error Conformance Tests

    @Test("IntentError conforms to LocalizedError")
    func localizedErrorConformance() {
        let error: any LocalizedError = IntentError.general("Test")

        #expect(error.errorDescription != nil)
    }

    @Test("IntentError conforms to Error")
    func errorConformance() {
        let error: any Error = IntentError.validation("Test")

        #expect(error.localizedDescription.contains("Validation error"))
    }

    // MARK: - CustomAppIntentErrorConvertible

    /// `AppIntentError(predefinedError:description:)` calls `fatalError()` at runtime for
    /// values it does not accept, and nothing catches that at build time — so every case is
    /// constructed once here.
    @Test("Every IntentError case builds an AppIntentError", arguments: [
        IntentError.validation("Title cannot be empty"),
        IntentError.notFound("Todo with ID 123"),
        IntentError.general("Something went wrong")
    ])
    func appIntentErrorConversion(error: IntentError) {
        let converted = error.appIntentError

        // What Siri reads is the bare message, without the developer-facing prefix.
        #expect(!converted.description.isEmpty)
        #expect(!converted.description.contains("Validation error:"))
        #expect(!converted.description.contains("Not found:"))
    }

    // MARK: - Localization

    @Test("AppIntentError に、文のキーがそのまま渡る", arguments: [
        IntentError.validation("Tag cannot be empty"),
        IntentError.notFound("Tag cannot be empty"),
        IntentError.general("Tag cannot be empty")
    ])
    func messageKeyIsForwarded(error: IntentError) {
        #expect(error.appIntentError.localizedStringResource.key == "Tag cannot be empty")
    }

    /// The package's strings are not extracted, so nothing else notices a message that is
    /// missing from the catalogs: it only stays in English.
    @Test("実行中に作る文は、どのカタログにも日本語の訳がある", arguments: [
        "IntentTodo", "IntentTodoLiveActivity", "IntentTodoWatchApp"
    ])
    func messagesAreTranslated(target: String) throws {
        let messages = try messagesInSources()
        #expect(messages.contains("Todo has no due date"), "ソースから文を読めていない")

        let catalog = Self.repositoryRoot.appending(path: "\(target)/Localizable.xcstrings")
        let decoded = try JSONDecoder().decode(StringCatalog.self, from: Data(contentsOf: catalog))
        let untranslated = messages.union(Self.otherRuntimeCopy).filter {
            decoded.strings[$0]?.localizations?["ja"]?.stringUnit?.value.isEmpty ?? true
        }
        #expect(untranslated.isEmpty, "\(target) に訳が無い: \(untranslated.sorted())")
    }

    /// Copy that is not an error but is equally invisible to extraction and to the metadata.
    private static let otherRuntimeCopy: Set<String> = [
        "Todo Error", "Couldn't update the todo. Open the app to retry.",
        "incomplete todo", "incomplete todos",
        "completed todo", "completed todos",
        "favorite todo", "favorite todos",
        "Completing todos", "%lld/%lld completed"
    ]

    private static let repositoryRoot = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    /// Every literal passed to an `IntentError` case, as its catalog key.
    private func messagesInSources() throws -> Set<String> {
        let sources = Self.repositoryRoot.appending(path: "Packages/TodoAppIntents/Sources")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var messages: Set<String> = []
        for case let file as URL in files where file.pathExtension == "swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            for match in source.matches(of: /IntentError\.\w+\(\s*"([^"]*)"/) {
                messages.insert(String(match.output.1.replacing(/\\\([^)]*\)/, with: "%@")))
            }
        }
        return messages
    }

    private struct StringCatalog: Decodable {
        struct Entry: Decodable { let localizations: [String: Localization]? }
        struct Localization: Decodable { let stringUnit: StringUnit? }
        struct StringUnit: Decodable { let value: String }

        let strings: [String: Entry]
    }

    // MARK: - Edge Cases

    @Test("Validation error with empty message")
    func validationEmptyMessage() {
        let error = IntentError.validation("")

        #expect(error.errorDescription == "Validation error: ")
    }

    @Test("NotFound error with empty message")
    func notFoundEmptyMessage() {
        let error = IntentError.notFound("")

        #expect(error.errorDescription == "Not found: ")
    }

    @Test("General error with empty message")
    func generalEmptyMessage() {
        let error = IntentError.general("")

        #expect(error.errorDescription == "")
    }
}
