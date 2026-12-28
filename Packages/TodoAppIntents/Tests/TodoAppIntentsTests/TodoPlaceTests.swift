import CoreLocation
import GeoToolbox
import Testing
@testable import TodoAppIntents

@Suite("場所の受け取り")
struct TodoPlaceTests {
    private let cityHall = PlaceDescriptor(
        representations: [.coordinate(CLLocationCoordinate2D(latitude: 35.689, longitude: 139.692))],
        commonName: "City Hall"
    )

    // MARK: - PlaceDescriptor → stored primitives

    @Test("名前と座標をそのまま取り出す")
    func decomposesNameAndCoordinate() {
        let parts = TodoPlace.decompose(cityHall)
        #expect(parts.name == "City Hall")
        #expect(parts.latitude == 35.689)
        #expect(parts.longitude == 139.692)
    }

    @Test("名前が無い場所は、住所を 1 行にして名前にする")
    func fallsBackToAddress() {
        let place = PlaceDescriptor(
            representations: [.address("2-8-1 Nishi-Shinjuku\nShinjuku-ku \n Tokyo")],
            commonName: nil
        )
        #expect(TodoPlace.decompose(place).name == "2-8-1 Nishi-Shinjuku Shinjuku-ku Tokyo")
    }

    @Test("名前も住所も無いピンは、座標を名前にする")
    func fallsBackToCoordinate() {
        let pin = PlaceDescriptor(
            representations: [.coordinate(CLLocationCoordinate2D(latitude: 35.689, longitude: 139.692))],
            commonName: nil
        )
        let parts = TodoPlace.decompose(pin)
        #expect(parts.name == "35.68900, 139.69200")
        #expect(parts.latitude == 35.689)
    }

    @Test("空の場所名からは PlaceDescriptor を作らない")
    func emptyNameMakesNoDescriptor() {
        #expect(TodoPlace.descriptor(name: "", latitude: nil, longitude: nil) == nil)
    }

    // MARK: - Which of the three inputs wins

    @Test("地図の場所は文字の場所より優先される")
    func placeWinsOverText() {
        let update = UpdateTodoIntent.placeUpdate(trigger: nil, place: .set(cityHall), text: .set("Office"))
        #expect(value(update.name) == "City Hall")
        #expect(value(update.latitude) == 35.689)
    }

    @Test("地図の場所が空でも、文字の場所が入っていればそれを使う")
    func textSurvivesEmptyPlace() {
        let update = UpdateTodoIntent.placeUpdate(trigger: nil, place: .set(nil), text: .set("Office"))
        #expect(value(update.name) == "Office")
        #expect(isUnchanged(update.latitude))
    }

    @Test("地図の場所だけを空にすると、保存した場所を外す")
    func emptyPlaceClears() {
        let update = UpdateTodoIntent.placeUpdate(trigger: nil, place: .set(nil), text: .unchanged)
        #expect(!isUnchanged(update.name))
        #expect(value(update.name) == nil)
        #expect(!isUnchanged(update.latitude))
    }

    @Test("両方を空にすると、名前の無い場所の座標も外す")
    func bothEmptyClearsCoordinate() {
        let update = UpdateTodoIntent.placeUpdate(trigger: nil, place: .set(nil), text: .set(nil))
        #expect(!isUnchanged(update.name))
        #expect(value(update.name) == nil)
        #expect(!isUnchanged(update.latitude))
        #expect(!isUnchanged(update.longitude))
    }

    @Test("どれも指定が無ければ、場所には触らない")
    func nothingGivenLeavesPlace() {
        let update = UpdateTodoIntent.placeUpdate(trigger: nil, place: .unchanged, text: .unchanged)
        #expect(isUnchanged(update.name))
        #expect(isUnchanged(update.latitude))
        #expect(isUnchanged(update.longitude))
    }

    private func value<T>(_ update: FieldUpdate<T?>) -> T? {
        if case .set(let value) = update { return value }
        return nil
    }

    private func isUnchanged<T>(_ update: FieldUpdate<T>) -> Bool {
        if case .unchanged = update { return true }
        return false
    }
}
