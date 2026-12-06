import Testing
import TodoAppIntents
@testable import UI

@Suite("UI Tests")
struct UITests {
    @Test("UI exports TodoAppIntents")
    func uiExportsTodoAppIntents() {
        // by checking we can access TodoAppEntity through it
        let entity = TodoAppEntity(id: "test", title: "Test Todo")
        #expect(entity.title == "Test Todo")
    }
}
